import WebKit

/// Remembers which line of the file is at the top of the page.
final class PreviewPlaceService: NSObject, WKScriptMessageHandler {
    static let name = "place"

    /// Counted from 1. The fraction is how much of the line is above the top.
    private(set) var line = 1.0
    var onChange: (() -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let line = message.body as? Double, line != self.line else { return }
        self.line = line
        onChange?()
    }
}
