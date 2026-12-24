import AppKit

/// The sidebar beside the open file.
final class MainSplitViewController: NSSplitViewController {
    struct SidebarLayout {
        var width: CGFloat
        var isCollapsed: Bool
        var place: SidebarViewController.Place?
    }

    private enum StateKey {
        static let sidebarWidth = "sidebarWidth"
        static let sidebarIsHidden = "sidebarIsHidden"
    }

    private static let sidebarWidth: CGFloat = 240
    private static let sidebarMinimum: CGFloat = 160
    /// Also the narrowest window, so the editor alone always fits.
    static let paneMinimum: CGFloat = 420

    private let opener: any FileOpening
    private let status = StatusBarModel()
    private let pane: DocumentPaneViewController
    private var folder: FolderModel?
    private var sidebar: SidebarViewController?
    private var sidebarItem: NSSplitViewItem?
    private var editor: EditorViewController?
    private var page: MarkdownPreviewViewController?
    private weak var document: TextDocument?
    /// Set once the view has a size, because a divider cannot move before.
    private var pendingSidebarWidth: CGFloat?
    private var pendingSidebarPlace: SidebarViewController.Place?
    private var hasAppeared = false
    /// The window is too narrow for the sidebar, which comes back when there is room.
    private var sidebarMadeWay = false

    init(folder: FolderModel?, opener: any FileOpening, sidebar layout: SidebarLayout?) {
        self.opener = opener
        pane = DocumentPaneViewController(status: status)
        super.init(nibName: nil, bundle: nil)
        let paneItem = NSSplitViewItem(viewController: pane)
        paneItem.minimumThickness = 240
        addSplitViewItem(paneItem)
        status.onSelectLanguage = { [weak self] in self?.document?.choose(language: $0) }
        status.onSelectLineEnding = { [weak self] in self?.document?.convert(to: $0) }
        show(folder: folder)
        if let layout { sidebarLayout = layout }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Contents

    func show(folder: FolderModel?) {
        if let sidebarItem { removeSplitViewItem(sidebarItem) }
        sidebar = nil
        sidebarItem = nil
        sidebarMadeWay = false
        pendingSidebarPlace = nil
        self.folder = folder
        folder?.addObserver(self)
        updateHint()
        guard let folder else { return }
        let sidebar = SidebarViewController(model: folder, opener: opener)
        let item = NSSplitViewItem(sidebarWithViewController: sidebar)
        item.minimumThickness = Self.sidebarMinimum
        item.maximumThickness = 480
        item.canCollapse = true
        item.canCollapseFromWindowResize = false
        // Hiding or showing the sidebar leaves the window's width alone.
        item.collapseBehavior = .preferResizingSiblingsWithFixedSplitView
        item.isCollapsed = !(UserDefaults.standard.object(forKey: SettingsConstants.showSidebarKey) as? Bool ?? true)
        insertSplitViewItem(item, at: 0)
        self.sidebar = sidebar
        sidebarItem = item
        pendingSidebarWidth = Self.sidebarWidth
        applyPendingSidebarWidth()
        makeRoom()
        selectDocumentInSidebar()
    }

    /// The sidebar says why a folder cannot be read, and that it is empty.
    private func updateHint() {
        pane.hint = switch folder?.root {
        case let root? where root.contents == .read:
            root.children.isEmpty ? (sidebarItem?.isCollapsed == true ? "This folder is empty." : "") : "Choose a file in the sidebar, or press ⌘P to find one."
        default: ""
        }
    }

    func show(document: TextDocument?) {
        self.document = document
        editor = nil
        page = nil
        if let document, document.showsPage {
            page = MarkdownPreviewViewController()
        } else if let document {
            editor = EditorViewController(textStorage: document.textStorage, highlighter: TreeSitterHighlighterService(), theme: .standard)
            editor?.delegate = self
        }
        status.position = CursorPosition(line: 1, column: 1)
        updateFormat()
        pane.show(page ?? editor, hasStatusBar: editor != nil)
        selectDocumentInSidebar()
    }

    /// Takes the language, the line ending and the text of a page from the document.
    func updateFormat() {
        guard let document else { return }
        guard document.showsPage == (page != nil) else { return show(document: document) }
        if let page {
            page.update(markdown: document.textStorage.string, baseURL: document.fileURL)
        } else {
            editor?.language = document.language
            editor?.lineEnding = document.lineEnding
            status.language = document.language
            status.lineEnding = document.lineEnding
            status.hasBOM = document.hasBOM
        }
    }

    func selectDocumentInSidebar() {
        sidebar?.selectFile(at: document?.fileURL)
    }

    func focus() {
        if let page { page.focus() } else if let textView = document?.textView { view.window?.makeFirstResponder(textView) }
    }

    /// A page has no cursor and opens where it always does.
    func moveCursor(to position: CursorPosition) {
        editor?.moveCursor(to: position)
    }

    func printOperation(fileName: String, printInfo: NSPrintInfo) -> NSPrintOperation? {
        page?.printOperation(fileName: fileName, printInfo: printInfo)
    }

    // MARK: Sidebar

    var sidebarLayout: SidebarLayout? {
        get {
            guard let sidebar, let sidebarItem else { return nil }
            return SidebarLayout(
                width: pendingSidebarWidth ?? sidebar.view.frame.width, isCollapsed: sidebarItem.isCollapsed && !sidebarMadeWay,
                place: pendingSidebarPlace ?? sidebar.place
            )
        }
        set {
            guard let newValue, let sidebarItem else { return }
            if newValue.width > 0 { pendingSidebarWidth = newValue.width }
            pendingSidebarPlace = newValue.place
            sidebarItem.isCollapsed = newValue.isCollapsed
            sidebarMadeWay = false
            applyPendingSidebarWidth()
            makeRoom()
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        hasAppeared = true
        applyPendingSidebarWidth()
        makeRoom()
    }

    /// The View menu's item. The split view answers `toggleSidebar` itself, even with no sidebar to show.
    @objc func showOrHideSidebar(_ sender: Any?) {
        toggleSidebar(sender)
    }

    override func toggleSidebar(_ sender: Any?) {
        sidebarMadeWay = false
        if let sidebarItem, sidebarItem.isCollapsed, let window = view.window, window.frame.width < Self.paneMinimum + Self.sidebarWidth {
            widenWindow(to: Self.paneMinimum + Self.sidebarWidth)
            pendingSidebarWidth = Self.sidebarWidth
            bringBack(sidebarItem)
        } else {
            super.toggleSidebar(sender)
        }
        applyPendingSidebarWidth()
        view.window?.invalidateRestorableState()
    }

    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        updateHint()
        view.window?.invalidateRestorableState()
    }

    private func applyPendingSidebarWidth() {
        guard let width = pendingSidebarWidth, hasAppeared, sidebarItem?.isCollapsed == false else { return }
        view.layoutSubtreeIfNeeded()
        splitView.setPosition(width, ofDividerAt: 0)
        pendingSidebarWidth = nil
        if let pendingSidebarPlace { sidebar?.place = pendingSidebarPlace }
        pendingSidebarPlace = nil
    }

    // MARK: Narrow windows

    private static let widthForAll = paneMinimum + sidebarMinimum

    /// Hides the sidebar as the window narrows, and brings it back as it widens.
    func makeRoom(for width: CGFloat) {
        guard let sidebarItem else { return }
        let fits = width >= Self.widthForAll
        if !fits, !sidebarItem.isCollapsed {
            sidebarItem.isCollapsed = true
            sidebarMadeWay = true
        } else if fits, sidebarMadeWay {
            sidebarMadeWay = false
            bringBack(sidebarItem)
        }
    }

    /// A sidebar coming back takes its old width, even if that pushes the window wider, so the window is put back.
    private func bringBack(_ item: NSSplitViewItem) {
        let frame = view.window?.frame
        item.isCollapsed = false
        view.layoutSubtreeIfNeeded()
        if let frame, view.window?.frame != frame { view.window?.setFrame(frame, display: true) }
    }

    private func makeRoom() {
        if hasAppeared, let window = view.window { makeRoom(for: window.frame.width) }
    }

    private func widenWindow(to width: CGFloat) {
        guard let window = view.window, window.frame.width < width else { return }
        var frame = window.frame
        frame.size.width = width
        if let screen = window.screen?.visibleFrame { frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - width)) }
        window.setFrame(frame, display: true)
    }

    // MARK: Language

    @objc func selectLanguage(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let language = LanguageID(rawValue: name) else { return }
        document?.choose(language: language)
    }

    // MARK: Restoration

    // AppKit asks the window for its state, not the controllers inside it.

    func encodeLayout(to state: NSCoder) {
        if let sidebarLayout {
            state.encode(Double(sidebarLayout.width), forKey: StateKey.sidebarWidth)
            state.encode(sidebarLayout.isCollapsed, forKey: StateKey.sidebarIsHidden)
        }
        page?.encodeRestorableState(with: state)
        editor?.encodeRestorableState(with: state)
    }

    func restoreLayout(from state: NSCoder) {
        if state.containsValue(forKey: StateKey.sidebarWidth) {
            sidebarLayout = SidebarLayout(
                width: state.decodeDouble(forKey: StateKey.sidebarWidth),
                isCollapsed: state.decodeBool(forKey: StateKey.sidebarIsHidden)
            )
        }
        page?.restoreState(with: state)
        editor?.restoreState(with: state)
    }

    // MARK: Validation

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        let menuItem = item as? NSMenuItem
        switch item.action {
        case #selector(showOrHideSidebar(_:)):
            menuItem?.title = sidebarItem?.isCollapsed == false ? "Hide Sidebar" : "Show Sidebar"
            return sidebarItem != nil
        case #selector(selectLanguage(_:)):
            menuItem?.state = menuItem?.representedObject as? String == document?.language.rawValue ? .on : .off
            return editor != nil
        default:
            return super.validateUserInterfaceItem(item)
        }
    }
}

extension MainSplitViewController: EditorViewControllerDelegate {
    func editorTextDidChange(_ editor: EditorViewController) {
        document?.saveAfterPause()
        if document?.hasUnsavedText == true { (view.window?.windowController as? EditorWindowController)?.isPreview = false }
    }

    func editor(_ editor: EditorViewController, didMoveTo position: CursorPosition) {
        status.position = position
    }
}

extension MainSplitViewController: FolderModelObserver {
    func folder(_ node: FolderNode, didRemove removed: IndexSet, insert inserted: IndexSet) { updateHint() }

    func folderDidChangeContents(_ node: FolderNode) { updateHint() }
}
