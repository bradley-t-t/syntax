import AppKit

/// One window, or one tab, showing a document, a folder, or both.
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private static let frameName = "Editor"
    private static let folderKey = "folder"

    private let content: MainSplitViewController
    private let opener: any FileOpening
    private var quickOpenPanel: QuickOpenPanelController?
    /// The tab to appear beside, until the window is first shown.
    private weak var tabHost: NSWindow?
    private var wasShown = false

    var folder: FolderModel? {
        didSet {
            guard folder !== oldValue else { return }
            quickOpenPanel = nil
            content.show(folder: folder)
            applyFolder()
        }
    }

    /// A tab that the next single click in the sidebar may reuse.
    var isPreview = false {
        didSet { if isPreview != oldValue { updateTab() } }
    }

    init(folder: FolderModel?, opener: any FileOpening, beside host: EditorWindowController?) {
        self.folder = folder
        self.opener = opener
        tabHost = host?.window
        content = MainSplitViewController(folder: folder, opener: opener, layout: host?.content.panelLayout)
        let window = NSWindow(contentViewController: content)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.identifier = NSUserInterfaceItemIdentifier("editor")
        window.toolbarStyle = .unified
        window.tabbingMode = .preferred
        window.backgroundColor = ThemeService.shared.theme.background
        window.titlebarAppearsTransparent = true
        window.registerForDraggedTypes([.fileURL])
        window.minSize = NSSize(width: MainSplitViewController.paneMinimum, height: 240)
        window.setContentSize(NSSize(width: 1180, height: 720))
        super.init(window: window)
        window.delegate = self
        if let host = host?.window {
            window.setFrame(host.frame, display: false)
        } else {
            placeWindow(window)
        }
        window.toolbar = makeToolbar()
        content.onPageChange = { [weak self] in self?.updateEditItem() }
        applyFolder()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: ThemeService.didChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var document: AnyObject? {
        didSet {
            guard document !== oldValue else { return }
            content.show(document: textDocument)
            if document == nil { isPreview = false }
            applyRestoration()
            updateTitle()
            // The sidebar keeps the keyboard while files are looked at from there.
            if document != nil, window?.firstResponder === window { content.focus() }
        }
    }

    var textDocument: TextDocument? { document as? TextDocument }

    /// Nothing here would be lost by showing another document.
    var isEmpty: Bool { textDocument?.isUntouched ?? true }

    var isReplaceablePreview: Bool { isPreview && textDocument?.hasUnsavedText != true }

    /// Every window in this one's tab group, itself included and first.
    var tabs: [EditorWindowController] {
        let others = window?.tabbedWindows?.compactMap { $0.windowController as? EditorWindowController } ?? []
        return [self] + others.filter { $0 !== self }
    }

    /// The files in this window's tabs, in the order of the tabs.
    func updateOpenFiles(among open: [EditorWindowController]) {
        let group = window?.tabGroup?.windows.compactMap { $0.windowController as? EditorWindowController } ?? [self]
        content.show(openFiles: group.filter { tab in tab.document != nil && open.contains { $0 === tab } }.map {
            NavigatorModel.OpenFile(id: ObjectIdentifier($0), name: $0.textDocument?.displayName ?? "", isCurrent: $0 === self)
        })
    }

    /// Shows a folder beside the files already open here.
    func showFolder(at url: URL) {
        guard let model = SyntaxDocumentController.current?.folderModel(for: url) else { return }
        for tab in tabs { tab.folder = model }
    }

    @objc private func themeDidChange() {
        window?.backgroundColor = ThemeService.shared.theme.background
    }

    func moveCursor(to position: CursorPosition) {
        content.moveCursor(to: position)
    }

    func focusContent() {
        content.focus()
    }

    func printOperation(fileName: String, printInfo: NSPrintInfo) -> NSPrintOperation? {
        content.printOperation(fileName: fileName, printInfo: printInfo)
    }

    func documentFormatDidChange() {
        content.updateFormat()
    }

    // MARK: Resizing

    // Asked before the window changes size, because the panes on show set how narrow it can get.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        content.makeRoom(for: frameSize.width, isWide: false)
        return frameSize
    }

    func windowDidResize(_ notification: Notification) {
        guard let window else { return }
        content.makeRoom(for: window.frame.width)
        content.applyPendingWidths()
    }

    // MARK: Showing

    override func showWindow(_ sender: Any?) {
        guard let window else { return }
        if !wasShown {
            wasShown = true
            if let tabHost {
                tabHost.addTabbedWindow(window, ordered: .above)
            } else {
                // Without this macOS adds every new window to the front one's tabs.
                window.tabbingMode = .disallowed
                defer { window.tabbingMode = .preferred }
                super.showWindow(sender)
                return
            }
        }
        super.showWindow(sender)
    }

    private func placeWindow(_ window: NSWindow) {
        if !window.setFrameUsingName(Self.frameName) { window.center() }
        guard let front = NSApp.mainWindow, front.frame.origin == window.frame.origin else { return }
        window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: front.frame.minX, y: front.frame.maxY)))
    }

    private func applyFolder() {
        guard let window else { return }
        // Windows of different folders never merge into one set of tabs.
        window.tabbingIdentifier = folder?.rootURL.path ?? "files"
        applyRestoration()
        updateTitle()
    }

    private func applyRestoration() {
        guard let window else { return }
        window.isRestorable = document != nil || folder != nil
        window.restorationClass = document == nil ? FolderWindowRestoration.self : SyntaxDocumentController.self
        window.invalidateRestorableState()
    }

    // MARK: Title

    override func synchronizeWindowTitleWithDocumentName() {
        super.synchronizeWindowTitleWithDocumentName()
        textDocument?.updateLanguage()
        updateTitle()
    }

    private func updateTitle() {
        guard let window else { return }
        let folderName = folder?.rootURL.lastPathComponent
        if document == nil {
            window.title = folderName ?? "Syntax"
            window.subtitle = ""
            window.representedURL = folder?.rootURL
        } else {
            window.subtitle = folderName ?? ""
        }
        content.selectDocumentInSidebar()
        updateTab()
        SyntaxDocumentController.current?.windowsDidChange()
    }

    private func updateTab() {
        guard let window else { return }
        guard isPreview else {
            window.tab.attributedTitle = nil
            return
        }
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        window.tab.attributedTitle = NSAttributedString(string: window.title, attributes: [.font: italic])
    }

    // MARK: Menu actions

    @objc func quickOpen(_ sender: Any?) {
        guard let folder, let window else { return }
        let panel = quickOpenPanel ?? QuickOpenPanelController(model: folder, opener: opener)
        quickOpenPanel = panel
        panel.show(relativeTo: window)
    }

    // MARK: Window delegate

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { textDocument?.undoManager }

    func windowWillClose(_ notification: Notification) {
        window?.saveFrame(usingName: Self.frameName)
        SyntaxDocumentController.current?.windowWillClose(self)
    }

    func windowDidBecomeMain(_ notification: Notification) {
        SyntaxDocumentController.current?.windowsDidChange()
    }

    /// The panels look the same in every tab, so the others take on their widths, open folders and place as this one is left.
    func windowDidResignMain(_ notification: Notification) {
        let layout = content.panelLayout
        for tab in tabs.dropFirst() where tab.folder === folder { tab.content.panelLayout = layout }
    }

    func window(_ window: NSWindow, willEncodeRestorableState state: NSCoder) {
        if let folder { state.encode(folder.rootURL.path as NSString, forKey: Self.folderKey) }
        content.encodeLayout(to: state)
    }

    func window(_ window: NSWindow, didDecodeRestorableState state: NSCoder) {
        if folder == nil, let url = Self.folderURL(in: state) {
            folder = SyntaxDocumentController.current?.folderModel(for: url)
        }
        content.restoreLayout(from: state)
        wasShown = true
    }

    /// Nil when the folder is gone.
    static func folderURL(in state: NSCoder) -> URL? {
        guard let path = state.decodeObject(of: NSString.self, forKey: folderKey) as String? else { return nil }
        let url = URL(filePath: path, directoryHint: .isDirectory)
        return (try? FileKindService.kind(of: url)) == .folder ? url : nil
    }
}

// MARK: - Files dragged in

/// The window hands its drags to its delegate. A view that takes drags of its own passes on the ones with files.
extension EditorWindowController: NSDraggingDestination {
    func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        sender.draggedFiles.isEmpty ? [] : .copy
    }

    func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let files = sender.draggedFiles
        guard !files.isEmpty else { return false }
        NSApp.activate()
        // From here on they open as they do from Finder: beside others of their folder, or in another window.
        window?.makeKeyAndOrderFront(nil)
        for file in files { opener.openFile(at: file, asPreview: false) }
        return true
    }
}

@MainActor
extension NSDraggingInfo {
    /// The files and folders dragged from another app.
    var draggedFiles: [URL] {
        draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}

// MARK: - Toolbar

extension EditorWindowController: NSToolbarDelegate {
    private func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: "panels")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        return toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.editItem, .inspectorTrackingSeparator, .flexibleSpace, .toggleInspector]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    private static let editItem = NSToolbarItem.Identifier("editPage")

    private func updateEditItem() {
        guard let item = window?.toolbar?.items.first(where: { $0.itemIdentifier == Self.editItem }) else { return }
        setUp(item)
    }

    private func setUp(_ item: NSToolbarItem) {
        let isEditing = content.isEditingPage
        item.isHidden = isEditing == nil
        item.title = isEditing == true ? "Done" : "Edit"
        item.toolTip = isEditing == true ? "Stop Editing Page" : "Edit Page"
        item.style = isEditing == true ? .prominent : .plain
    }

    /// AppKit makes the system's own items.
    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard identifier == Self.editItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = "Edit Page"
        item.isBordered = true
        item.target = content
        item.action = #selector(MainSplitViewController.togglePageEditing(_:))
        setUp(item)
        return item
    }
}

extension EditorWindowController: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(quickOpen(_:)) ? folder != nil : true
    }
}
