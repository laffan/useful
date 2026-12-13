import Foundation
import NetworkExtension

/// Offline mode. iPadOS gives apps no way to switch Wi-Fi off, so this
/// on-device VPN claims every route (IPv4, IPv6 and DNS) and discards the
/// packets it receives. Nothing leaves the device through it. At the end time
/// it shuts itself down and normal connectivity returns.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    static let endsAtKey = "endsAt"

    private let timerQueue = DispatchQueue(label: "UsefulOffline.endTimer")
    private var endTimer: DispatchSourceTimer?
    private var endsAt: Date?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let endsAt = endDate(options: options), endsAt.timeIntervalSinceNow > 0 else {
            completionHandler(OfflineError.periodOver)
            return
        }
        self.endsAt = endsAt

        // Addresses from 198.18.0.0/15, a range reserved for testing, so they
        // never clash with a real network.
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")

        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.255"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        let ipv6 = NEIPv6Settings(addresses: ["fd00:51ab::1"], networkPrefixLengths: [128])
        ipv6.includedRoutes = [NEIPv6Route.default()]
        settings.ipv6Settings = ipv6

        // Send every DNS lookup into the tunnel too, where it is dropped.
        let dns = NEDNSSettings(servers: ["198.18.0.2"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        settings.mtu = 1500

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else { return }
            if let error {
                completionHandler(error)
                return
            }
            self.discardPackets()
            self.scheduleEnd(at: endsAt)
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        endTimer?.cancel()
        endTimer = nil
        completionHandler()
    }

    override func wake() {
        // Timers can be late after the device sleeps; check on wake.
        if let endsAt, endsAt.timeIntervalSinceNow <= 0 {
            cancelTunnelWithError(nil)
        }
    }

    /// The end time passed by the app when it starts the tunnel, or the one
    /// saved in the VPN configuration if the system restarts the tunnel.
    private func endDate(options: [String: NSObject]?) -> Date? {
        if let seconds = options?[Self.endsAtKey] as? NSNumber {
            return Date(timeIntervalSince1970: seconds.doubleValue)
        }
        let configuration = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration
        if let seconds = configuration?[Self.endsAtKey] as? NSNumber {
            return Date(timeIntervalSince1970: seconds.doubleValue)
        }
        if let seconds = configuration?[Self.endsAtKey] as? Double {
            return Date(timeIntervalSince1970: seconds)
        }
        return nil
    }

    /// Reads packets and throws them away, so the queue never fills up.
    private func discardPackets() {
        packetFlow.readPackets { [weak self] _, _ in
            self?.discardPackets()
        }
    }

    private func scheduleEnd(at date: Date) {
        endTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(wallDeadline: .now() + max(0, date.timeIntervalSinceNow))
        timer.setEventHandler { [weak self] in
            self?.cancelTunnelWithError(nil)
        }
        timer.resume()
        endTimer = timer
    }
}

enum OfflineError: LocalizedError {
    case periodOver

    var errorDescription: String? {
        switch self {
        case .periodOver: "The offline period is already over."
        }
    }
}
