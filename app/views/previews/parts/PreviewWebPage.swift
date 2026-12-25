import WebKit

/// Its menus keep only what works here. While the page is read, nothing in them changes text. None of it loads or downloads pages.
final class PreviewWebPage: WKWebView {
    private static let keptItems: Set = [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierCopyImage",
        "WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierShareMenu",
        "WKMenuItemIdentifierSpeechMenu",
    ]

    private static let removedItems: Set = [
        "WKMenuItemIdentifierReload", "WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierGoForward", "WKMenuItemIdentifierOpenLink",
        "WKMenuItemIdentifierOpenLinkInNewWindow", "WKMenuItemIdentifierDownloadLinkedFile", "WKMenuItemIdentifierDownloadImage",
        "WKMenuItemIdentifierOpenImageInNewWindow", "WKMenuItemIdentifierOpenFrameInNewWindow", "WKMenuItemIdentifierInspectElement",
    ]

    private static let keptActions: Set = [
        #selector(NSText.copy(_:)), #selector(NSText.selectAll(_:)),
        #selector(NSTextView.startSpeaking(_:)), #selector(NSTextView.stopSpeaking(_:)),
    ]

    /// Files dragged onto a page belong to the window, which opens them.
    override func registerForDraggedTypes(_ newTypes: [NSPasteboard.PasteboardType]) {}

    var isEditingPage = false
    var canUndoEdit: () -> Bool = { false }
    var canRedoEdit: () -> Bool = { false }
    var onCommand: ((PageCommand) -> Void)?
    /// WebKit writes down each key it takes, which the page's own history already does.
    private let unusedUndoManager = UndoManager()

    override var undoManager: UndoManager? { isEditingPage ? unusedUndoManager : super.undoManager }

    @objc func undo(_ sender: Any?) {
        onCommand?(.undo)
    }

    @objc func redo(_ sender: Any?) {
        onCommand?(.redo)
    }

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
        if item.action == #selector(undo(_:)) || item.action == #selector(redo(_:)) {
            guard isEditingPage else { return false }
            return item.action == #selector(undo(_:)) ? canUndoEdit() : canRedoEdit()
        }
        if isEditingPage { return super.validateUserInterfaceItem(item) }
        guard let action = item.action, Self.keptActions.contains(action) else { return false }
        return super.validateUserInterfaceItem(item)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items = menu.items.filter { item in
            let name = item.identifier?.rawValue ?? ""
            return isEditingPage ? !Self.removedItems.contains(name) : Self.keptItems.contains(name)
        }
    }
}
