import Foundation
import NetworkExtension
import Observation

/// Turns the internet off for the length of a lock by running the
/// UsefulOffline packet tunnel until the lock's end. The tunnel shuts itself
/// down at that time, so it ends with the lock even if the app is closed.
@MainActor
@Observable
final class OfflineMode {
    /// When the internet comes back, or nil while it is on.
    private(set) var endsAt: Date?

    var isActive: Bool { endsAt != nil }

    @ObservationIgnored private var statusObserver: NSObjectProtocol?

    private static let endsAtKey = "endsAt"

    private static var providerBundleIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "") + ".offline"
    }

    init() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    /// Adds the VPN configuration if it isn't there yet. The first time,
    /// iPadOS asks to allow it, so this runs before a lock's end is set.
    func install() async throws {
        guard try await Self.loadManager() == nil else { return }
        try await Self.save(NETunnelProviderManager(), endsAt: nil)
    }

    /// Turns the internet off until `end`. Returns once the tunnel is up,
    /// so a lock never starts with the internet still on.
    func start(until end: Date) async throws {
        let manager = try await Self.loadManager() ?? NETunnelProviderManager()
        try await Self.save(manager, endsAt: end)
        // Reload after saving, or the start can fail.
        try await manager.loadFromPreferences()

        // Saved first: status changes during the start read it.
        Shared.defaults.set(end.timeIntervalSince1970, forKey: Shared.Key.offlineEndsAt)
        do {
            try manager.connection.startVPNTunnel(options: [
                Self.endsAtKey: NSNumber(value: end.timeIntervalSince1970),
            ])
            try await Self.waitUntilConnected(manager.connection)
        } catch {
            manager.connection.stopVPNTunnel()
            Shared.defaults.removeObject(forKey: Shared.Key.offlineEndsAt)
            throw error
        }
        endsAt = end
    }

    /// Turns the internet back on now.
    func stop() async {
        Shared.defaults.removeObject(forKey: Shared.Key.offlineEndsAt)
        endsAt = nil
        guard let manager = try? await Self.loadManager() else { return }
        manager.connection.stopVPNTunnel()
    }

    /// Reads the tunnel's real state. The internet counts as off only while
    /// the tunnel runs and its end time is still ahead.
    func refresh() async {
        guard let manager = try? await Self.loadManager() else {
            endsAt = nil
            return
        }

        let saved = Shared.defaults.double(forKey: Shared.Key.offlineEndsAt)
        let end = saved > 0 ? Date(timeIntervalSince1970: saved) : nil

        switch manager.connection.status {
        case .connected, .connecting, .reasserting:
            if let end, end > Date() {
                endsAt = end
            } else {
                manager.connection.stopVPNTunnel()
                endsAt = nil
            }
        default:
            endsAt = nil
        }
    }

    /// Writes useful's VPN configuration. With no end time, the tunnel refuses
    /// to start, so connecting it by hand in Settings does nothing.
    private static func save(_ manager: NETunnelProviderManager, endsAt end: Date?) async throws {
        let configuration = NETunnelProviderProtocol()
        configuration.providerBundleIdentifier = providerBundleIdentifier
        configuration.serverAddress = "This iPad"
        configuration.providerConfiguration = end.map { [endsAtKey: $0.timeIntervalSince1970] } ?? [:]
        configuration.disconnectOnSleep = false

        manager.protocolConfiguration = configuration
        manager.localizedDescription = "useful"
        manager.isEnabled = true
        manager.isOnDemandEnabled = false
        try await manager.saveToPreferences()
    }

    /// Waits up to 15 seconds for the tunnel to connect. It reads as
    /// disconnected for a moment after a start, so that counts as failure only
    /// once it has been connecting, or after a few seconds.
    private static func waitUntilConnected(_ connection: NEVPNConnection) async throws {
        let started = Date()
        var wasConnecting = false
        while Date().timeIntervalSince(started) < 15 {
            switch connection.status {
            case .connected:
                return
            case .connecting, .reasserting:
                wasConnecting = true
            case .disconnected, .invalid, .disconnecting:
                if wasConnecting || Date().timeIntervalSince(started) > 3 {
                    throw OfflineModeError.didNotConnect
                }
            @unknown default:
                break
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw OfflineModeError.didNotConnect
    }

    private static func loadManager() async throws -> NETunnelProviderManager? {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        return managers.first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerBundleIdentifier
        }
    }
}

enum OfflineModeError: LocalizedError {
    case didNotConnect

    var errorDescription: String? {
        switch self {
        case .didNotConnect: "The on-device VPN that turns the internet off didn't start."
        }
    }
}
