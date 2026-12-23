import WebKit

/// Its context menu keeps only what works on text already shown; the rest would load or download pages.
final class PreviewWebView: WKWebView {
    private static let keptItems: Set = [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierCopyImage",
        "WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierShareMenu",
        "WKMenuItemIdentifierSpeechMenu",
    ]

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items = menu.items.filter { Self.keptItems.contains($0.identifier?.rawValue ?? "") }
    }
}
