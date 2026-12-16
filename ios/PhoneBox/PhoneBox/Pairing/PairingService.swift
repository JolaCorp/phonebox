import Foundation
import PhoneBoxKit

enum PairingError: LocalizedError, Equatable {
    case unreachable(computer: String, hosts: [String], detail: String? = nil)
    case wirelessOrVpnRequired
    case codeRejected(computer: String)
    case badAnswer(computer: String, status: Int)
    case wrongCertificate(computer: String)
    case malformedAnswer(computer: String)

    var errorDescription: String? {
        switch self {
        case let .unreachable(computer, hosts, detail):
            let base = "Could not reach \(computer) at \(hosts.joined(separator: ", ")). Check that both devices are on the same Wi-Fi network or connected via Tailscale, Tacete, or WireGuard, that Wi-Fi & VPN pairing is switched on, and that iOS allowed PhoneBox to use the local network."
            if let detail, !detail.isEmpty {
                return "\(base) (\(detail))"
            }
            return base
        case .wirelessOrVpnRequired:
            return "PhoneBox only pairs over Wi-Fi, Tailscale, Tacete, or WireGuard. Connect to Wi-Fi or turn on your VPN and try again."
        case let .codeRejected(computer):
            return "\(computer) refused the one-time pairing code. A code works once and expires after five minutes; start pairing again on the computer."
        case let .badAnswer(computer, status):
            return "\(computer) answered with an unexpected status (\(status))."
        case let .wrongCertificate(computer):
            return "\(computer)'s certificate does not match the fingerprint in the pairing link, so PhoneBox did not trust it and did not save a token. Start again from the computer's QR code."
        case let .malformedAnswer(computer):
            return "\(computer) sent an incomplete pairing answer, so nothing was saved."
        }
    }
}

/// Trades the QR link's one-time code for the agent's Wi-Fi token over TLS pinned to the link's fingerprint.
///
/// The pin is checked while the TLS connection is made, before the request body (the code) is sent. The answer's
/// fingerprint is checked again before the token is returned, so a token is only stored for the certificate the
/// user confirmed.
struct PairingService {
    private struct ClaimAnswer: Decodable {
        let token: String?
        let fingerprint: String?
        let port: Int?
        let hosts: [String]?
    }

    private enum ProbeResult {
        case reached(String)
        case failed(wirelessRequired: Bool, reason: String?)
    }

    func claim(link: PairLink) async throws -> PairedComputer {
        let orderedHosts = try await findReachableOrder(for: link)

        let pinned = PinnedSession(pin: link.fingerprint, timeout: 8, resetOnPathChange: false)
        defer { pinned.invalidate() }

        var failure = PairingError.unreachable(computer: link.computerName, hosts: link.hosts)

        for host in orderedHosts {
            guard let url = URL(string: "https://\(host):\(link.port)/api/pair/claim") else { continue }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 8
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(DeviceIdentity.deviceID, forHTTPHeaderField: "X-PhoneBox-Device")
            request.setValue(DeviceIdentity.model, forHTTPHeaderField: "X-PhoneBox-Model")
            request.setValue(DeviceIdentity.appVersion, forHTTPHeaderField: "X-PhoneBox-App")
            request.setValue("ios", forHTTPHeaderField: "X-PhoneBox-Platform")
            request.httpBody = try? JSONSerialization.data(withJSONObject: ["code": link.code])

            pinned.resetMismatch()
            let result: (HTTPURLResponse, Data)
            do {
                result = try await pinned.data(for: request)
            } catch PinnedSessionError.wirelessOrVpnRequired {
                throw PairingError.wirelessOrVpnRequired
            } catch {
                if pinned.sawCertificateMismatch {
                    failure = .wrongCertificate(computer: link.computerName)
                } else if case .unreachable = failure {
                    failure = .unreachable(
                        computer: link.computerName,
                        hosts: link.hosts,
                        detail: Self.conciseReason(from: error)
                    )
                }
                continue
            }

            if result.0.statusCode == 403 {
                throw PairingError.codeRejected(computer: link.computerName)
            }
            guard result.0.statusCode == 200 else {
                failure = .badAnswer(computer: link.computerName, status: result.0.statusCode)
                continue
            }
            guard let answer = try? JSONDecoder().decode(ClaimAnswer.self, from: result.1) else {
                throw PairingError.malformedAnswer(computer: link.computerName)
            }

            // The token belongs to the certificate the user confirmed; a different fingerprint (or none) means
            // this answer is not from that computer, so it is discarded.
            let fingerprint = (answer.fingerprint ?? "").lowercased()
            guard fingerprint == link.fingerprint.lowercased() else {
                throw PairingError.wrongCertificate(computer: link.computerName)
            }
            guard let token = answer.token, !token.isEmpty else {
                throw PairingError.malformedAnswer(computer: link.computerName)
            }
            let port = answer.port ?? link.port
            guard (1...65535).contains(port) else {
                throw PairingError.malformedAnswer(computer: link.computerName)
            }
            let reportedHosts = (answer.hosts ?? []).filter(PairLink.isLocalAddress)

            return PairedComputer(
                name: link.computerName,
                hosts: reportedHosts.isEmpty ? link.hosts : reportedHosts,
                port: port,
                token: token,
                fingerprint: fingerprint
            )
        }

        throw failure
    }

    /// Stagger-probes `/api/state` across all candidate hosts so a dead Wi-Fi or stale VPN address does not burn 8 s
    /// sequentially or consume the one-time pairing code before finding the live pinned interface.
    private func findReachableOrder(for link: PairLink) async throws -> [String] {
        guard !link.hosts.isEmpty else {
            throw PairingError.unreachable(computer: link.computerName, hosts: link.hosts)
        }
        let probeSession = PinnedSession(pin: link.fingerprint, timeout: 4, resetOnPathChange: false)
        defer { probeSession.invalidate() }

        return try await withThrowingTaskGroup(of: ProbeResult.self) { group in
            for (index, host) in link.hosts.enumerated() {
                group.addTask {
                    if index > 0 {
                        try? await Task.sleep(nanoseconds: 150_000_000)
                    }
                    guard !Task.isCancelled,
                          let url = URL(string: "https://\(host):\(link.port)/api/state") else {
                        return .failed(wirelessRequired: false, reason: nil)
                    }
                    var request = URLRequest(url: url)
                    request.httpMethod = "GET"
                    request.timeoutInterval = 4
                    do {
                        _ = try await probeSession.data(for: request)
                        return .reached(host)
                    } catch PinnedSessionError.wirelessOrVpnRequired {
                        return .failed(wirelessRequired: true, reason: nil)
                    } catch {
                        return .failed(wirelessRequired: false, reason: Self.conciseReason(from: error))
                    }
                }
            }

            var wirelessRequired = false
            var lastReason: String?
            for try await outcome in group {
                switch outcome {
                case let .reached(winner):
                    group.cancelAll()
                    return [winner] + link.hosts.filter { $0 != winner }
                case let .failed(wireless, reason):
                    wirelessRequired = wirelessRequired || wireless
                    if let reason, !reason.isEmpty {
                        lastReason = reason
                    }
                }
            }

            if wirelessRequired {
                throw PairingError.wirelessOrVpnRequired
            }
            if probeSession.sawCertificateMismatch {
                throw PairingError.wrongCertificate(computer: link.computerName)
            }
            throw PairingError.unreachable(
                computer: link.computerName,
                hosts: link.hosts,
                detail: lastReason
            )
        }
    }

    private static func conciseReason(from error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return "timed out"
            case .cannotConnectToHost:
                return "connection refused or blocked"
            case .notConnectedToInternet, .networkConnectionLost:
                return "network unavailable"
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
