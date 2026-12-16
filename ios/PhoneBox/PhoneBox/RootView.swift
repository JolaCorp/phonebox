import SwiftUI
import PhoneBoxKit

struct RootView: View {
    @EnvironmentObject private var pairing: PairingStore

    var body: some View {
        Group {
            if let computer = pairing.computer {
                PanelScreen(computer: computer)
            } else {
                UnpairedView()
            }
        }
        .sheet(item: $pairing.incomingPairLink) { link in
            PairConfirmationView(
                link: link,
                busy: pairing.isPairing,
                errorMessage: pairing.errorMessage,
                onCancel: { pairing.clearIncomingPairLink(link) },
                onConfirm: {
                    Task { @MainActor in
                        await pairing.pair(with: link)
                        if pairing.errorMessage == nil {
                            pairing.clearIncomingPairLink(link)
                        }
                    }
                }
            )
            .presentationDetentsCompat()
        }
    }
}

/// What the panel's client is built from; when any of it changes, the panel and its client are built again.
private struct PanelIdentity: Hashable {
    let shown: PairedComputer
    let pick: String?
    let paired: [PairedComputer]
}

/// The panel shares the screen with a paired-computers options button: details, switching, pairing and Forget.
/// On notched and Dynamic Island iPhones the button sits inside the unused safe area (beside the Dynamic Island
/// or notch in portrait, or at the top of the trailing safe area in landscape) so no dedicated toolbar bar pushes
/// the panel down. The panel itself stays inside SwiftUI's native safe area so container insets and software
/// keyboard avoidance work without double padding. The button and its sheets stay put while the panel under them
/// is built again, so a switch of computers never closes the options sheet or loses a pairing link being entered there.
private struct PanelScreen: View {
    let computer: PairedComputer
    @EnvironmentObject private var pairing: PairingStore
    @State private var showingOptions = false
    @State private var reconnectNonce = 0

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            GeometryReader { proxy in
                let layout = PanelChromeLayout.resolve(
                    topSafeArea: Double(proxy.safeAreaInsets.top),
                    trailingSafeArea: Double(proxy.safeAreaInsets.trailing)
                )

                ZStack(alignment: .topTrailing) {
                    // A new identity builds the panel again with a fresh client: switching computers (a page with
                    // that computer's layout), pairing or forgetting one (the others to ask), pairing the same computer again
                    // (new addresses or token), or a new pick (the computer to go back to, even when the pick is the computer
                    // already on screen). An outstanding probe or pick check of the old client is discarded.
                    PanelBody(
                        computer: computer,
                        others: pairing.others,
                        preferred: pairing.pickElsewhere,
                        reconnectNonce: reconnectNonce
                    )
                        .id(PanelIdentity(shown: computer, pick: pairing.preferredID, paired: pairing.computers))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, CGFloat(layout.panelTopInset))

                    Button {
                        showingOptions = true
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 19))
                            .frame(width: CGFloat(PanelChromeLayout.buttonSize), height: CGFloat(PanelChromeLayout.buttonSize))
                            .contentShape(Rectangle())
                    }
                    .contextMenu {
                        Button {
                            reconnectNonce &+= 1
                        } label: {
                            Label("Reconnect now", systemImage: "arrow.clockwise")
                        }
                        Button {
                            showingOptions = true
                        } label: {
                            Label("Paired computers", systemImage: "desktopcomputer")
                        }
                    }
                    .accessibilityLabel("Paired computers")
                    .accessibilityAction(named: "Reconnect now") {
                        reconnectNonce &+= 1
                    }
                    .padding(.top, CGFloat(layout.buttonTopPadding))
                    .padding(.trailing, CGFloat(layout.buttonTrailingPadding))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .ignoresSafeArea()
                }
            }
        }
        .sheet(isPresented: $showingOptions) {
            ComputerOptionsView(computer: computer, onReconnect: { reconnectNonce &+= 1 })
                .environmentObject(pairing)
        }
    }
}

/// The part built again with each identity: the WebView, and its client.
private struct PanelBody: View {
    let computer: PairedComputer
    let others: [PairedComputer]
    let preferred: PairedComputer?
    let reconnectNonce: Int
    @EnvironmentObject private var pairing: PairingStore

    var body: some View {
        PanelView(
            computer: computer,
            others: others,
            preferred: preferred,
            reconnectNonce: reconnectNonce,
            onSwitch: { from, found in pairing.follow(from: from, to: found.id) },
            onSelect: { id in pairing.choose(id, from: computer.id) }
        )
    }
}

private struct ComputerOptionsView: View {
    let computer: PairedComputer
    let onReconnect: () -> Void
    @EnvironmentObject private var pairing: PairingStore
    @Environment(\.dismiss) private var dismiss
    @State private var addingComputer = false

    var body: some View {
        CompatNavigation {
            Form {
                if pairing.errorMessage != nil || pairing.linkErrorMessage != nil {
                    Section {
                        if let message = pairing.errorMessage {
                            Label(message, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                        if let message = pairing.linkErrorMessage {
                            Label(message, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Section {
                    ForEach(pairing.computers) { item in
                        Button {
                            pairing.choose(item.id)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).foregroundStyle(.primary)
                                    Text(item.hosts.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if item.id == pairing.preferredID, item.id != computer.id {
                                        Text("Your pick: shown again once it answers")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }
                                }
                                Spacer()
                                if item.id == computer.id {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        // offsets point into the list as it is now: turn them into ids before anything is removed
                        pairing.forget(Set(offsets.map { pairing.computers[$0].id }))
                    }
                    Button {
                        addingComputer = true
                    } label: {
                        Label("Pair another computer", systemImage: "plus.circle")
                    }
                } header: {
                    Text("Computers")
                } footer: {
                    Text("Tap a computer to show it. When it hasn't answered for 30 seconds, PhoneBox shows another paired computer that answers, and goes back to yours once it answers again. Pair each operating system of a dual-boot PC once (Windows and macOS run separate agents), and the panel follows whichever is running.")
                }
                Section("This computer") {
                    InfoRow("Name", value: computer.name)
                    InfoRow("Addresses", value: computer.hosts.joined(separator: ", "))
                    InfoRow("Port", value: String(computer.port))
                    Button {
                        onReconnect()
                        dismiss()
                    } label: {
                        Label("Reconnect now", systemImage: "arrow.clockwise")
                    }
                }
                Section("Certificate") {
                    Text(computer.fingerprint)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    InfoRow("Check code", value: computer.checkCode)
                        .font(.system(.body, design: .monospaced))
                }
                Section {
                    Button("Forget this computer", role: .destructive) {
                        pairing.forget(computer.id)
                        if pairing.errorMessage == nil { dismiss() }
                    }
                } footer: {
                    Text("Pairings live in the iOS Keychain. Forgetting one removes that computer's agent token from this iPhone.")
                }
            }
            .navigationTitle("Paired computers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .compatMediumLargeDetents()
        .sheet(isPresented: $addingComputer) {
            UnpairedView(addingAnother: true) { addingComputer = false }
                .environmentObject(pairing)
        }
    }
}
