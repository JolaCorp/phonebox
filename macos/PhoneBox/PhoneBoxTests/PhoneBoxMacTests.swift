import WebKit
import XCTest
@testable import PhoneBox

final class PhoneBoxMacTests: XCTestCase {
    func testLanStatusCheckCodeFormatsFirstEightHexChars() throws {
        let json = """
        {
          "configured": true,
          "active": true,
          "port": 8766,
          "restartNeeded": false,
          "portProblem": null,
          "hosts": ["192.168.43.118", "172.29.82.15"],
          "fingerprint": "404cadcf9a8da68580cc4dcc8d091118053833830126506c3d7edb90940f350a"
        }
        """
        let lan = try JSONDecoder().decode(LanStatus.self, from: Data(json.utf8))
        XCTAssertTrue(lan.active)
        XCTAssertEqual(lan.port, 8766)
        XCTAssertEqual(lan.checkCode, "404C ADCF")
    }

    func testLanStatusCheckCodeNilWhenShortOrMissing() throws {
        let json = """
        {
          "configured": false,
          "active": false,
          "port": 8766,
          "restartNeeded": false,
          "portProblem": null,
          "hosts": [],
          "fingerprint": "abc"
        }
        """
        let lan = try JSONDecoder().decode(LanStatus.self, from: Data(json.utf8))
        XCTAssertNil(lan.checkCode)
    }

    func testPhoneTitleAndConnectionWindow() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let recent = Phone(
            id: "1",
            model: "iPhone 17",
            lastSeen: (now.timeIntervalSince1970 - 5) * 1000,
            via: "Wi-Fi",
            webviewProblem: nil,
            name: ""
        )
        XCTAssertEqual(recent.title, "iPhone 17")
        XCTAssertTrue(recent.isConnected(at: now))

        let stale = Phone(
            id: "2",
            model: "iPhone 17",
            lastSeen: (now.timeIntervalSince1970 - 20) * 1000,
            via: "USB",
            webviewProblem: nil,
            name: "Desk Phone"
        )
        XCTAssertEqual(stale.title, "Desk Phone")
        XCTAssertFalse(stale.isConnected(at: now))
    }

    func testAgentInfoDecodesLogPath() throws {
        let json = """
        {
          "version": "0.10.8",
          "configPath": "/tmp/config.json",
          "logPath": "/Users/test/Library/Application Support/PhoneBox/agent.log"
        }
        """
        let info = try JSONDecoder().decode(AgentInfo.self, from: Data(json.utf8))
        XCTAssertEqual(info.version, "0.10.8")
        XCTAssertEqual(info.logPath, "/Users/test/Library/Application Support/PhoneBox/agent.log")
    }

    func testMissingAgentMessageReflectsSandboxState() {
        let sandboxMsg = AgentController.missingAgentMessage(sandboxed: true)
        XCTAssertTrue(sandboxMsg.contains("127.0.0.1:8765"))
        XCTAssertEqual(AgentController.missingAgentMessage(sandboxed: false), "The PhoneBox agent is not installed")
    }

    func testLogTailerHandlesMissingEmptyTruncatedAndLineCap() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let missing = dir.appendingPathComponent("missing.log")
        XCTAssertNil(LogTailer.tail(url: missing))

        let empty = dir.appendingPathComponent("empty.log")
        try Data().write(to: empty)
        XCTAssertEqual(LogTailer.tail(url: empty), [])

        let full = dir.appendingPathComponent("agent.log")
        let content = (1...20).map { "line-\($0)" }.joined(separator: "\n") + "\n"
        try Data(content.utf8).write(to: full)
        XCTAssertEqual(LogTailer.tail(url: full, maxBytes: 4096, maxLines: 5), ["line-16", "line-17", "line-18", "line-19", "line-20"])

        // When window is smaller than file size, the partial first line in the window is dropped cleanly.
        let windowed = try XCTUnwrap(LogTailer.tail(url: full, maxBytes: 30, maxLines: 50))
        XCTAssertFalse(windowed.isEmpty)
        XCTAssertEqual(windowed.last, "line-20")
        XCTAssertTrue(windowed.allSatisfy { $0.hasPrefix("line-") })

        // A single line larger than maxBytes still returns its trailing slice rather than claiming empty.
        let giant = dir.appendingPathComponent("giant.log")
        try Data(String(repeating: "x", count: 128).utf8).write(to: giant)
        let giantLines = try XCTUnwrap(LogTailer.tail(url: giant, maxBytes: 32, maxLines: 10))
        XCTAssertEqual(giantLines, [String(repeating: "x", count: 32)])
    }

    func testLogTailerHandlesCRLFZeroNegativeAndExactNewlineBoundary() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let crlf = dir.appendingPathComponent("crlf.log")
        try Data("alpha\r\n\r\nbeta\r\ngamma\r\n".utf8).write(to: crlf)
        XCTAssertEqual(LogTailer.tail(url: crlf), ["alpha", "beta", "gamma"])
        XCTAssertEqual(LogTailer.tail(url: crlf, maxBytes: 4096, maxLines: 0), [])
        XCTAssertEqual(LogTailer.tail(url: crlf, maxBytes: 4096, maxLines: -3), [])
        XCTAssertEqual(LogTailer.tail(url: crlf, maxBytes: 0, maxLines: 10), [])

        // Exact line boundary: byte at (size - maxBytes - 1) is '\n', so "bbbbbbbbbb" must NOT be dropped.
        let exact = dir.appendingPathComponent("exact.log")
        try Data("aaaaaaaaaa\nbbbbbbbbbb\ncccccccccc\n".utf8).write(to: exact)
        XCTAssertEqual(LogTailer.tail(url: exact, maxBytes: 22, maxLines: 10), ["bbbbbbbbbb", "cccccccccc"])

        // Mid-line boundary (1 byte inside "bbbbbbbbbb"): drops partial "bbbbbbbbb" and keeps "cccccccccc".
        XCTAssertEqual(LogTailer.tail(url: exact, maxBytes: 21, maxLines: 10), ["cccccccccc"])

        // Directory returns nil rather than pretending to be an empty file.
        XCTAssertNil(LogTailer.tail(url: dir))
    }

    func testDefaultLogURLPointsOutsideSandboxContainer() {
        let url = AgentController.defaultLogURL(sandboxed: true)
        XCTAssertFalse(url.path.contains("/Library/Containers/"), "Expected real home path, got \(url.path)")
        XCTAssertTrue(url.path.hasSuffix("/Library/Application Support/PhoneBox/agent.log"))
    }

    func testAppHostRunsInsideMacAppSandbox() {
        XCTAssertTrue(AgentController.isSandboxed, "PhoneBox.app test host must run under Mac App Sandbox")
    }

    @MainActor
    func testRestartAgentIsNoOpWhenNotRunning() {
        let controller = AgentController()
        XCTAssertEqual(controller.state, .starting)
        controller.restartAgent()
        XCTAssertEqual(controller.state, .starting)
    }

    func testLogBookmarkStoreRoundTripInSandbox() throws {
        let suiteName = "io.binteca.phonebox.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let logFile = dir.appendingPathComponent("agent.log")
        try Data("2026-12-02 23:00:00 info Host: started\n".utf8).write(to: logFile)

        try LogBookmarkStore.save(url: logFile, defaults: defaults)
        let resolved = try XCTUnwrap(LogBookmarkStore.loadURL(defaults: defaults))
        XCTAssertEqual(resolved.standardizedFileURL.path, logFile.standardizedFileURL.path)

        let scoped = resolved.startAccessingSecurityScopedResource()
        defer { if scoped { resolved.stopAccessingSecurityScopedResource() } }
        let lines = try XCTUnwrap(LogTailer.tail(url: resolved))
        XCTAssertEqual(lines, ["2026-12-02 23:00:00 info Host: started"])
    }

    func testLogViewReadCurrentPrefersSessionURLOverStaleBookmark() throws {
        let suiteName = "io.binteca.phonebox.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let oldLog = dir.appendingPathComponent("old.log")
        let newLog = dir.appendingPathComponent("new.log")
        let missingLog = dir.appendingPathComponent("missing.log")
        try Data("old-entry\n".utf8).write(to: oldLog)
        try Data("new-entry\n".utf8).write(to: newLog)

        try LogBookmarkStore.save(url: oldLog, defaults: defaults)

        // Cold launch (no sessionURL) loads the persisted bookmark.
        let cold = LogView.readCurrent(sessionURL: nil, defaults: defaults, isSandboxed: true)
        XCTAssertEqual(cold.url?.standardizedFileURL.path, oldLog.standardizedFileURL.path)
        XCTAssertEqual(cold.lines, ["old-entry"])

        // Selecting a new sessionURL takes precedence even if an older bookmark remains in defaults.
        let selected = LogView.readCurrent(sessionURL: newLog, defaults: defaults, isSandboxed: true)
        XCTAssertEqual(selected.url?.standardizedFileURL.path, newLog.standardizedFileURL.path)
        XCTAssertEqual(selected.lines, ["new-entry"])

        // An unreadable sessionURL must not silently revert to an unrelated older bookmark.
        let unreadable = LogView.readCurrent(sessionURL: missingLog, defaults: defaults, isSandboxed: true)
        XCTAssertNil(unreadable.url)
        XCTAssertNil(unreadable.lines)
    }

    @MainActor
    func testSandboxedLoopbackURLSessionAndWKWebViewLoadLiveAgent() async throws {
        XCTAssertTrue(AgentController.isSandboxed)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let infoData: Data
        do {
            let (data, response) = try await session.data(from: URL(string: "/api/info", relativeTo: AgentController.base)!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw XCTSkip("Live PhoneBoxAgent not answering HTTP 200 on 127.0.0.1:8765")
            }
            infoData = data
        } catch is XCTSkip {
            throw XCTSkip("Live PhoneBoxAgent not answering HTTP 200 on 127.0.0.1:8765")
        } catch {
            throw XCTSkip("Live PhoneBoxAgent not running on 127.0.0.1:8765: \(error.localizedDescription)")
        }

        let info = try JSONDecoder().decode(AgentInfo.self, from: infoData)
        XCTAssertFalse((info.logPath ?? "").isEmpty)

        let (lanData, lanResp) = try await session.data(from: URL(string: "/api/lan", relativeTo: AgentController.base)!)
        XCTAssertEqual((lanResp as? HTTPURLResponse)?.statusCode, 200)
        let lan = try JSONDecoder().decode(LanStatus.self, from: lanData)
        XCTAssertGreaterThan(lan.port, 0)

        // Verify WKWebView loads plain HTTP loopback 127.0.0.1:8765 inside the Mac App Sandbox.
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: WKWebViewConfiguration())
        let navDelegate = TestNavigationDelegate()
        webView.navigationDelegate = navDelegate
        let loaded = expectation(description: "WKWebView finished loading loopback PhoneBox settings")
        navDelegate.onFinish = { error in
            if let error {
                XCTFail("Sandboxed WKWebView failed to load 127.0.0.1:8765: \(error.localizedDescription)")
            }
            loaded.fulfill()
        }
        webView.load(URLRequest(url: AgentController.base))
        await fulfillment(of: [loaded], timeout: 10)

        let title = try await webView.evaluateJavaScript("document.title") as? String
        XCTAssertFalse((title ?? "").isEmpty, "Expected non-empty document.title from sandboxed WKWebView")
    }
}

private final class TestNavigationDelegate: NSObject, WKNavigationDelegate {
    var onFinish: ((Error?) -> Void)?

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onFinish?(nil)
        onFinish = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onFinish?(error)
        onFinish = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        onFinish?(error)
        onFinish = nil
    }
}
