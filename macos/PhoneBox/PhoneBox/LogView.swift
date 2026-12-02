import SwiftUI

/// The tail of the agent's log file, refreshed while the view is open.
struct LogView: View {
    @State private var lines: [String] = []
    @State private var follow = true

    var body: some View {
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
            .onChange(of: lines.count) { _, count in
                if follow, count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
            }
        }
        .navigationTitle("Log")
        .toolbar {
            ToolbarItem { Toggle("Follow", isOn: $follow) }
            ToolbarItem {
                Button { NSWorkspace.shared.activateFileViewerSelecting([AgentController.logURL]) } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
            }
        }
        .task {
            while !Task.isCancelled {
                let fresh = await Task.detached { Self.tail() }.value
                if fresh != lines { lines = fresh }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func color(for line: String) -> Color {
        if line.contains(" erro ") || line.contains(" crit ") { return .red }
        if line.contains(" warn ") { return .orange }
        return .primary
    }

    /// The last 256 KB of the log, at most 500 lines.
    nonisolated private static func tail() -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: AgentController.logURL) else {
            return ["No log yet at \(AgentController.logURL.path)"]
        }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let window: UInt64 = 256 * 1024
        try? handle.seek(toOffset: size > window ? size - window : 0)
        let data = (try? handle.readToEnd()) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        if size > window, !lines.isEmpty { lines.removeFirst() }
        return Array(lines.suffix(500))
    }
}
