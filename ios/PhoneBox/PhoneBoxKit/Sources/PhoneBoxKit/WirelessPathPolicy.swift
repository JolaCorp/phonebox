import Foundation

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
}
