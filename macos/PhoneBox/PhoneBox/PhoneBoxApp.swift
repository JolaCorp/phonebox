import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var agent: AgentController?

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { agent?.shutdown() }
    }

    /// Closing the window leaves PhoneBox in the menu bar, where the phone panel still needs the agent.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct PhoneBoxApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var agent = AgentController()

    var body: some Scene {
        Window("PhoneBox", id: "main") {
            MainWindow()
                .environmentObject(agent)
                .frame(minWidth: 860, minHeight: 560)
                .onAppear {
                    delegate.agent = agent
                    agent.start()
                }
        }
        .defaultSize(width: 1080, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button("Restart Agent") { agent.restartAgent() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(agent.state != .running)
            }
        }

        MenuBarExtra {
            MenuBarContent()
                .environmentObject(agent)
        } label: {
            Image(systemName: agent.connectedPhones.isEmpty ? "iphone" : "iphone.radiowaves.left.and.right")
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject private var agent: AgentController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("Agent: \(agent.state.label)")
        let connected = agent.connectedPhones
        if connected.isEmpty {
            Text("No phone connected")
        } else {
            ForEach(connected) { phone in
                Text("\(phone.title) · \(phone.via ?? "connected")")
            }
        }
        Divider()
        Button("Open PhoneBox") { show(.overview) }
        Button("Pair a Phone…") { show(.pair) }
        Button("Settings…") { show(.settings) }
        Divider()
        Button("Restart Agent") { agent.restartAgent() }
            .disabled(agent.state != .running)
        Button("Quit PhoneBox") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func show(_ section: SidebarSection) {
        NotificationCenter.default.post(name: .showSection, object: section)
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension Notification.Name {
    static let showSection = Notification.Name("PhoneBoxShowSection")
}
