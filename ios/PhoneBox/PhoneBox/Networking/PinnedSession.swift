import Foundation
import Security
import Network
import CryptoKit
import Darwin
import PhoneBoxKit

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

/// A URLSession that trusts exactly one certificate. Sessions are kept alive for connection reuse and
/// invalidated by the owner when the paired computer goes away.
final class PinnedSession: @unchecked Sendable {
    private let delegate: PinnedTrustDelegate
    private let session: URLSession
    private let monitor = NWPathMonitor()
    private var wifiAvailable: Bool?
    private var nonWiredSatisfied = false
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    private func updateWifi(_ available: Bool, nonWiredSatisfied: Bool) {
        lock.lock()
        wifiAvailable = available
        self.nonWiredSatisfied = nonWiredSatisfied
        let pending = waiting
        waiting.removeAll()
        let cancel = available ? [] : Array(activeTasks)
        lock.unlock()
        for waiter in pending { waiter.resume(returning: available) }
        for task in cancel { task.cancel() }
    }

    private func onWifi() async -> Bool {
        let initial = await withCheckedContinuation { continuation in
            lock.lock()
            if let available = wifiAvailable {
                lock.unlock()
                continuation.resume(returning: available)
            } else {
                waiting.append(continuation)
                lock.unlock()
            }
        }
        if initial { return true }
        lock.lock()
        let canCheckVpn = !invalidated && nonWiredSatisfied
        lock.unlock()
        if canCheckVpn && Self.hasActiveVpnInterface() {
            updateWifi(true, nonWiredSatisfied: true)
            return true
        }
        return false
    }

    private static func hasActiveVpnInterface() -> Bool {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
        defer { freeifaddrs(first) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            defer { cursor = ptr.pointee.ifa_next }
            let flags = Int32(ptr.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0,
                  let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: ptr.pointee.ifa_name)
            guard WirelessPathPolicy.isVpnInterfaceName(name) else { continue }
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
            if PairLink.isLocalAddress(ip) { return true }
        }
        return false
    }
    private let lock = NSLock()
    private var invalidated = false
    private var activeTasks = Set<URLSessionDataTask>()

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

    init(pin: String, timeout: TimeInterval) {
        let delegate = PinnedTrustDelegate(pin: pin)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = true
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = max(timeout, 30)
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        self.delegate = delegate
        self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        monitor.pathUpdateHandler = { [weak self] path in
            let vpnActive = path.usesInterfaceType(.other) || Self.hasActiveVpnInterface()
            let nonWired = path.status == .satisfied && !path.usesInterfaceType(.wiredEthernet)
            let allowed = WirelessPathPolicy.isAllowed(
                satisfied: path.status == .satisfied,
                usesWifi: path.usesInterfaceType(.wifi),
                usesVpnTunnel: vpnActive,
                usesWiredEthernet: path.usesInterfaceType(.wiredEthernet)
            )
            self?.updateWifi(allowed, nonWiredSatisfied: nonWired)
        }
        monitor.start(queue: DispatchQueue(label: "PhoneBox.WiFi"))
    }

    var sawCertificateMismatch: Bool { delegate.sawCertificateMismatch }

    func resetMismatch() { delegate.resetMismatch() }

    func data(for request: URLRequest) async throws -> (HTTPURLResponse, Data) {
        guard await onWifi() else { throw URLError(.notConnectedToInternet) }
        let handle = CancellationHandle()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if invalidated || wifiAvailable != true || Task.isCancelled || handle.isCancelled {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                let box = TaskBox()
                let task = session.dataTask(with: request) { [weak self, box] data, response, error in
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
        let tasks = activeTasks
        activeTasks.removeAll()
        lock.unlock()
        for task in tasks {
            task.cancel()
        }
        monitor.cancel()
        updateWifi(false, nonWiredSatisfied: false)
        session.invalidateAndCancel()
    }
}
