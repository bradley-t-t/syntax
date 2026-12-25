import AppKit
import SwiftUI

/// The open file between the navigator and the assistant.
final class MainSplitViewController: NSSplitViewController {
    struct PanelLayout {
        var sidebarWidth: CGFloat
        var isSidebarHidden: Bool
        var assistantWidth: CGFloat
        var isAssistantHidden: Bool
        var mode: NavigatorModel.Mode?
        var place: SidebarViewController.Place?
    }

    private enum StateKey {
        static let sidebarWidth = "sidebarWidth"
        static let sidebarIsHidden = "sidebarIsHidden"
        static let assistantWidth = "assistantWidth"
        static let assistantIsHidden = "assistantIsHidden"
        static let navigatorMode = "navigatorMode"
    }

    /// Also the narrowest window, so the editor alone always fits.
    static let paneMinimum: CGFloat = 420

    private let status = StatusBarModel()
    private let pane: DocumentPaneViewController
    private let navigator: NavigatorViewController
    private let assistant = AssistantPanel()
    private let sidebarPanel: SidePanel
    private let assistantPanel: SidePanel
    /// The panel that stays when only one fits: the one last asked for.
    private lazy var preferredPanel = sidebarPanel
    private var folder: FolderModel?
    private var editor: EditorViewController?
    private var page: MarkdownPreviewViewController?
    private weak var document: TextDocument?
    private var pendingPlace: SidebarViewController.Place?
    private var hasAppeared = false
    /// The window can be too wide for a moment meanwhile, and its size then says nothing.
    private var isBringingBack = false

    init(folder: FolderModel?, opener: any FileOpening, layout: PanelLayout?) {
        pane = DocumentPaneViewController(status: status)
        navigator = NavigatorViewController(opener: opener)
        let chat = NSHostingController(rootView: AssistantView(panel: assistant))
        // The width belongs to the user, not to the longest line.
        chat.sizingOptions = []
        sidebarPanel = SidePanel(
            item: NSSplitViewItem(sidebarWithViewController: navigator),
            minimum: 180, maximum: 480, usualWidth: 240, shownKey: SettingsConstants.showSidebarKey
        )
        assistantPanel = SidePanel(
            item: NSSplitViewItem(inspectorWithViewController: chat),
            minimum: 280, maximum: 640, usualWidth: 340, shownKey: SettingsConstants.showAssistantKey
        )
        super.init(nibName: nil, bundle: nil)
        let paneItem = NSSplitViewItem(viewController: pane)
        paneItem.minimumThickness = 240
        for item in [sidebarPanel.item, paneItem, assistantPanel.item] { addSplitViewItem(item) }
        status.onSelectLanguage = { [weak self] in self?.document?.choose(language: $0) }
        status.onSelectLineEnding = { [weak self] in self?.document?.convert(to: $0) }
        navigator.onSelectItem = { [weak self] in self?.show($0) }
        show(folder: folder)
        if let layout { panelLayout = layout }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Contents

    func show(folder: FolderModel?) {
        pendingPlace = nil
        self.folder = folder
        folder?.addObserver(self)
        navigator.show(folder: folder)
        updateHint()
        selectDocumentInSidebar()
    }

    /// The sidebar says why a folder cannot be read, and that it is empty.
    private func updateHint() {
        pane.hint = switch folder?.root {
        case let root? where root.contents == .read:
            root.children.isEmpty ? (!sidebarPanel.isShown ? "This folder is empty." : "") : "Choose a file in the sidebar, or press ⌘P to find one."
        default: ""
        }
    }

    func show(document: TextDocument?) {
        self.document = document
        editor = nil
        page = nil
        if let document, document.showsPage {
            page = MarkdownPreviewViewController()
            page?.onEditingChange = { [weak self] in self?.onPageChange?() }
            page?.onEdit = { [weak self] in self?.pageDidChange(to: $0) }
        } else if let document {
            editor = EditorViewController(textStorage: document.textStorage, highlighter: TreeSitterHighlighterService(), theme: ThemeService.shared.theme)
            editor?.delegate = self
        }
        status.position = CursorPosition(line: 1, column: 1)
        navigator.model.cursorLine = 1
        if assistant.conversation !== document?.conversation { assistant.conversation = document?.conversation }
        updateFormat()
        navigator.showOutline(of: document)
        pane.show(page ?? editor, hasStatusBar: editor != nil)
        selectDocumentInSidebar()
        onPageChange?()
    }

    /// Takes the language, the line ending and the text of a page from the document.
    func updateFormat() {
        guard let document else { return }
        guard document.showsPage == (page != nil) else { return show(document: document) }
        if let page {
            page.update(markdown: document.textStorage.string, baseURL: document.fileURL)
            navigator.showOutline(of: document)
        } else {
            editor?.language = document.language
            editor?.lineEnding = document.lineEnding
            status.language = document.language
            status.lineEnding = document.lineEnding
            status.hasBOM = document.hasBOM
            navigator.showOutline(of: document)
        }
    }

    // MARK: Editing a page

    /// Called when a page is shown, or its editing starts or ends.
    var onPageChange: (() -> Void)?

    /// Nil when there is no page, or none that can be edited.
    var isEditingPage: Bool? {
        guard let page, let document, document.canEditPage else { return nil }
        return page.isEditing
    }

    @objc func togglePageEditing(_ sender: Any?) {
        guard let isEditingPage else { return }
        page?.setEditing(!isEditingPage)
    }

    private func pageDidChange(to text: String) {
        guard let document else { return }
        DocumentTextService.take(text, fromPageOf: document)
        navigator.showOutline(of: document)
    }

    func selectDocumentInSidebar() {
        navigator.selectFile(at: document?.fileURL)
    }

    func show(openFiles: [NavigatorModel.OpenFile]) {
        navigator.model.openFiles = openFiles
    }

    private func show(_ item: OutlineItem) {
        navigator.model.cursorLine = item.line
        if let page {
            page.scrollToLine(Double(item.line))
        } else {
            editor?.moveCursor(to: CursorPosition(line: item.line, column: 1))
            focus()
        }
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

    // MARK: Panels

    var panelLayout: PanelLayout {
        get {
            PanelLayout(
                sidebarWidth: sidebarPanel.width, isSidebarHidden: !sidebarPanel.isWanted,
                assistantWidth: assistantPanel.width, isAssistantHidden: !assistantPanel.isWanted,
                mode: navigator.chosenMode, place: pendingPlace ?? navigator.place
            )
        }
        set {
            sidebarPanel.set(width: newValue.sidebarWidth, isHidden: newValue.isSidebarHidden)
            assistantPanel.set(width: newValue.assistantWidth, isHidden: newValue.isAssistantHidden)
            if navigator.chosenMode != newValue.mode { navigator.chosenMode = newValue.mode }
            pendingPlace = newValue.place
            applyPendingWidths()
            makeRoom()
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        hasAppeared = true
        makeRoom()
        applyPendingWidths()
    }

    /// The View menu's items. The split view answers its own two actions without asking `validateUserInterfaceItem`.
    @objc func showOrHideSidebar(_ sender: Any?) {
        toggleSidebar(sender)
    }

    @objc func showOrHideAssistant(_ sender: Any?) {
        toggleInspector(sender)
    }

    override func toggleSidebar(_ sender: Any?) {
        toggle(sidebarPanel, beside: assistantPanel) { super.toggleSidebar(sender) }
    }

    override func toggleInspector(_ sender: Any?) {
        toggle(assistantPanel, beside: sidebarPanel) { super.toggleInspector(sender) }
        if assistantPanel.isShown { assistant.focusCount += 1 } else { focus() }
    }

    private func toggle(_ panel: SidePanel, beside other: SidePanel, normally: () -> Void) {
        panel.madeWay = false
        if panel.isShown {
            normally()
        } else {
            preferredPanel = panel
            let needed = Self.paneMinimum + panel.usualWidth + (other.isShown ? other.width : 0)
            if let window = view.window, window.frame.width < needed {
                widenWindow(to: needed)
                panel.pendingWidth = panel.usualWidth
                bringBack(panel)
                makeRoom()
            } else {
                normally()
            }
        }
        applyPendingWidths()
        view.window?.invalidateRestorableState()
    }

    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        updateHint()
        view.window?.invalidateRestorableState()
    }

    /// A narrow window keeps the widths for when it has room for them.
    func applyPendingWidths() {
        guard hasAppeared, !isBringingBack, let window = view.window else { return }
        let panels = [sidebarPanel, assistantPanel].filter(\.isShown)
        let hasRoom = window.frame.width >= Self.paneMinimum + panels.reduce(0) { $0 + $1.width }
        view.layoutSubtreeIfNeeded()
        if sidebarPanel.isShown {
            if hasRoom, let width = sidebarPanel.pendingWidth {
                splitView.setPosition(width, ofDividerAt: 0)
                sidebarPanel.pendingWidth = nil
            }
            if let pendingPlace { navigator.place = pendingPlace }
            pendingPlace = nil
        }
        if assistantPanel.isShown {
            if hasRoom, let width = assistantPanel.pendingWidth {
                splitView.setPosition(splitView.bounds.width - width, ofDividerAt: 1)
                assistantPanel.pendingWidth = nil
            }
        }
    }

    // MARK: Narrow windows

    /// Hides the panels one by one as the window narrows, and brings them back as it widens, once it is that wide.
    func makeRoom(for width: CGFloat, isWide: Bool = true) {
        let second = preferredPanel === sidebarPanel ? assistantPanel : sidebarPanel
        let needed = Self.paneMinimum + preferredPanel.minimum
        let neededForBoth = Self.paneMinimum + second.minimum + (preferredPanel.isWanted ? preferredPanel.minimum : 0)
        for (panel, fits) in [(second, width >= neededForBoth), (preferredPanel, width >= needed)] {
            if !fits, panel.isShown {
                panel.pendingWidth = panel.width
                panel.item.isCollapsed = true
                panel.madeWay = true
            } else if fits, isWide, panel.madeWay {
                panel.madeWay = false
                bringBack(panel)
            }
        }
    }

    /// A panel coming back takes its old width, even if that pushes the window wider, so the window is put back.
    private func bringBack(_ panel: SidePanel) {
        let frame = view.window?.frame
        isBringingBack = true
        panel.item.isCollapsed = false
        view.layoutSubtreeIfNeeded()
        if let frame, view.window?.frame != frame { view.window?.setFrame(frame, display: true) }
        isBringingBack = false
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
        let layout = panelLayout
        state.encode(Double(layout.sidebarWidth), forKey: StateKey.sidebarWidth)
        state.encode(layout.isSidebarHidden, forKey: StateKey.sidebarIsHidden)
        state.encode(Double(layout.assistantWidth), forKey: StateKey.assistantWidth)
        state.encode(layout.isAssistantHidden, forKey: StateKey.assistantIsHidden)
        if let mode = layout.mode { state.encode(mode.rawValue, forKey: StateKey.navigatorMode) }
        page?.encodeRestorableState(with: state)
        editor?.encodeRestorableState(with: state)
    }

    func restoreLayout(from state: NSCoder) {
        if state.containsValue(forKey: StateKey.assistantWidth) {
            let hasMode = state.containsValue(forKey: StateKey.navigatorMode)
            panelLayout = PanelLayout(
                sidebarWidth: state.decodeDouble(forKey: StateKey.sidebarWidth),
                isSidebarHidden: state.decodeBool(forKey: StateKey.sidebarIsHidden),
                assistantWidth: state.decodeDouble(forKey: StateKey.assistantWidth),
                isAssistantHidden: state.decodeBool(forKey: StateKey.assistantIsHidden),
                mode: hasMode ? NavigatorModel.Mode(rawValue: state.decodeInteger(forKey: StateKey.navigatorMode)) : nil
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
            menuItem?.title = sidebarPanel.isShown ? "Hide Sidebar" : "Show Sidebar"
            return true
        case #selector(showOrHideAssistant(_:)):
            menuItem?.title = assistantPanel.isShown ? "Hide Assistant" : "Show Assistant"
            return true
        case #selector(togglePageEditing(_:)):
            menuItem?.title = isEditingPage == true ? "Stop Editing Page" : "Edit Page"
            return isEditingPage != nil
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
        navigator.showOutline(of: document)
        if document?.hasUnsavedText == true { (view.window?.windowController as? EditorWindowController)?.isPreview = false }
    }

    func editor(_ editor: EditorViewController, didMoveTo position: CursorPosition) {
        status.position = position
        let selected = editor.textView.selectedRange()
        // The cursor is at the end of the selection, but the part the user is in is where it starts.
        let index = editor.textView.lineIndex
        let first = index.line(at: selected.location)
        if navigator.model.cursorLine != first { navigator.model.cursorLine = first }
        // A selection of whole lines ends at the start of the next one, which is not part of it.
        let lines = selected.length > 0 ? first...max(first, index.line(at: selected.upperBound - 1)) : nil
        if let conversation = assistant.conversation, conversation.selection != lines { conversation.selection = lines }
    }
}

extension MainSplitViewController: FolderModelObserver {
    func folder(_ node: FolderNode, didRemove removed: IndexSet, insert inserted: IndexSet) { updateHint() }

    func folderDidChangeContents(_ node: FolderNode) { updateHint() }
}
