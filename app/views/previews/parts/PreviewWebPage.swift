import WebKit

/// Its menus keep only what works on text already shown. The rest would change text, or load or download pages.
final class PreviewWebPage: WKWebView {
    private static let keptItems: Set = [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierCopyImage",
        "WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierShareMenu",
        "WKMenuItemIdentifierSpeechMenu",
    ]

    private static let keptActions: Set = [
        #selector(NSText.copy(_:)), #selector(NSText.selectAll(_:)),
        #selector(NSTextView.startSpeaking(_:)), #selector(NSTextView.stopSpeaking(_:)),
    ]

    /// Files dragged onto a page belong to the window, which opens them.
    override func registerForDraggedTypes(_ newTypes: [NSPasteboard.PasteboardType]) {}

    /// Called after each click on the page and each Escape.
    var onDismiss: (() -> Void)?

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        onDismiss?()
    }

    override func keyDown(with event: NSEvent) {
        super.keyDown(with: event)
        if event.charactersIgnoringModifiers == "\u{1B}" { onDismiss?() }
    }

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
