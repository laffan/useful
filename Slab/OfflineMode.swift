import Foundation
import NetworkExtension
import Observation

/// Starts and tracks offline mode, which runs the SlabOffline packet tunnel
/// until a chosen time.
@MainActor
@Observable
final class OfflineMode {
    /// How long offline mode lasts. Clamped to Lock's limits when used.
    var minutes: Int {
        didSet { Shared.defaults.set(minutes, forKey: Shared.Key.offlineMinutes) }
    }

    /// When offline mode ends, or nil when it is off.
    private(set) var endsAt: Date?
    private(set) var isStarting = false
    var errorMessage: String?

    var isActive: Bool { endsAt != nil }

    @ObservationIgnored private var statusObserver: NSObjectProtocol?

    private static let endsAtKey = "endsAt"

    private static var providerBundleIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "") + ".offline"
    }

    init() {
        let saved = Shared.defaults.integer(forKey: Shared.Key.offlineMinutes)
        minutes = saved == 0 ? 60 : Lock.clampMinutes(saved)

        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func start() async {
        guard !isActive, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        let end = Date().addingTimeInterval(TimeInterval(Lock.clampMinutes(minutes) * 60))
        do {
            let manager = try await Self.loadManager() ?? NETunnelProviderManager()

            let configuration = NETunnelProviderProtocol()
            configuration.providerBundleIdentifier = Self.providerBundleIdentifier
            configuration.serverAddress = "This iPad"
            configuration.providerConfiguration = [Self.endsAtKey: end.timeIntervalSince1970]
            configuration.disconnectOnSleep = false

            manager.protocolConfiguration = configuration
            manager.localizedDescription = "Slab Offline Mode"
            manager.isEnabled = true
            manager.isOnDemandEnabled = false

            // The first save shows the system prompt to add a VPN configuration.
            try await manager.saveToPreferences()
            // Reload after saving, or the first start can fail.
            try await manager.loadFromPreferences()

            // Saved first: status changes during the start read it.
            Shared.defaults.set(end.timeIntervalSince1970, forKey: Shared.Key.offlineEndsAt)
            try manager.connection.startVPNTunnel(options: [
                Self.endsAtKey: NSNumber(value: end.timeIntervalSince1970),
            ])
            endsAt = end
        } catch {
            errorMessage = "Offline mode couldn't start. \(error.localizedDescription)"
        }
    }

    /// Reads the tunnel's real state. Offline mode counts as on only while the
    /// tunnel runs and the end time is still ahead.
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

    private static func loadManager() async throws -> NETunnelProviderManager? {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        return managers.first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerBundleIdentifier
        }
    }
}
