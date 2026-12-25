import WebKit

/// Receives what the page says while it is edited: its new text, and what the cursor is in.
final class PageEditService: NSObject, WKScriptMessageHandler {
    static let name = "edit"

    var onText: ((String) -> Void)?
    var onFormat: ((PageFormat) -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let text = message.body as? String {
            onText?(text)
        } else if let body = message.body as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: body),
                  let format = try? JSONDecoder().decode(PageFormat.self, from: data) {
            onFormat?(format)
        }
    }
}
