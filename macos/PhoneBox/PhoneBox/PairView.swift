import CoreImage.CIFilterBuiltins
import SwiftUI

/// Pairing over Wi-Fi or Tailscale: asks the agent for a one-time pairing link and shows it as a QR code with the
/// check code the phone must show too. The link itself is never displayed or copied.
struct PairView: View {
    @EnvironmentObject private var agent: AgentController
    @Binding var section: SidebarSection?
    @State private var offer: PairingOffer?
    @State private var qr: NSImage?
    @State private var message: String?
    @State private var claimsAtStart = 0
    @State private var paired = false
    @State private var watcher: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if paired {
                    Label("A phone paired with this Mac.", systemImage: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.green)
                    Button("Pair Another Phone") { Task { await begin() } }
                } else if let offer, offer.enabled, let qr {
                    Text("Scan with the PhoneBox app")
                        .font(.title2.weight(.semibold))
                    Image(nsImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 260, height: 260)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(.white))
                    if let check = offer.check {
                        VStack(spacing: 4) {
                            Text("Check code").font(.caption).foregroundStyle(.secondary)
                            Text(check).font(.system(size: 30, weight: .semibold, design: .monospaced))
                            Text("The phone shows the same code before it pairs. If it differs, cancel on the phone.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let expiry = offer.expiry {
                        Text("This code expires \(expiry.formatted(.relative(presentation: .named))).")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if let hosts = offer.hosts, let port = offer.port {
                        Text("The phone must reach \(hosts.joined(separator: " or ")) on port \(String(port)).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("New Code") { Task { await begin() } }
                } else if let offer, !offer.enabled {
                    Label("Wi-Fi & Tailscale is off", systemImage: "wifi.slash").font(.title3)
                    Text("Turn on “Let the phone connect without the USB cable” in Settings › General, then restart the agent. A phone on a USB cable needs no pairing.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 440)
                    Button("Open Settings") { section = .settings }
                } else if let message {
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Try Again") { Task { await begin() } }
                } else {
                    ProgressView()
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Pair a Phone")
        .task { await begin() }
        .onDisappear { Task { await end() } }
    }

    private func begin() async {
        await end()
        paired = false
        message = nil
        do {
            let fresh = try await agent.startPairing()
            offer = fresh
            qr = fresh.link.flatMap(Self.qrImage)
            claimsAtStart = fresh.claims ?? 0
            guard fresh.enabled else { return }
            watcher = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if let claims = await agent.pairingClaims(), claims > claimsAtStart {
                        paired = true
                        offer = nil
                        qr = nil
                        return
                    }
                }
            }
        } catch {
            offer = nil
            message = "The agent did not answer. Check that it is running."
        }
    }

    /// Leaving the screen withdraws the one-time code.
    private func end() async {
        watcher?.cancel()
        watcher = nil
        if let attempt = offer?.attempt, offer?.enabled == true, !paired {
            await agent.cancelPairing(attempt: attempt)
        }
        offer = nil
        qr = nil
    }

    private static func qrImage(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: output.extent.width, height: output.extent.height))
    }
}
