import Foundation
import Security
import Network
import CryptoKit
import Darwin
import PhoneBoxKit

enum PinnedSessionError: Error, Equatable {
    case wirelessOrVpnRequired
}

/// Evaluates the agent's self-signed TLS certificate by its SHA-256 pin and nothing else.
///
/// The agent's certificate is self-signed with `CN=PhoneBox agent (<computer>)`, so the normal host-name and
/// CA checks can never pass. Identity is the certificate from the pairing link: if the leaf certificate's
/// SHA-256 does not match the pin, the connection is cancelled. There is no fallback to the system trust store
/// and no host-name override that would accept another certificate.
final class PinnedTrustDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let pin: String
    private let lock = NSLock()
    private var mismatched = false

    init(pin: String) {
        self.pin = pin.lowercased()
        super.init()
    }

    var sawCertificateMismatch: Bool {
        lock.lock()
        defer { lock.unlock() }
        return mismatched
    }

    func resetMismatch() {
        lock.lock()
        mismatched = false
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first,
              let fingerprint = Self.sha256Hex(of: leaf) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        guard fingerprint == pin else {
            lock.lock()
            mismatched = true
            lock.unlock()
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    /// SHA-256 over the certificate's DER encoding, lower-case hex — the same value the agent puts in the QR code.
    static func sha256Hex(of certificate: SecCertificate) -> String? {
        let der = SecCertificateCopyData(certificate) as Data
        return SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    }
}

/// A URLSession that trusts exactly one certificate. Sessions are kept alive for connection reuse,
/// reset when connectivity changes or reconnect is requested, and invalidated when the paired computer goes away.
final class PinnedSession: @unchecked Sendable {
    private let timeout: TimeInterval
    private let resetOnPathChange: Bool
    private let delegate: PinnedTrustDelegate
    private var session: URLSession
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "PhoneBox.WiFi")
    private var wifiAvailable: Bool?
    private var lastSnapshot: WirelessPathSnapshot?
    private var waiting: [CheckedContinuation<Bool, Never>] = []
    private let lock = NSLock()
    private var invalidated = false
    private var activeTasks = Set<URLSessionDataTask>()
    private var networkChangeHandler: (@Sendable () -> Void)?

    private static func makeSession(timeout: TimeInterval, delegate: PinnedTrustDelegate) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = true
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = max(timeout, 30)
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    private func applyPathSnapshot(_ snapshot: WirelessPathSnapshot, allowCallback: Bool) {
        lock.lock()
        guard !invalidated else {
            lock.unlock()
            return
        }
        let previous = lastSnapshot
        let allowed = snapshot.isAllowed
        let shouldReset = resetOnPathChange && WirelessPathPolicy.shouldResetConnections(from: previous, to: snapshot)
        let shouldNotify = allowCallback && WirelessPathPolicy.shouldTriggerReconnect(from: previous, to: snapshot)

        lastSnapshot = snapshot
        wifiAvailable = allowed

        let pending = waiting
        waiting.removeAll()

        var oldSession: URLSession?
        var tasksToCancel: [URLSessionDataTask] = []
        if shouldReset {
            oldSession = session
            session = Self.makeSession(timeout: timeout, delegate: delegate)
            tasksToCancel = Array(activeTasks)
            activeTasks.removeAll()
        } else if !allowed {
            tasksToCancel = Array(activeTasks)
            activeTasks.removeAll()
        }
        let handler = shouldNotify ? networkChangeHandler : nil
        lock.unlock()

        for waiter in pending { waiter.resume(returning: allowed) }
        for task in tasksToCancel { task.cancel() }
        oldSession?.invalidateAndCancel()
        handler?()
    }

    private var canCheckVpnFallback: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !invalidated && !(lastSnapshot?.usesWiredEthernet ?? false)
    }

    private func onWifi() async -> Bool {
        let initial = await withCheckedContinuation { continuation in
            lock.lock()
            if invalidated {
                lock.unlock()
                continuation.resume(returning: false)
            } else if let available = wifiAvailable {
                lock.unlock()
                continuation.resume(returning: available)
            } else {
                waiting.append(continuation)
                lock.unlock()
            }
        }
        if initial { return true }
        if canCheckVpnFallback {
            let vpn = Self.collectInterfaceDescriptors(wifiInterfaceNames: []).vpn
            if !vpn.isEmpty {
                let snapshot = WirelessPathSnapshot(
                    satisfied: true,
                    usesWifi: false,
                    usesVpnTunnel: true,
                    usesWiredEthernet: false,
                    interfaces: vpn
                )
                applyPathSnapshot(snapshot, allowCallback: true)
                return true
            }
        }
        return false
    }

    private static func snapshot(from path: NWPath) -> WirelessPathSnapshot {
        let wifiNames = Set(path.availableInterfaces.filter { $0.type == .wifi }.map(\.name))
        let collected = collectInterfaceDescriptors(wifiInterfaceNames: wifiNames)
        let otherNames = path.availableInterfaces
            .filter { $0.type == .other }
            .map { "\($0.name):other" }
        let vpnActive = path.usesInterfaceType(.other) || !collected.vpn.isEmpty
        let hasLocalWirelessOrVpn = !collected.wifi.isEmpty || !collected.vpn.isEmpty
        let effectiveSatisfied = (path.status == .satisfied) || hasLocalWirelessOrVpn
        let wifiActive = path.usesInterfaceType(.wifi) || !collected.wifi.isEmpty
        var descriptors = collected.wifi + collected.vpn
        if collected.wifi.isEmpty && !wifiNames.isEmpty {
            descriptors.append(contentsOf: wifiNames.map { "\($0):wifi" })
        }
        if collected.vpn.isEmpty && !otherNames.isEmpty {
            descriptors.append(contentsOf: otherNames)
        }
        return WirelessPathSnapshot(
            satisfied: effectiveSatisfied,
            usesWifi: wifiActive,
            usesVpnTunnel: vpnActive,
            usesWiredEthernet: path.usesInterfaceType(.wiredEthernet),
            interfaces: descriptors
        )
    }

    private static func collectInterfaceDescriptors(wifiInterfaceNames: Set<String>) -> (wifi: [String], vpn: [String]) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return ([], []) }
        defer { freeifaddrs(first) }
        var wifi: [String] = []
        var vpn: [String] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            defer { cursor = ptr.pointee.ifa_next }
            let flags = Int32(ptr.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0,
                  let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: ptr.pointee.ifa_name)
            let isVpn = WirelessPathPolicy.isVpnInterfaceName(name)
            let isWifi = wifiInterfaceNames.contains(name)
            guard isVpn || isWifi else { continue }
            var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &hostBuffer,
                socklen_t(hostBuffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let ip = String(cString: hostBuffer)
            guard PairLink.isLocalAddress(ip) else { continue }
            let token = "\(name):\(ip)"
            if isVpn {
                vpn.append(token)
            } else if isWifi {
                wifi.append(token)
            }
        }
        return (wifi.sorted(), vpn.sorted())
    }

    private final class TaskBox: @unchecked Sendable {
        var task: URLSessionDataTask?
    }

    private final class CancellationHandle: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var cancelled = false

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func attach(_ task: URLSessionDataTask) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if cancelled { return false }
            self.task = task
            return true
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let task = self.task
            self.task = nil
            lock.unlock()
            task?.cancel()
        }
    }

    init(
        pin: String,
        timeout: TimeInterval,
        resetOnPathChange: Bool = true,
        onNetworkChanged: (@Sendable () -> Void)? = nil
    ) {
        let delegate = PinnedTrustDelegate(pin: pin)
        self.timeout = timeout
        self.resetOnPathChange = resetOnPathChange
        self.delegate = delegate
        self.session = Self.makeSession(timeout: timeout, delegate: delegate)
        self.networkChangeHandler = onNetworkChanged
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let snapshot = Self.snapshot(from: path)
            self.applyPathSnapshot(snapshot, allowCallback: true)
        }
        monitor.start(queue: monitorQueue)
    }

    func setNetworkChangeHandler(_ handler: (@Sendable () -> Void)?) {
        lock.lock()
        networkChangeHandler = invalidated ? nil : handler
        lock.unlock()
    }

    /// Drops dead or half-open pooled sockets by replacing the underlying URLSession and refreshes path state.
    func resetConnections() {
        let refreshedSnapshot: WirelessPathSnapshot? = {
            lock.lock()
            let canRefresh = wifiAvailable != nil && !invalidated
            lock.unlock()
            return canRefresh ? Self.snapshot(from: monitor.currentPath) : nil
        }()

        lock.lock()
        guard !invalidated else {
            lock.unlock()
            return
        }
        let oldSession = session
        session = Self.makeSession(timeout: timeout, delegate: delegate)
        let tasksToCancel = Array(activeTasks)
        activeTasks.removeAll()
        var pending: [CheckedContinuation<Bool, Never>] = []
        var allowedForPending = false
        if let refreshedSnapshot {
            lastSnapshot = refreshedSnapshot
            wifiAvailable = refreshedSnapshot.isAllowed
            pending = waiting
            waiting.removeAll()
            allowedForPending = refreshedSnapshot.isAllowed
        }
        lock.unlock()

        for waiter in pending { waiter.resume(returning: allowedForPending) }
        for task in tasksToCancel { task.cancel() }
        oldSession.invalidateAndCancel()
    }

    var sawCertificateMismatch: Bool { delegate.sawCertificateMismatch }

    func resetMismatch() { delegate.resetMismatch() }

    func data(for request: URLRequest) async throws -> (HTTPURLResponse, Data) {
        guard await onWifi() else { throw PinnedSessionError.wirelessOrVpnRequired }
        let handle = CancellationHandle()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if invalidated || Task.isCancelled || handle.isCancelled {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if wifiAvailable != true {
                    lock.unlock()
                    continuation.resume(throwing: PinnedSessionError.wirelessOrVpnRequired)
                    return
                }
                let currentSession = session
                let box = TaskBox()
                let task = currentSession.dataTask(with: request) { [weak self, box] data, response, error in
                    if let self, let task = box.task {
                        self.lock.lock()
                        self.activeTasks.remove(task)
                        self.lock.unlock()
                    }
                    box.task = nil
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    guard let http = response as? HTTPURLResponse else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                        return
                    }
                    continuation.resume(returning: (http, data ?? Data()))
                }
                box.task = task
                activeTasks.insert(task)
                lock.unlock()

                let attached = handle.attach(task)
                task.resume()
                if !attached {
                    task.cancel()
                }
            }
        } onCancel: {
            handle.cancel()
        }
    }

    func invalidate() {
        lock.lock()
        invalidated = true
        wifiAvailable = false
        networkChangeHandler = nil
        let pending = waiting
        waiting.removeAll()
        let tasks = Array(activeTasks)
        activeTasks.removeAll()
        let currentSession = session
        lock.unlock()

        monitor.cancel()
        for waiter in pending { waiter.resume(returning: false) }
        for task in tasks { task.cancel() }
        currentSession.invalidateAndCancel()
    }
}
