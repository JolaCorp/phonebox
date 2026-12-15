import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var agent: AgentController
    @Binding var section: SidebarSection?

    var body: some View {
        Form {
            Section("Agent") {
                LabeledContent("Status", value: agent.state.label)
                if let version = agent.update?.status.agentVersion ?? agent.info?.version {
                    LabeledContent("Version", value: version)
                }
                if agent.update?.status.agentUpdate == true, let latest = agent.update?.status.latest {
                    LabeledContent("Update available", value: latest)
                }
                if agent.state == .running {
                    LabeledContent("Started by", value: agent.ownsAgent ? "This app" : "Login item or another session")
                }
                Button("Restart Agent") { agent.restartAgent() }
                    .disabled(agent.state != .running)
            }

            Section("Phones") {
                LabeledContent("Connected over Wi-Fi / VPN", value: String(agent.connectedPhones.count))
                if agent.phones.isEmpty {
                    Text("No phone has connected yet. Pair each phone with its own Wi-Fi / VPN QR code.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(agent.phones) { phone in
                        PhoneRow(phone: phone, now: agent.now)
                    }
                }
                Button("Pair a Phone…") { section = .pair }
            }

            Section("Wi-Fi & VPN") {
                if let lan = agent.lan {
                    LabeledContent("Listening", value: lan.active ? "On, port \(lan.port)" : "Off")
                    if lan.active {
                        LabeledContent("Addresses", value: lan.hosts.joined(separator: ", "))
                        if let code = lan.checkCode {
                            LabeledContent("Check code") {
                                Text(code).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            }
                        }
                    }
                    if let problem = lan.portProblem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    if lan.restartNeeded {
                        Label("Restart the agent to apply the Wi-Fi setting.", systemImage: "arrow.clockwise")
                            .foregroundStyle(.orange)
                    }
                } else {
                    Text("Not available while the agent is not running.").foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Overview")
    }
}

private struct PhoneRow: View {
    let phone: Phone
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "wifi")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                VStack(alignment: .leading) {
                    Text(phone.title)
                    Text(phone.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Spacer()
                if phone.isConnected(at: now) {
                    Text("Connected · \(phone.via ?? "")").foregroundStyle(.green)
                } else if let seen = phone.lastSeenDate {
                    Text("Last seen \(seen.formatted(.relative(presentation: .named)))")
                        .foregroundStyle(.secondary)
                }
            }
            if let problem = phone.webviewProblem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
