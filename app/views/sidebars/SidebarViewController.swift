import AppKit

final class SidebarViewController: NSViewController {
    private static let width: CGFloat = 240

    private let model: FolderModel
    private weak var opener: (any FileOpening)?
    private let outline = FileOutlineView()
    private let message = NSTextField(wrappingLabelWithString: "")
    private var openFile: URL?
    private weak var openNode: FolderNode?
    private var revealing: Task<Void, Never>?
    /// False once the open file's row was hidden or left before the file went missing.
    private var isRevealWanted = false

    init(model: FolderModel, opener: any FileOpening) {
        self.model = model
        self.opener = opener
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        let column = NSTableColumn(identifier: .init("name"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.headerView = nil
        outline.style = .sourceList
        outline.rowSizeStyle = .custom
        outline.rowHeight = 26
        outline.indentationPerLevel = 20
        outline.floatsGroupRows = false
        outline.allowsEmptySelection = true
        outline.allowsMultipleSelection = false
        outline.allowsTypeSelect = true
        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.action = #selector(clickRow)
        outline.doubleAction = #selector(doubleClickRow)
        outline.onReturn = { [weak self] in self?.openSelection() }
        outline.setAccessibilityLabel("Files in \(model.root.name)")
        let menu = NSMenu()
        menu.delegate = self
        outline.menu = menu

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        message.alignment = .center
        message.textColor = .secondaryLabelColor
        message.isHidden = true
        message.translatesAutoresizingMaskIntoConstraints = false

        view = NSView(frame: NSRect(x: 0, y: 0, width: Self.width, height: 400))
        view.addSubview(scroll)
        view.addSubview(message)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            message.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            message.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            message.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = NSSize(width: Self.width, height: 0)
        model.addObserver(self)
        outline.reloadData()
        outline.expandItem(model.root)
        showMessage()
        Task { await model.open(model.root) }
    }

    /// The open folders, and how far the list is scrolled.
    struct Place {
        fileprivate var openFolders: [FolderNode]
        /// Counted from the first row, because the space above it is not the same in every outline.
        fileprivate var scrollOffset: CGFloat
    }

    var place: Place {
        get {
            let rows = (0..<outline.numberOfRows).compactMap(node(atRow:))
            return Place(
                openFolders: rows.filter { outline.isItemExpanded($0) },
                scrollOffset: (outline.enclosingScrollView?.contentView.bounds.minY ?? 0) - outline.rect(ofRow: 0).minY
            )
        }
        set {
            let wanted = Set(newValue.openFolders.map(ObjectIdentifier.init))
            for folder in place.openFolders.reversed() where !wanted.contains(ObjectIdentifier(folder)) { outline.collapseItem(folder) }
            for folder in newValue.openFolders where !outline.isItemExpanded(folder) { outline.expandItem(folder) }
            guard let scroll = outline.enclosingScrollView else { return }
            view.layoutSubtreeIfNeeded()
            let offset = newValue.scrollOffset + outline.rect(ofRow: 0).minY
            scroll.contentView.scroll(to: NSPoint(x: scroll.contentView.bounds.minX, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    /// Selects and reveals the open file; nil clears the selection.
    func selectFile(at url: URL?) {
        openFile = url
        openNode = nil
        isRevealWanted = true
        revealing?.cancel()
        revealing = nil
        guard let url else {
            outline.deselectAll(nil)
            return
        }
        findOpenFile(at: url) { [weak self] node in
            if let node { self?.reveal(node) } else { self?.outline.deselectAll(nil) }
        }
    }

    /// Looks again for an open file that was not in the folder. A row chosen meanwhile stays selected.
    private func findMissingFile() {
        guard let openFile, revealing == nil, openNode?.isInside(model.root) != true else { return }
        findOpenFile(at: openFile) { [weak self] node in
            guard let self, let node else { return }
            openNode = node
            if isRevealWanted, outline.selectedRow < 0 { reveal(node) }
        }
    }

    private func findOpenFile(at url: URL, then use: @escaping (FolderNode?) -> Void) {
        revealing = Task {
            let node = await model.node(for: url)
            guard !Task.isCancelled else { return }
            revealing = nil
            use(node?.isFolder == false ? node : nil)
        }
    }

    private func reveal(_ node: FolderNode) {
        openNode = node
        var folders: [FolderNode] = []
        var folder = node.parent
        while let current = folder {
            folders.append(current)
            folder = current.parent
        }
        for folder in folders.reversed() where !outline.isItemExpanded(folder) {
            outline.expandItem(folder)
        }
        let row = outline.row(forItem: node)
        guard row >= 0, row != outline.selectedRow else { return }
        outline.selectRowIndexes([row], byExtendingSelection: false)
        outline.scrollRowToVisible(row)
    }

    private func showMessage() {
        let text: String? = switch model.root.contents {
        case .unread: nil
        case .read: model.root.children.isEmpty ? "This folder is empty." : nil
        case .unreadable: "You don’t have permission to open this folder."
        case .missing: "This folder was moved or deleted."
        }
        message.stringValue = text ?? ""
        message.isHidden = text == nil
    }

    private func node(atRow row: Int) -> FolderNode? {
        row >= 0 ? outline.item(atRow: row) as? FolderNode : nil
    }

    @objc private func clickRow() {
        guard let node = node(atRow: outline.clickedRow), !node.isFolder else { return }
        opener?.openFile(at: node.url, asPreview: true)
    }

    @objc private func doubleClickRow() {
        node(atRow: outline.clickedRow).map(open)
    }

    private func openSelection() {
        node(atRow: outline.selectedRow).map(open)
    }

    /// Opens a file to keep, or shows and hides what is in a folder.
    private func open(_ node: FolderNode) {
        if !node.isFolder {
            opener?.openFile(at: node.url, asPreview: false)
        } else if outline.isItemExpanded(node) {
            outline.animator().collapseItem(node)
        } else {
            outline.animator().expandItem(node)
        }
    }

    @objc private func openFromMenu(_ item: NSMenuItem) {
        guard let node = item.representedObject as? FolderNode else { return }
        opener?.openFile(at: node.url, asPreview: false)
    }

    @objc private func openInNewWindow(_ item: NSMenuItem) {
        guard let node = item.representedObject as? FolderNode else { return }
        if node.isFolder {
            opener?.openFolder(at: node.url)
        } else {
            opener?.openFileInNewWindow(at: node.url)
        }
    }

    @objc private func revealInFinder(_ item: NSMenuItem) {
        guard let node = item.representedObject as? FolderNode else { return }
        NSWorkspace.shared.activateFileViewerSelecting([node.url])
    }

    @objc private func copyPath(_ item: NSMenuItem) {
        guard let node = item.representedObject as? FolderNode else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(node.url.path, forType: .string)
    }
}

extension SidebarViewController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // Opened by VoiceOver, the menu has no clicked row and is about the selected one.
        guard let node = node(atRow: outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRow) else { return }
        if !node.isFolder {
            add("Open", #selector(openFromMenu), for: node, to: menu)
        }
        if node !== model.root {
            add("Open in New Window", #selector(openInNewWindow), for: node, to: menu)
            menu.addItem(.separator())
        }
        add("Reveal in Finder", #selector(revealInFinder), for: node, to: menu)
        add("Copy Path", #selector(copyPath), for: node, to: menu)
    }

    private func add(_ title: String, _ action: Selector, for node: FolderNode, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = node
    }
}

extension SidebarViewController: FolderModelObserver {
    func folder(_ node: FolderNode, didRemove removed: IndexSet, insert inserted: IndexSet) {
        if let openNode, !openNode.isInside(model.root) {
            isRevealWanted = self.node(atRow: outline.selectedRow) === openNode
            self.openNode = nil
        }
        outline.beginUpdates()
        outline.removeItems(at: removed, inParent: node)
        outline.insertItems(at: inserted, inParent: node)
        outline.endUpdates()
        // The outline can still be waiting for its first layout when the root is read.
        if node === model.root, !outline.isItemExpanded(node) { outline.expandItem(node) }
        showMessage()
        findMissingFile()
    }

    func folderDidChangeContents(_ node: FolderNode) {
        if node === model.root {
            showMessage()
        } else {
            outline.reloadItem(node)
        }
    }
}

extension SidebarViewController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? FolderNode else { return 1 }
        return node.children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? FolderNode else { return model.root }
        return node.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        item as? FolderNode === model.root || (item as? FolderNode)?.isExpandable == true
    }

    func outlineViewItemWillExpand(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? FolderNode else { return }
        Task { await model.open(node) }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard outline.selectedRow < 0, let openNode else { return }
        let row = outline.row(forItem: openNode)
        if row >= 0 { outline.selectRowIndexes([row], byExtendingSelection: false) }
    }

    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        item as? FolderNode === model.root
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        item as? FolderNode !== model.root
    }

    func outlineView(_ outlineView: NSOutlineView, shouldCollapseItem item: Any) -> Bool {
        item as? FolderNode !== model.root
    }

    func outlineView(_ outlineView: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool {
        item as? FolderNode !== model.root
    }

    func outlineView(_ outlineView: NSOutlineView, typeSelectStringFor tableColumn: NSTableColumn?, item: Any) -> String? {
        item as? FolderNode === model.root ? nil : (item as? FolderNode)?.name
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FolderNode else { return nil }
        let isHeading = node === model.root
        let identifier = NSUserInterfaceItemIdentifier(isHeading ? "heading" : "file")
        let cell = outlineView.makeView(withIdentifier: identifier, owner: nil) as? SidebarCellView
            ?? SidebarCellView(identifier: identifier, isHeading: isHeading)
        if isHeading {
            cell.textField?.stringValue = node.name
            cell.toolTip = node.url.path
        } else {
            cell.show(node)
        }
        return cell
    }
}
