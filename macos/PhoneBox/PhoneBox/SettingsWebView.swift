import SwiftUI
import WebKit

/// The agent's own settings page, inside the app window instead of a browser tab. It is the agent's page as it is,
/// so every option the agent has is here and stays current with the agent.
struct SettingsWebView: View {
    @EnvironmentObject private var agent: AgentController
    @State private var reloadToken = 0

    var body: some View {
        Group {
            if agent.state == .running {
                AgentPage(reloadToken: reloadToken)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "bolt.slash").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Settings open once the agent is running.")
                    Text(agent.state.label).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem {
                Button { reloadToken += 1 } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .disabled(agent.state != .running)
            }
        }
    }
}

private struct AgentPage: NSViewRepresentable {
    let reloadToken: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.load(URLRequest(url: AgentController.base))
        context.coordinator.token = reloadToken
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard context.coordinator.token != reloadToken else { return }
        context.coordinator.token = reloadToken
        view.load(URLRequest(url: AgentController.base))
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var token = 0

        /// The window shows the agent on this computer only; any other link opens in the user's browser.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.cancel) }
            if url.host == AgentController.base.host && url.port == AgentController.base.port || url.scheme == "about" {
                decisionHandler(.allow)
            } else {
                if url.scheme == "https" || url.scheme == "http" { NSWorkspace.shared.open(url) }
                decisionHandler(.cancel)
            }
        }

        /// target="_blank" links.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url, url.scheme == "https" || url.scheme == "http" {
                if url.host == AgentController.base.host && url.port == AgentController.base.port {
                    webView.load(action.request)
                } else {
                    NSWorkspace.shared.open(url)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = NSAlert()
            alert.messageText = message
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Cancel")
            completionHandler(alert.runModal() == .alertFirstButtonReturn)
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = NSAlert()
            alert.messageText = message
            alert.runModal()
            completionHandler()
        }
    }
}
