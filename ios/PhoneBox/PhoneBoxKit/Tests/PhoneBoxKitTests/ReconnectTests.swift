import XCTest
@testable import PhoneBoxKit

final class ReconnectTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Failover reconnect reset

    func testResetForReconnectClearsBackoffAndTimers() {
        var failover = Failover()
        _ = failover.failed(at: t0)
        var now = t0.addingTimeInterval(30)
        var lastProbeAt = now
        for _ in 0..<4 {
            XCTAssertTrue(failover.failed(at: now))
            failover.probeFinished(found: false, at: now)
            lastProbeAt = now
            now = failover.nextProbe
        }
        XCTAssertTrue(failover.shouldCheckPreferred(at: lastProbeAt))
        XCTAssertFalse(failover.shouldCheckPreferred(at: lastProbeAt.addingTimeInterval(1)))
        XCTAssertEqual(failover.emptyProbes, 4)
        XCTAssertGreaterThan(failover.nextProbe, lastProbeAt)

        failover.resetForReconnect()

        XCTAssertNil(failover.failingSince)
        XCTAssertEqual(failover.emptyProbes, 0)
        XCTAssertEqual(failover.nextProbe, .distantPast)
        XCTAssertEqual(failover.nextPreferredCheck, .distantPast)

        // Preferred pick check runs immediately after reconnect, and outage window restarts cleanly.
        let afterReconnect = lastProbeAt.addingTimeInterval(2)
        XCTAssertTrue(failover.shouldCheckPreferred(at: afterReconnect))
        XCTAssertFalse(failover.failed(at: afterReconnect))
        XCTAssertFalse(failover.failed(at: afterReconnect.addingTimeInterval(29)))
        XCTAssertTrue(failover.failed(at: afterReconnect.addingTimeInterval(30)))
    }

    func testResumedClearsStaleProbeBackoff() {
        var failover = Failover()
        _ = failover.failed(at: t0)
        let probeAt = t0.addingTimeInterval(30)
        XCTAssertTrue(failover.failed(at: probeAt))
        failover.probeFinished(found: false, at: probeAt)
        XCTAssertEqual(failover.emptyProbes, 1)

        failover.resumed()

        XCTAssertNil(failover.failingSince)
        XCTAssertEqual(failover.emptyProbes, 0)
        XCTAssertEqual(failover.nextProbe, .distantPast)
        XCTAssertEqual(failover.nextPreferredCheck, .distantPast)
    }

    // MARK: - HostSelector preference clearing and timeout budgeting

    func testHostSelectorPromotesWorkingHostAndEvictsOnFailure() {
        let hosts = ["192.168.1.20", "100.88.1.20", "172.29.82.10"]
        var selector = HostSelector()

        XCTAssertEqual(selector.orderedHosts(from: hosts), hosts)

        selector.recordSuccess("100.88.1.20")
        XCTAssertEqual(selector.lastWorkingHost, "100.88.1.20")
        XCTAssertEqual(selector.orderedHosts(from: hosts), ["100.88.1.20", "192.168.1.20", "172.29.82.10"])

        // Failure on a different host keeps the active preference intact.
        selector.recordFailure("192.168.1.20")
        XCTAssertEqual(selector.lastWorkingHost, "100.88.1.20")

        // Failure on the preferred host clears it immediately so roaming never traps GETs on a dead IP.
        selector.recordFailure("100.88.1.20")
        XCTAssertNil(selector.lastWorkingHost)
        XCTAssertEqual(selector.orderedHosts(from: hosts), hosts)
    }

    func testHostSelectorResetClearsPreferenceAndFiltersInvalidOrDuplicateHosts() {
        var selector = HostSelector(lastWorkingHost: "192.168.1.20")
        selector.reset()
        XCTAssertNil(selector.lastWorkingHost)

        let filtered = selector.orderedHosts(from: [
            "8.8.8.8",
            "192.168.1.20",
            "100.88.1.20",
            "192.168.1.20",
            "127.0.0.1",
            "172.29.82.10",
        ])
        XCTAssertEqual(filtered, ["192.168.1.20", "100.88.1.20", "172.29.82.10"])
    }

    func testMultiHostGetTimeoutsStayResponsiveInsidePanelDeadline() {
        XCTAssertEqual(HostSelector.clampedGetTimeout(nil), 8.0)
        XCTAssertEqual(HostSelector.clampedGetTimeout(0.5), 1.5)
        XCTAssertEqual(HostSelector.clampedGetTimeout(2.5), 2.5)
        XCTAssertEqual(HostSelector.clampedGetTimeout(20.0), 8.0)

        // Single host gets the full budget.
        XCTAssertEqual(HostSelector.getTimeout(baseTimeout: 2.5, hostCount: 1, isPreferred: true), 2.5)
        XCTAssertEqual(HostSelector.getTimeout(baseTimeout: 8.0, hostCount: 1, isPreferred: false), 8.0)

        // 2.5 s panel poll with 2 hosts (e.g. dead Wi-Fi + live Tailscale): preferred host is capped at 1.5 s
        // so fallback still has 1.0 s before the panel's 2.5 s AbortController fires.
        let preferredShort = HostSelector.getTimeout(baseTimeout: 2.5, hostCount: 2, isPreferred: true)
        let fallbackTwo = HostSelector.getTimeout(baseTimeout: 2.5, hostCount: 2, isPreferred: false)
        XCTAssertEqual(preferredShort, 1.5, accuracy: 0.001)
        XCTAssertEqual(fallbackTwo, 1.25, accuracy: 0.001)
        XCTAssertLessThan(preferredShort, 2.5)

        // Three hosts keep non-preferred probes tight while respecting the 0.8 s floor.
        let fallbackThree = HostSelector.getTimeout(baseTimeout: 2.5, hostCount: 3, isPreferred: false)
        XCTAssertEqual(fallbackThree, 2.5 / 3.0, accuracy: 0.001)
        let fallbackFive = HostSelector.getTimeout(baseTimeout: 2.5, hostCount: 5, isPreferred: false)
        XCTAssertEqual(fallbackFive, 0.8, accuracy: 0.001)

        // Slow requests (> 3 s, e.g. /api/proxy) keep full timeout on known-working host, 2 s cap on fallback.
        XCTAssertEqual(HostSelector.getTimeout(baseTimeout: 8.0, hostCount: 2, isPreferred: true), 8.0)
        XCTAssertEqual(HostSelector.getTimeout(baseTimeout: 8.0, hostCount: 2, isPreferred: false), 2.0)
    }

    // MARK: - WirelessPathPolicy reconnect transitions

    func testPathTransitionsTriggerReconnectOnlyOnAllowedRecoveryOrChange() {
        let offline = WirelessPathSnapshot(
            satisfied: false, usesWifi: false, usesVpnTunnel: false, usesWiredEthernet: false
        )
        let bareCellular = WirelessPathSnapshot(
            satisfied: true, usesWifi: false, usesVpnTunnel: false, usesWiredEthernet: false
        )
        let wiredEthernet = WirelessPathSnapshot(
            satisfied: true, usesWifi: true, usesVpnTunnel: true, usesWiredEthernet: true,
            interfaces: ["en0:192.168.1.42", "utun4:100.88.1.5"]
        )
        let wifiHome = WirelessPathSnapshot(
            satisfied: true, usesWifi: true, usesVpnTunnel: false, usesWiredEthernet: false,
            interfaces: ["en0:192.168.1.42"]
        )
        let wifiOffice = WirelessPathSnapshot(
            satisfied: true, usesWifi: true, usesVpnTunnel: false, usesWiredEthernet: false,
            interfaces: ["en0:10.0.5.12"]
        )
        let wifiAndVpn = WirelessPathSnapshot(
            satisfied: true, usesWifi: true, usesVpnTunnel: true, usesWiredEthernet: false,
            interfaces: ["utun4:100.88.1.5", "en0:192.168.1.42"]
        )
        let wifiAndVpnSameReordered = WirelessPathSnapshot(
            satisfied: true, usesWifi: true, usesVpnTunnel: true, usesWiredEthernet: false,
            interfaces: ["en0:192.168.1.42", "utun4:100.88.1.5"]
        )
        let vpnOverCellular = WirelessPathSnapshot(
            satisfied: true, usesWifi: false, usesVpnTunnel: true, usesWiredEthernet: false,
            interfaces: ["utun4:100.88.1.5"]
        )
        let vpnNewTunnel = WirelessPathSnapshot(
            satisfied: true, usesWifi: false, usesVpnTunnel: true, usesWiredEthernet: false,
            interfaces: ["utun5:100.88.1.5"]
        )

        // Strict wireless-only + VPN invariant.
        XCTAssertFalse(offline.isAllowed)
        XCTAssertFalse(bareCellular.isAllowed)
        XCTAssertFalse(wiredEthernet.isAllowed)
        XCTAssertTrue(wifiHome.isAllowed)
        XCTAssertTrue(wifiAndVpn.isAllowed)
        XCTAssertTrue(vpnOverCellular.isAllowed)

        // Initial path delivery does not trigger a spurious reconnect or socket reset.
        XCTAssertFalse(WirelessPathPolicy.shouldTriggerReconnect(from: nil, to: wifiHome))
        XCTAssertFalse(WirelessPathPolicy.shouldResetConnections(from: nil, to: wifiHome))

        // Offline / bare cellular -> Wi-Fi or VPN triggers reconnect and connection reset.
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: offline, to: wifiHome))
        XCTAssertTrue(WirelessPathPolicy.shouldResetConnections(from: offline, to: wifiHome))
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: bareCellular, to: vpnOverCellular))
        XCTAssertTrue(WirelessPathPolicy.shouldResetConnections(from: bareCellular, to: vpnOverCellular))

        // Allowed -> offline / bare cellular / wired Ethernet drops sockets without notifying reconnect.
        for disallowed in [offline, bareCellular, wiredEthernet] {
            XCTAssertFalse(WirelessPathPolicy.shouldTriggerReconnect(from: wifiHome, to: disallowed))
            XCTAssertTrue(WirelessPathPolicy.shouldResetConnections(from: wifiHome, to: disallowed))
        }

        // Wi-Fi <-> VPN and roaming interface/IP changes trigger reconnect + connection reset.
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: wifiHome, to: wifiAndVpn))
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: wifiAndVpn, to: vpnOverCellular))
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: vpnOverCellular, to: wifiHome))
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: wifiHome, to: wifiOffice))
        XCTAssertTrue(WirelessPathPolicy.shouldTriggerReconnect(from: vpnOverCellular, to: vpnNewTunnel))

        // Duplicate unchanged path updates do not disrupt healthy connections.
        XCTAssertFalse(WirelessPathPolicy.shouldTriggerReconnect(from: wifiAndVpn, to: wifiAndVpnSameReordered))
        XCTAssertFalse(WirelessPathPolicy.shouldResetConnections(from: wifiAndVpn, to: wifiAndVpnSameReordered))
    }

    func testSnapshotRejectsCellularAndWiredEvenWithInterfacesPresent() {
        let cellularWithInterface = WirelessPathSnapshot(
            satisfied: true,
            usesWifi: false,
            usesVpnTunnel: false,
            usesWiredEthernet: false,
            interfaces: ["en0:192.168.0.25"]
        )
        XCTAssertFalse(cellularWithInterface.isAllowed)

        let wiredWithVpn = WirelessPathSnapshot(
            satisfied: true,
            usesWifi: false,
            usesVpnTunnel: true,
            usesWiredEthernet: true,
            interfaces: ["utun4:100.91.119.38"]
        )
        XCTAssertFalse(wiredWithVpn.isAllowed)

        let wifiAndVpnAllowed = WirelessPathSnapshot(
            satisfied: true,
            usesWifi: true,
            usesVpnTunnel: true,
            usesWiredEthernet: false,
            interfaces: ["en0:192.168.0.25", "utun4:100.91.119.38"]
        )
        XCTAssertTrue(wifiAndVpnAllowed.isAllowed)

        let vpnOverCellularAllowed = WirelessPathSnapshot(
            satisfied: true,
            usesWifi: false,
            usesVpnTunnel: true,
            usesWiredEthernet: false,
            interfaces: ["utun4:100.91.119.38"]
        )
        XCTAssertTrue(vpnOverCellularAllowed.isAllowed)
    }
}
