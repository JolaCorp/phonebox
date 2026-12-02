import AppKit
import SwiftUI

enum LogTailer {
    /// Reads the last `maxBytes` of a UTF-8 log file and returns at most `maxLines` non-empty lines.
    /// Drops a leading partial line only when the read window begins mid-line.
    nonisolated static func tail(url: URL, maxBytes: UInt64 = 256 * 1024, maxLines: Int = 500) -> [String]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard maxBytes > 0, maxLines > 0 else { return [] }
        let size = (try? handle.seekToEnd()) ?? 0
        if size == 0 { return [] }

        if size > maxBytes {
            // Read one preceding byte so we know whether the window starts on an exact line boundary.
            let offset = size - maxBytes
            try? handle.seek(toOffset: offset - 1)
            let raw = (try? handle.readToEnd()) ?? Data()
            guard let precedingByte = raw.first else { return [] }
            let startsMidLine = precedingByte != 0x0A
            return parseLines(data: raw.dropFirst(), startsMidLine: startsMidLine, maxLines: maxLines)
        } else {
            try? handle.seek(toOffset: 0)
            let data = (try? handle.readToEnd()) ?? Data()
            return parseLines(data: data, startsMidLine: false, maxLines: maxLines)
        }
    }

    private nonisolated static func parseLines(data: Data, startsMidLine: Bool, maxLines: Int) -> [String] {
        var rawChunks = data.split(separator: 0x0A, omittingEmptySubsequences: false)
        if startsMidLine, rawChunks.count > 1 {
            let hasCompleteTrailingLine = rawChunks.dropFirst().contains { chunk in
                let trimmed = chunk.last == 0x0D ? chunk.dropLast() : chunk
                return !trimmed.isEmpty
            }
            if hasCompleteTrailingLine {
                rawChunks.removeFirst()
            }
        }
        let lines = rawChunks.compactMap { chunk -> String? in
            let trimmed = chunk.last == 0x0D ? chunk.dropLast() : chunk
            guard !trimmed.isEmpty else { return nil }
            return String(decoding: trimmed, as: UTF8.self)
        }
        return Array(lines.suffix(maxLines))
    }
}

enum LogBookmarkStore {
    private static let key = "phonebox.agentLogBookmark"
    private static let lock = NSLock()
    private static var cachedStandardURL: URL?

    nonisolated static func loadURL(defaults: UserDefaults = .standard, forceResolve: Bool = false) -> URL? {
        let isStandard = defaults === UserDefaults.standard
        if isStandard && !forceResolve {
            lock.lock()
            let cached = cachedStandardURL
            lock.unlock()
            if let cached { return cached }
        }
        guard let data = defaults.data(forKey: key) else {
            if isStandard { invalidateCache() }
            return nil
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            if isStandard { invalidateCache() }
            return nil
        }
        if isStale, url.startAccessingSecurityScopedResource() {
            defer { url.stopAccessingSecurityScopedResource() }
            try? save(url: url, defaults: defaults)
        }
        if isStandard {
            lock.lock()
            cachedStandardURL = url
            lock.unlock()
        }
        return url
    }

    nonisolated static func save(url: URL, defaults: UserDefaults = .standard) throws {
        let data = try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        defaults.set(data, forKey: key)
        if defaults === UserDefaults.standard {
            invalidateCache()
        }
    }

    nonisolated static func invalidateCache() {
        lock.lock()
        cachedStandardURL = nil
        lock.unlock()
    }
}

/// The tail of the agent's log file, refreshed while the view is open.
struct LogView: View {
    @EnvironmentObject private var agent: AgentController
    @State private var lines: [String] = []
    @State private var activeURL: URL?
    @State private var sessionURL: URL?
    @State private var persistenceError: String?
    @State private var readError: String?
    @State private var follow = true
    @State private var needsAccess = false

    private var bannerError: String? {
        readError ?? persistenceError
    }

    var body: some View {
        Group {
            if needsAccess {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Grant read access to PhoneBox agent.log")
                        .font(.headline)
                    Text(suggestedLogPath)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.center)
                    if let bannerError {
                        Label(bannerError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                    }
                    Button("Select agent.log…") { chooseLogFile() }
                        .buttonStyle(.borderedProminent)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    if let bannerError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(bannerError)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.bar)
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                                    Text(line)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(color(for: line))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(index)
                                }
                            }
                            .padding(12)
                        }
                        .onChange(of: lines) { _, updated in
                            if follow, !updated.isEmpty {
                                proxy.scrollTo(updated.count - 1, anchor: .bottom)
                            }
                        }
                        .onChange(of: follow) { _, enabled in
                            if enabled, !lines.isEmpty {
                                proxy.scrollTo(lines.count - 1, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Log")
        .toolbar {
            ToolbarItem { Toggle("Follow", isOn: $follow) }
            ToolbarItem {
                Button("Select Log…") { chooseLogFile() }
            }
            ToolbarItem {
                Button {
                    if let target = activeURL {
                        let scoped = target.startAccessingSecurityScopedResource()
                        defer { if scoped { target.stopAccessingSecurityScopedResource() } }
                        NSWorkspace.shared.activateFileViewerSelecting([target])
                    }
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .disabled(activeURL == nil)
            }
        }
        .task {
            while !Task.isCancelled {
                let fallbackSessionURL = sessionURL
                let result = await Task.detached { Self.readCurrent(sessionURL: fallbackSessionURL) }.value
                if let fresh = result.lines {
                    needsAccess = false
                    readError = nil
                    activeURL = result.url
                    let display = fresh.isEmpty ? ["Log file is empty: \(result.url?.path ?? suggestedLogPath)"] : fresh
                    if display != lines { lines = display }
                } else if AgentController.isSandboxed {
                    activeURL = nil
                    needsAccess = true
                } else {
                    needsAccess = false
                    readError = nil
                    activeURL = AgentController.logURL
                    let emptyMsg = ["No log yet at \(AgentController.logURL.path)"]
                    if emptyMsg != lines { lines = emptyMsg }
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private var suggestedLogPath: String {
        agent.info?.logPath ?? AgentController.defaultLogURL().path
    }

    private func chooseLogFile() {
        let panel = NSOpenPanel()
        panel.title = "Select PhoneBox agent.log"
        panel.prompt = "Allow Read Access"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let rawPath = agent.info?.logPath, !rawPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: rawPath).deletingLastPathComponent()
        } else {
            panel.directoryURL = AgentController.defaultLogURL().deletingLastPathComponent()
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        sessionURL = url
        do {
            try LogBookmarkStore.save(url: url)
            persistenceError = nil
        } catch {
            persistenceError = "Could not save persistent access across relaunches: \(error.localizedDescription)"
        }
        if let fresh = Self.readWithSecurityScope(url: url) {
            needsAccess = false
            readError = nil
            activeURL = url
            lines = fresh.isEmpty ? ["Log file is empty: \(url.path)"] : fresh
        } else {
            readError = "Could not read \(url.lastPathComponent)."
        }
    }

    private func color(for line: String) -> Color {
        if line.contains(" erro ") || line.contains(" crit ") { return .red }
        if line.contains(" warn ") { return .orange }
        return .primary
    }

    nonisolated static func readCurrent(
        sessionURL: URL?,
        defaults: UserDefaults = .standard,
        isSandboxed: Bool = AgentController.isSandboxed
    ) -> (url: URL?, lines: [String]?) {
        if let sessionURL {
            if let lines = readWithSecurityScope(url: sessionURL) {
                return (sessionURL, lines)
            }
            if let refreshed = LogBookmarkStore.loadURL(defaults: defaults, forceResolve: true),
               refreshed.standardizedFileURL == sessionURL.standardizedFileURL,
               let lines = readWithSecurityScope(url: refreshed) {
                return (refreshed, lines)
            }
            return (nil, nil)
        }
        if let bookmarked = LogBookmarkStore.loadURL(defaults: defaults) {
            if let lines = readWithSecurityScope(url: bookmarked) {
                return (bookmarked, lines)
            }
            if let refreshed = LogBookmarkStore.loadURL(defaults: defaults, forceResolve: true),
               let lines = readWithSecurityScope(url: refreshed) {
                return (refreshed, lines)
            }
        }
        if !isSandboxed {
            let fallback = AgentController.logURL
            if let lines = LogTailer.tail(url: fallback) {
                return (fallback, lines)
            }
        }
        return (nil, nil)
    }

    nonisolated private static func readWithSecurityScope(url: URL) -> [String]? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return LogTailer.tail(url: url)
    }
}
