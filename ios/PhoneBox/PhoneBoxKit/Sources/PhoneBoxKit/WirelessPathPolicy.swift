import Foundation

/// Snapshot of the current wireless/VPN connectivity state used to detect meaningful network transitions.
public struct WirelessPathSnapshot: Equatable, Sendable {
    public let satisfied: Bool
    public let usesWifi: Bool
    public let usesVpnTunnel: Bool
    public let usesWiredEthernet: Bool
    /// Sorted list of active Wi-Fi and VPN interface descriptors (e.g. `en0:192.168.1.42`, `utun4:100.88.1.5`).
    public let interfaces: [String]

    public init(
        satisfied: Bool,
        usesWifi: Bool,
        usesVpnTunnel: Bool,
        usesWiredEthernet: Bool,
        interfaces: [String] = []
    ) {
        self.satisfied = satisfied
        self.usesWifi = usesWifi
        self.usesVpnTunnel = usesVpnTunnel
        self.usesWiredEthernet = usesWiredEthernet
        self.interfaces = interfaces.sorted()
    }

    public var isAllowed: Bool {
        WirelessPathPolicy.isAllowed(
            satisfied: satisfied,
            usesWifi: usesWifi,
            usesVpnTunnel: usesVpnTunnel,
            usesWiredEthernet: usesWiredEthernet
        )
    }

    public var nonWiredSatisfied: Bool {
        satisfied && !usesWiredEthernet
    }
}

/// Policy governing which network paths iOS may use for PhoneBox companion traffic:
/// Wi-Fi or an active VPN tunnel (Tailscale, Tacete, WireGuard) is allowed, while bare cellular
/// and wired Ethernet / USB tethering are rejected.
public enum WirelessPathPolicy {
    public static func isAllowed(
        satisfied: Bool,
        usesWifi: Bool,
        usesVpnTunnel: Bool,
        usesWiredEthernet: Bool
    ) -> Bool {
        satisfied && !usesWiredEthernet && (usesWifi || usesVpnTunnel)
    }

    public static func isVpnInterfaceName(_ name: String) -> Bool {
        let lower = name.lowercased()
        for prefix in ["utun", "wg", "tailscale", "tacete", "ipsec", "ppp"] {
            if lower.hasPrefix(prefix) { return true }
        }
        return false
    }

    /// Whether moving from `previous` to `current` represents an allowed wireless/VPN path becoming available
    /// or changing (offline -> online, Wi-Fi <-> VPN transition, or active interface/IP change).
    public static func shouldTriggerReconnect(
        from previous: WirelessPathSnapshot?,
        to current: WirelessPathSnapshot
    ) -> Bool {
        guard let previous, current.isAllowed else { return false }
        if !previous.isAllowed { return true }
        return previous.usesWifi != current.usesWifi
            || previous.usesVpnTunnel != current.usesVpnTunnel
            || previous.interfaces != current.interfaces
    }

    /// Whether pooled sockets should be dropped and recreated on this transition:
    /// whenever an allowed path is lost or whenever a reconnect transition occurs.
    public static func shouldResetConnections(
        from previous: WirelessPathSnapshot?,
        to current: WirelessPathSnapshot
    ) -> Bool {
        guard let previous else { return false }
        if previous.isAllowed && !current.isAllowed { return true }
        return shouldTriggerReconnect(from: previous, to: current)
    }
}
