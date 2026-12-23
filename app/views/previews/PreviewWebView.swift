import WebKit

/// Its menus keep only what works on text already shown. The rest would change text, or load or download pages.
final class PreviewWebView: WKWebView {
    private static let keptItems: Set = [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierCopyImage",
        "WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierShareMenu",
        "WKMenuItemIdentifierSpeechMenu",
    ]

    private static let keptActions: Set = [
        #selector(NSText.copy(_:)), #selector(NSText.selectAll(_:)),
        #selector(NSTextView.startSpeaking(_:)), #selector(NSTextView.stopSpeaking(_:)),
    ]

    /// WebKit finds out later whether text can be changed, and says yes until then.
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        guard let action = item.action, Self.keptActions.contains(action) else { return false }
        return super.validateUserInterfaceItem(item)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items = menu.items.filter { Self.keptItems.contains($0.identifier?.rawValue ?? "") }
    }
}
