import Foundation

/// Tracks the last host that answered for a paired computer and budgets GET timeouts across
/// multiple Wi-Fi/VPN addresses so a dead LAN IP never traps the client after roaming.
public struct HostSelector: Equatable, Sendable {
    public private(set) var lastWorkingHost: String?

    public init(lastWorkingHost: String? = nil) {
        self.lastWorkingHost = lastWorkingHost
    }

    public mutating func recordSuccess(_ host: String) {
        lastWorkingHost = host
    }

    /// Evicts the cached preference when that host fails so subsequent requests do not stay stuck on a dead IP.
    public mutating func recordFailure(_ host: String) {
        if lastWorkingHost == host {
            lastWorkingHost = nil
        }
    }

    /// Drops the cached host preference on network transitions, foreground resume, or manual reconnect.
    public mutating func reset() {
        lastWorkingHost = nil
    }

    /// Filters a paired computer's addresses to local/VPN IPv4 ranges and removes duplicates while keeping order.
    public static func localHosts(from hosts: [String]) -> [String] {
        var seen = Set<String>()
        var filtered: [String] = []
        for host in hosts where PairLink.isLocalAddress(host) {
            if seen.insert(host).inserted {
                filtered.append(host)
            }
        }
        return filtered
    }

    /// Orders valid local/VPN hosts with `lastWorkingHost` first when present.
    public func orderedHosts(from hosts: [String]) -> [String] {
        var ordered = Self.localHosts(from: hosts)
        if let preferred = lastWorkingHost, let index = ordered.firstIndex(of: preferred) {
            ordered.remove(at: index)
            ordered.insert(preferred, at: 0)
        }
        return ordered
    }

    /// Normalizes a caller-supplied GET timeout (from `X-PhoneBox-Timeout`) into the agent client's 1.5–8.0 s bounds.
    public static func clampedGetTimeout(_ timeout: TimeInterval?) -> TimeInterval {
        timeout.map { min(8.0, max(1.5, $0)) } ?? 8.0
    }

    /// Computes a per-host GET timeout that keeps multi-host failover responsive inside the panel's 2.5 s deadline.
    public static func getTimeout(
        baseTimeout: TimeInterval,
        hostCount: Int,
        isPreferred: Bool
    ) -> TimeInterval {
        guard hostCount > 1 else { return baseTimeout }
        if isPreferred {
            // Short panel polls (e.g. 2.5 s): cap even the preferred host so a silently blackholed
            // LAN address still fails over to a VPN address inside the same request deadline.
            if baseTimeout <= 3.0 {
                return min(baseTimeout, max(1.2, baseTimeout * 0.6))
            }
            return baseTimeout
        }
        return max(0.8, min(2.0, baseTimeout / Double(hostCount)))
    }
}
