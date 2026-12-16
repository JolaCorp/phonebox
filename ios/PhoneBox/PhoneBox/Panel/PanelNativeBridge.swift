import Foundation
import WebKit

/// Exposes the small set of native panel actions that iOS can safely match.
final class PanelNativeBridge: NSObject, WKScriptMessageHandlerWithReply {
    static let messageName = "phoneboxNative"

    private let bridgeKey: String
    private let computerIDs: Set<String>
    private let onSelect: @MainActor (String) -> Void
    var onReconnect: (() -> Void)?

    init(
        bridgeKey: String,
        computers: [PairedComputer],
        onSelect: @escaping @MainActor (String) -> Void,
        onReconnect: (() -> Void)? = nil
    ) {
        self.bridgeKey = bridgeKey
        self.computerIDs = Set(computers.map(\.id))
        self.onSelect = onSelect
        self.onReconnect = onReconnect
        super.init()
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage,
        replyHandler: @escaping (Any?, String?) -> Void
    ) {
        guard message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any],
              body["key"] as? String == bridgeKey,
              let method = body["method"] as? String else {
            replyHandler(["ok": false], nil)
            return
        }

        switch method {
        case "selectPc":
            guard let id = body["id"] as? String, computerIDs.contains(id) else {
                replyHandler(["ok": false], nil)
                return
            }
            DispatchQueue.main.async { [onSelect] in
                onSelect(id)
                replyHandler(["ok": true], nil)
            }
        case "reconnect":
            // Run synchronously on WebKit's main-thread callback so stale sockets and cached host state
            // are cleared before an immediately following fetch('/agent/api/state') reaches PanelProxyHandler.
            onReconnect?()
            replyHandler(["ok": true], nil)
        default:
            replyHandler(["ok": false], nil)
        }
    }
}
