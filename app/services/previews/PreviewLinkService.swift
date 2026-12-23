import AppKit
import WebKit

/// Opens the links clicked in the preview. The page sends them here itself, because WebKit connects to a site as soon as it starts to follow a link.
final class PreviewLinkService: NSObject, WKScriptMessageHandler {
    static let name = "link"

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let address = message.body as? String, let url = URL(string: address) else { return }
        switch url.scheme?.lowercased() {
        case "http", "https", "mailto":
            NSWorkspace.shared.open(url)
        case "file" where (url.host() ?? "").isEmpty:
            // Opened as text here: another app could run the file.
            (NSDocumentController.shared as? any FileOpening)?
                .openFile(at: URL(filePath: url.path(percentEncoded: false)), asPreview: false)
        default:
            break
        }
    }
}
