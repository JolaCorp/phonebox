import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case overview, pair, settings, log

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .pair: return "Pair a Phone"
        case .settings: return "Settings"
        case .log: return "Log"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .pair: return "qrcode"
        case .settings: return "slider.horizontal.3"
        case .log: return "text.alignleft"
        }
    }
}

struct MainWindow: View {
    @EnvironmentObject private var agent: AgentController
    @State private var section: SidebarSection? = .overview

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $section) { item in
                Label(item.title, systemImage: item.symbol).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) { statusFooter }
        } detail: {
            switch section ?? .overview {
            case .overview: OverviewView(section: $section)
            case .pair: PairView(section: $section)
            case .settings: SettingsWebView()
            case .log: LogView()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSection)) { note in
            if let target = note.object as? SidebarSection { section = target }
        }
    }

    private var statusFooter: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(agent.state == .running ? Color.green : (agent.state == .starting ? .orange : .red))
                .frame(width: 8, height: 8)
            Text(agent.state.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
