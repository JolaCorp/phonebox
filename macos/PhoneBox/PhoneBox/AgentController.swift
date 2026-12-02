import AppKit
import Darwin
import Foundation

/// A phone the agent has seen recently (`GET /api/phones`).
struct Phone: Decodable, Identifiable, Equatable {
    let id: String
    let model: String?
    let lastSeen: Double?
    let via: String?
    let webviewProblem: String?
    let name: String?

    var title: String { name?.isEmpty == false ? name! : (model ?? "Phone") }
    var lastSeenDate: Date? { lastSeen.map { Date(timeIntervalSince1970: $0 / 1000) } }
    /// The agent lists a phone for a while after it goes away; one seen in the last 15 s is connected now.
    func isConnected(at now: Date) -> Bool {
        guard let date = lastSeenDate else { return false }
        return now.timeIntervalSince(date) < 15
    }
}

/// Wi-Fi & Tailscale listener (`GET /api/lan`).
struct LanStatus: Decodable, Equatable {
    let configured: Bool
    let active: Bool
    let port: Int
    let restartNeeded: Bool
    let portProblem: String?
    let hosts: [String]
    let fingerprint: String?

    var checkCode: String? {
        guard let prefix = fingerprint?.prefix(8), prefix.count == 8 else { return nil }
        let upper = prefix.uppercased()
        return "\(upper.prefix(4)) \(upper.suffix(4))"
    }
}

struct UpdateStatus: Decodable, Equatable {
    struct Status: Decodable, Equatable {
        let agentVersion: String?
        let latest: String?
        let agentUpdate: Bool?
        let releaseUrl: String?
    }
    let status: Status
}

/// Agent metadata (`GET /api/info`), including where the desktop agent writes its log file.
struct AgentInfo: Decodable, Equatable {
    let version: String?
    let configPath: String?
    let logPath: String?
}

/// A pairing attempt (`POST /api/pair/start`). The link holds a one-time code: it is shown as a QR code only.
struct PairingOffer: Decodable, Equatable {
    let enabled: Bool
    let pc: String?
    let hosts: [String]?
    let port: Int?
    let expiresAt: Double?
    let claims: Int?
    let attempt: Int64?
    let check: String?
    let link: String?

    var expiry: Date? { expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
}

private struct PairingClaims: Decodable { let claims: Int }

enum AgentState: Equatable {
    case starting
    case running
    case stopped(String)

    var label: String {
        switch self {
        case .starting: return "Starting…"
        case .running: return "Running"
        case .stopped(let why): return why
        }
    }
}

/// Owns the PhoneBox agent for the app: attaches to one that is already running on this computer (for example
/// the one launchd starts at login) or starts the copy inside the app bundle, then polls it for what the windows show.
@MainActor
final class AgentController: ObservableObject {
    static let base = URL(string: "http://127.0.0.1:8765")!

    @Published private(set) var state: AgentState = .starting
    @Published private(set) var phones: [Phone] = []
    @Published private(set) var lan: LanStatus?
    @Published private(set) var update: UpdateStatus?
    @Published private(set) var info: AgentInfo?
    /// True when this app started the agent; only then does quitting the app stop it.
    @Published private(set) var ownsAgent = false
    @Published private(set) var now = Date()

    private var process: Process?
    private var poll: Task<Void, Never>?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    var connectedPhones: [Phone] { phones.filter { $0.isConnected(at: now) } }

    nonisolated static var isSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    nonisolated static func missingAgentMessage(sandboxed: Bool) -> String {
        if sandboxed {
            return "PhoneBox Agent is not answering on 127.0.0.1:8765. Start the desktop agent (setup.sh) to connect."
        }
        return "The PhoneBox agent is not installed"
    }

    nonisolated static var realHomeDirectoryURL: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            let path = String(cString: dir)
            if !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    nonisolated static func defaultLogURL(sandboxed: Bool = isSandboxed) -> URL {
        if sandboxed {
            return realHomeDirectoryURL
                .appendingPathComponent("Library/Application Support/PhoneBox/agent.log")
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PhoneBox/agent.log")
    }

    nonisolated static var logURL: URL {
        defaultLogURL()
    }

    /// The agent inside the app bundle, else the copy setup.sh installed (non-sandboxed builds only).
    private static var agentExecutable: URL? {
        guard !isSandboxed else { return nil }
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("agent/PhoneBoxAgent")
        let installed = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PhoneBox/app/PhoneBoxAgent")
        return [bundled, installed].compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    func start() {
        guard poll == nil else { return }
        poll = Task { [weak self] in
            guard let self else { return }
            if await !self.reachable() { self.launch() }
            while !Task.isCancelled {
                await self.refresh()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    /// Stops the agent only if this app started it. A graceful SIGTERM: the agent flushes and exits on its own.
    func shutdown() {
        poll?.cancel()
        poll = nil
        guard let process, process.isRunning else { return }
        process.terminate()
        let deadline = Date().addingTimeInterval(10)
        while process.isRunning && Date() < deadline { usleep(100_000) }
    }

    func restartAgent() {
        guard state == .running else { return }
        Task {
            state = .starting
            _ = try? await post("/api/restart")
        }
    }

    private func launch() {
        guard let executable = Self.agentExecutable else {
            state = .stopped(Self.missingAgentMessage(sandboxed: Self.isSandboxed))
            return
        }
        let process = Process()
        process.executableURL = executable
        // The app draws the menu bar item itself.
        process.arguments = ["--no-menu-bar"]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            Task { @MainActor in
                guard let self, self.process === finished else { return }
                self.process = nil
                self.ownsAgent = false
            }
        }
        do {
            try process.run()
            self.process = process
            ownsAgent = true
            state = .starting
        } catch {
            state = .stopped("The agent could not start: \(error.localizedDescription)")
        }
    }

    private func reachable() async -> Bool {
        (try? await get("/api/lan", as: LanStatus.self)) != nil
    }

    private func refresh() async {
        now = Date()
        do {
            let lan = try await get("/api/lan", as: LanStatus.self)
            self.lan = lan
            state = .running
        } catch {
            lan = nil
            phones = []
            update = nil
            info = nil
            if case .starting = state, process?.isRunning == true { return }
            if state == .running || state == .starting {
                let message = Self.isSandboxed
                    ? Self.missingAgentMessage(sandboxed: true)
                    : "The agent is not answering"
                state = .stopped(message)
            }
            return
        }
        phones = (try? await get("/api/phones", as: [Phone].self)) ?? phones
        if update == nil { update = try? await get("/api/update", as: UpdateStatus.self) }
        if info == nil { info = try? await get("/api/info", as: AgentInfo.self) }
    }

    // MARK: Pairing

    func startPairing() async throws -> PairingOffer {
        let data = try await post("/api/pair/start")
        return try JSONDecoder().decode(PairingOffer.self, from: data)
    }

    func cancelPairing(attempt: Int64) async {
        _ = try? await post("/api/pair/cancel?attempt=\(attempt)")
    }

    func pairingClaims() async -> Int? {
        (try? await get("/api/pair/status", as: PairingClaims.self))?.claims
    }

    // MARK: HTTP

    private func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(from: URL(string: path, relativeTo: Self.base)!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(type, from: data)
    }

    @discardableResult
    private func post(_ path: String) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: Self.base)!)
        request.httpMethod = "POST"
        let (data, response) = try await session.data(for: request)
        guard let code = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
