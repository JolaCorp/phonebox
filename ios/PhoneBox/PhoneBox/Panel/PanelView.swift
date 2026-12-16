import SwiftUI
import WebKit

/// The PhoneBox panel (the same HTML/JS the Android app ships) in a WKWebView.
///
/// The page is served from the app bundle under a private `phonebox://localhost/www/…` origin, so it behaves
/// like a normal web page (modules, localStorage) while no file URL APIs exist. `/agent/*` requests never leave
/// the app as WebView requests: images go through the scheme handler and `fetch()` through the message bridge,
/// and both use the native AgentClient, which adds the Bearer token and pins the certificate.
struct PanelView: UIViewRepresentable {
    let computer: PairedComputer
    /// The other paired computers, asked when this one stops answering.
    let others: [PairedComputer]
    /// The user's own pick when this is another computer: asked now and then, and returned to once it answers.
    let preferred: PairedComputer?
    /// Incremented by native UI to trigger an immediate reconnect without recreating the WebView.
    let reconnectNonce: Int
    let onSwitch: @MainActor (_ from: String, _ to: PairedComputer) -> Void
    let onSelect: @MainActor (_ id: String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            computer: computer,
            others: others,
            preferred: preferred,
            reconnectNonce: reconnectNonce,
            onSwitch: onSwitch,
            onSelect: onSelect
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.handleReconnectNonce(reconnectNonce)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.shutdown()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let client: AgentClient
        private let schemeHandler: PanelSchemeHandler
        private let proxyHandler: PanelProxyHandler
        private let nativeBridge: PanelNativeBridge
        private let battery = PhoneBattery()
        private let pairedComputers: [PairedComputer]
        private let bridgeKey: String
        private var webView: WKWebView?
        private var loaded = false
        private var isShutDown = false
        private var lastReconnectNonce: Int
        private var resumeObserver: NSObjectProtocol?

        init(
            computer: PairedComputer,
            others: [PairedComputer],
            preferred: PairedComputer?,
            reconnectNonce: Int,
            onSwitch: @escaping @MainActor (_ from: String, _ to: PairedComputer) -> Void,
            onSelect: @escaping @MainActor (_ id: String) -> Void
        ) {
            let client = AgentClient(computer: computer, others: others, preferred: preferred, onSwitch: onSwitch)
            let key = UUID().uuidString
            self.client = client
            self.schemeHandler = PanelSchemeHandler(client: client)
            self.proxyHandler = PanelProxyHandler(client: client, bridgeKey: key)
            self.pairedComputers = [computer] + others
            self.nativeBridge = PanelNativeBridge(bridgeKey: key, computers: [computer] + others, onSelect: onSelect)
            self.bridgeKey = key
            self.lastReconnectNonce = reconnectNonce
            super.init()
            self.client.setNetworkChangeHandler { [weak self] in
                Task { @MainActor [weak self] in
                    self?.notifyNetworkChanged()
                }
            }
            self.nativeBridge.onReconnect = { [weak self] in
                self?.triggerReconnect()
            }
            // iOS suspends the app in the background: drop stale sockets and host state, reset outage timers,
            // and wake the panel immediately on return to the foreground.
            resumeObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.handleForegroundResume()
            }
        }

        func makeWebView() -> WKWebView {
            if let webView { return webView }

            let configuration = WKWebViewConfiguration()
            configuration.setURLSchemeHandler(schemeHandler, forURLScheme: PanelSchemeHandler.scheme)
            configuration.websiteDataStore = .default()
            configuration.allowsInlineMediaPlayback = true
            configuration.mediaTypesRequiringUserActionForPlayback = []
            configuration.defaultWebpagePreferences.allowsContentJavaScript = true

            // Android.battery() answers synchronously from the shim's state, so native code keeps it current. Started
            // before the shim is built, which reads the first level.
            battery.start { [weak self] in self?.pushBattery() }

            let controller = configuration.userContentController
            let shim = Self.panelShim(bridgeKey: bridgeKey, computers: pairedComputers)
            controller.addUserScript(WKUserScript(source: shim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            let languages = Self.languagesJSON()
            controller.addUserScript(WKUserScript(
                source: "window.__phoneboxLanguages = \(languages); window.__phoneboxIOS = true;",
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
            // Lift portrait page dots off the bottom edge, keep cards clear of #dots (including paused border and
            // custom pagePadding), and suppress the leaked status-LED box-shadow on #dots .dot.on.
            controller.addUserScript(WKUserScript(
                source: Self.layoutAdjustmentScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
            controller.addScriptMessageHandler(proxyHandler, contentWorld: .page, name: PanelProxyHandler.messageName)
            controller.addScriptMessageHandler(nativeBridge, contentWorld: .page, name: PanelNativeBridge.messageName)

            let webView = WKWebView(frame: .zero, configuration: configuration)
            webView.navigationDelegate = self
            webView.uiDelegate = self
            webView.isOpaque = false
            webView.backgroundColor = .black
            webView.scrollView.backgroundColor = .black
            webView.scrollView.bounces = false
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            webView.allowsBackForwardNavigationGestures = false
            webView.allowsLinkPreview = false

            self.webView = webView
            load(webView)
            return webView
        }

        private func load(_ webView: WKWebView) {
            guard !loaded else { return }
            loaded = true
            guard let url = URL(string: "\(PanelSchemeHandler.scheme)://\(PanelSchemeHandler.host)/www/index.html") else { return }
            webView.load(URLRequest(url: url))
        }

        func handleReconnectNonce(_ nonce: Int) {
            guard nonce != lastReconnectNonce else { return }
            lastReconnectNonce = nonce
            triggerReconnect()
        }

        private func triggerReconnect() {
            guard !isShutDown else { return }
            client.reconnect()
            scheduleNetworkChangedNotification()
        }

        private func handleForegroundResume() {
            guard !isShutDown else { return }
            client.appResumed()
            scheduleNetworkChangedNotification()
        }

        private func scheduleNetworkChangedNotification() {
            Task { @MainActor [weak self] in
                self?.notifyNetworkChanged()
            }
        }

        private func notifyNetworkChanged() {
            guard !isShutDown else { return }
            webView?.evaluateJavaScript(
                "if (typeof window.onNetworkChanged === 'function') window.onNetworkChanged();"
            )
        }

        func shutdown() {
            isShutDown = true
            if let resumeObserver { NotificationCenter.default.removeObserver(resumeObserver) }
            resumeObserver = nil
            nativeBridge.onReconnect = nil
            client.setNetworkChangeHandler(nil)
            battery.stop()
            proxyHandler.cancelAll()
            schemeHandler.cancelAll()
            client.invalidate()
            webView?.stopLoading()
            webView?.configuration.userContentController.removeScriptMessageHandler(forName: PanelProxyHandler.messageName)
            webView?.configuration.userContentController.removeScriptMessageHandler(forName: PanelNativeBridge.messageName)
            webView?.navigationDelegate = nil
            webView?.uiDelegate = nil
            webView = nil
        }

        private static func panelShim(bridgeKey: String, computers: [PairedComputer]) -> String {
            let source: String
            if let url = Bundle.main.url(forResource: "PanelShim", withExtension: "js"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                source = text
            } else {
                source = ""
            }
            let quotedKey = bridgeKey.replacingOccurrences(of: "'", with: "")
            let paired = computers.map { ["id": $0.id, "name": $0.name, "active": $0.id == computers.first?.id] as [String: Any] }
            let state: String
            if let data = try? JSONSerialization.data(withJSONObject: [
                "pcs": paired,
                "version": DeviceIdentity.appVersion,
                "is24Hour": Self.is24HourClock,
                "battery": PhoneBattery.snapshot(),
            ], options: [.sortedKeys]),
               let json = String(data: data, encoding: .utf8) {
                state = json
            } else {
                state = "{}"
            }
            return "window.__phoneboxBridgeKey = '\(quotedKey)'; window.__phoneboxKey = '\(quotedKey)'; window.__phoneboxIOS = true; window.__phoneboxBridgeState = \(state);\n" + source
        }

        private static var is24HourClock: Bool {
            let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
            return !format.contains("a")
        }

        private static func languagesJSON() -> String {
            let data = (try? JSONSerialization.data(withJSONObject: Locale.preferredLanguages)) ?? Data("[]".utf8)
            return String(data: data, encoding: .utf8) ?? "[]"
        }

        private static let layoutAdjustmentScript = """
            (function () {
              if (document.getElementById('pb-ios-layout')) return;
              var style = document.createElement('style');
              style.id = 'pb-ios-layout';
              style.textContent = [
                '#dots .dot.on:not(.aim) { box-shadow: none; }',
                '#dots.pagebar .dot:focus-visible { box-shadow: inset 0 0 0 1.5px var(--accent, #fff); }',
                'body:not(.controls-top):not(.pagebar-docked):not(.dots-hidden) .page { padding-bottom: 26px !important; }',
                'body.controls-top:not(.pagebar-docked):not(.dots-hidden) .page { padding-top: 26px !important; }',
                '@media (orientation: portrait) {',
                '  body:not(.controls-top):not(.pagebar-docked):not(.dots-hidden) #dots:not(.pagebar) { bottom: 10px; }',
                '  body:not(.controls-top):not(.pagebar-docked):not(.dots-hidden) .page { padding-bottom: 38px !important; }',
                '}'
              ].join('\\n');
              (document.head || document.documentElement).appendChild(style);
            })();
            """

        private func pushBattery() {
            webView?.evaluateJavaScript(
                "if (window.__phoneboxBridgeState) window.__phoneboxBridgeState.battery = \(PhoneBattery.json());"
            )
        }

        // A reload (the agent's "reload" event) runs the document-start shim again, with the level from when the
        // panel was built: bring each new document up to date.
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            pushBattery()
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            if url.scheme == PanelSchemeHandler.scheme, url.host == PanelSchemeHandler.host {
                decisionHandler(.allow)
                return
            }
            if url.absoluteString == "about:srcdoc", navigationAction.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)
                return
            }
            // Nothing inside a frame opens anything: a framed page (a plugin's, a Custom HTML widget's) must not hand an
            // address to the system browser by a link or a script. Only the panel's own page does that, below.
            if navigationAction.targetFrame?.isMainFrame == false {
                decisionHandler(.cancel)
                return
            }
            // Links the panel opens (widget shortcuts, Steam pages, …) belong to the system browser; the panel
            // itself stays on its own origin.
            if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url { UIApplication.shared.open(url) }
            return nil
        }
    }
}
