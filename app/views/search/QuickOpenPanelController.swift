import AppKit

@MainActor
final class QuickOpenPanelController: NSObject {
    private static let width: CGFloat = 560
    private static let fieldHeight: CGFloat = 52
    private static let rowHeight: CGFloat = 30
    private static let noteHeight: CGFloat = 32
    private static let visibleRows = 10
    private static let resultLimit = 100

    private let model: FolderModel
    private weak var opener: (any FileOpening)?

    private let field = NSTextField()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let separator = NSBox()
    private let note = NSTextField(labelWithString: "")
    private lazy var panel = makePanel()

    private var items: [QuickOpenItem] = []
    private var searching: Task<Void, Never>?
    private var isReading = false
    /// Return was pressed before the results for the typed text arrived.
    private var opensFirstResult = false
    /// The file reached with the arrows, kept selected when more results arrive.
    private var chosen: URL?
    /// The file open in the window behind, left out of the recent files.
    private var currentFile: URL?
    private var spoken = ""

    init(model: FolderModel, opener: any FileOpening) {
        self.model = model
        self.opener = opener
    }

    func show(relativeTo window: NSWindow) {
        field.stringValue = ""
        chosen = nil
        spoken = ""
        currentFile = (window.windowController?.document as? NSDocument)?.fileURL
        items = []
        table.reloadData()
        note.stringValue = ""
        let top = window.frame.maxY - max(80, window.frame.height * 0.18)
        layOut(top: top, centerX: window.frame.midX, screen: window.screen)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        search()
        isReading = true
        Task {
            await model.index.build()
            isReading = false
            if panel.isVisible { search() }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.fieldHeight),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        panel.title = "Open Quickly"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.animationBehavior = .utilityWindow
        panel.delegate = self

        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        panel.contentView = background

        let glass = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!)
        glass.symbolConfiguration = .init(pointSize: 17, weight: .regular)
        glass.contentTintColor = .secondaryLabelColor
        glass.cell?.setAccessibilityElement(false)

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 20)
        field.placeholderString = "Open a file by name"
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = self
        field.cell?.setAccessibilityLabel("File name")
        field.cell?.setAccessibilityHelp("Add a colon and a number to go to a line.")

        separator.boxType = .separator

        let column = NSTableColumn(identifier: .init("file"))
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .inset
        table.backgroundColor = .clear
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.allowsEmptySelection = true
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clickRow)
        table.setAccessibilityLabel("Files")
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        note.lineBreakMode = .byTruncatingTail

        for part in [glass, field, separator, scroll, note] {
            part.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(part)
        }
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18),
            glass.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: glass.trailingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18),
            field.centerYAnchor.constraint(equalTo: background.topAnchor, constant: Self.fieldHeight / 2),
            separator.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.fieldHeight),
            separator.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            note.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 20),
            note.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -20),
            note.centerYAnchor.constraint(equalTo: background.bottomAnchor, constant: -Self.noteHeight / 2),
        ])
        scrollBottom = scroll.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        scrollBottom?.priority = .defaultHigh
        scrollBottom?.isActive = true
        return panel
    }

    private var scrollBottom: NSLayoutConstraint?

    /// Sizes the panel to its rows with its top edge staying in place.
    private func layOut(top: CGFloat, centerX: CGFloat, screen: NSScreen?) {
        let rows = CGFloat(min(items.count, Self.visibleRows))
        // The inset table style keeps 10 points above its rows and 10 below the last one.
        let list = rows == 0 ? 0 : rows * Self.rowHeight + (items.count > Self.visibleRows ? 10 : 20)
        let foot = note.stringValue.isEmpty ? 0 : Self.noteHeight
        let height = Self.fieldHeight + list + foot
        var frame = NSRect(x: (centerX - Self.width / 2).rounded(), y: (top - height).rounded(), width: Self.width, height: height)
        if let visible = screen?.visibleFrame {
            frame.origin.x = min(max(frame.minX, visible.minX), max(visible.maxX - frame.width, visible.minX))
            frame.origin.y = max(frame.minY, visible.minY)
        }
        panel.setFrame(frame, display: true)
        separator.isHidden = list + foot == 0
        scroll.isHidden = rows == 0
        note.isHidden = foot == 0
        scrollBottom?.constant = -foot
    }

    private func search() {
        searching?.cancel()
        let query = FileQuery(field.stringValue)
        searching = Task {
            let found = query.pattern.isEmpty ? await recentItems(omitting: query.position == nil ? currentFile : nil) : await matchingItems(query.pattern)
            let isStopped = await model.index.isStopped
            guard !Task.isCancelled else { return }
            searching = nil
            show(found, isStopped: isStopped, isRecent: query.pattern.isEmpty)
            if opensFirstResult, !(items.isEmpty && isReading) {
                opensFirstResult = false
                openSelection()
            }
        }
    }

    private func matchingItems(_ pattern: String) async -> [QuickOpenItem] {
        await model.index.search(pattern, limit: Self.resultLimit).map { match in
            let file = match.file
            let text = file.text as NSString
            return QuickOpenItem(
                url: model.rootURL.appending(path: file.path, directoryHint: .notDirectory),
                name: text.substring(from: file.nameStart),
                folder: file.nameStart == 0 ? "" : text.substring(to: file.nameStart - 1),
                nameOffsets: match.offsets.filter { $0 >= file.nameStart }.map { $0 - file.nameStart },
                folderOffsets: match.offsets.filter { $0 < file.nameStart - 1 }
            )
        }
    }

    /// A line typed alone is most often for the current file, so then it is not left out.
    private func recentItems(omitting current: URL?) async -> [QuickOpenItem] {
        let urls = NSDocumentController.shared.recentDocumentURLs.filter { $0 != current }
        // Off the main thread: a recent file can be on a disk that is slow to answer.
        let files = await Task.detached {
            urls.filter { url in
                var isFolder: ObjCBool = false
                return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && !isFolder.boolValue
            }
        }.value
        return files.map { url in
            let folder = model.relativePath(of: url).map { ($0 as NSString).deletingLastPathComponent }
                ?? (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
            return QuickOpenItem(url: url, name: url.lastPathComponent, folder: folder)
        }
    }

    private func show(_ found: [QuickOpenItem], isStopped: Bool, isRecent: Bool) {
        items = found
        table.reloadData()
        if !items.isEmpty {
            let row = items.firstIndex { $0.url == chosen } ?? 0
            table.selectRowIndexes([row], byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
        let nothing: String? = if !items.isEmpty {
            nil
        } else if isRecent {
            "No recent files"
        } else {
            isReading ? "Reading the folder…" : "No matching files"
        }
        let limit = isStopped ? "This folder is large. Only \(FileIndex.limit.formatted()) of its files are searched." : nil
        note.stringValue = [nothing, limit].compactMap(\.self).joined(separator: ". ")
        // The same result can come twice, before and after the folder has been read.
        let news = nothing ?? items[table.selectedRow].label
        if news != spoken { speak(news, .medium) }
        layOut(top: panel.frame.maxY, centerX: panel.frame.midX, screen: panel.screen)
    }

    private func moveSelection(by rows: Int) {
        guard !items.isEmpty else { return }
        let row = min(max(table.selectedRow + rows, 0), items.count - 1)
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
        chosen = items[row].url
        speak(items[row].label, .high)
    }

    /// The keyboard stays in the field, so VoiceOver has to be told what the list shows.
    private func speak(_ text: String, _ priority: NSAccessibilityPriorityLevel) {
        spoken = text
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: priority.rawValue,
        ])
    }

    private func openSelection() {
        guard items.indices.contains(table.selectedRow) else { return }
        let url = items[table.selectedRow].url
        let position = FileQuery(field.stringValue).position
        close()
        if let position {
            opener?.openFile(at: url, movingTo: position)
        } else {
            opener?.openFile(at: url, asPreview: false)
        }
    }

    @objc private func clickRow() {
        if table.clickedRow >= 0 { openSelection() }
    }

    private func close() {
        searching?.cancel()
        searching = nil
        opensFirstResult = false
        panel.orderOut(nil)
    }
}

extension QuickOpenPanelController: NSTextFieldDelegate, NSWindowDelegate {
    func controlTextDidChange(_ notification: Notification) {
        opensFirstResult = false
        chosen = nil
        spoken = ""
        search()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp): moveSelection(by: -1)
        case #selector(NSResponder.moveDown): moveSelection(by: 1)
        case #selector(NSResponder.scrollPageUp), #selector(NSResponder.pageUp): moveSelection(by: -Self.visibleRows)
        case #selector(NSResponder.scrollPageDown), #selector(NSResponder.pageDown): moveSelection(by: Self.visibleRows)
        case #selector(NSResponder.insertNewline):
            if searching == nil, !(items.isEmpty && isReading) { openSelection() } else { opensFirstResult = true }
        case #selector(NSResponder.cancelOperation): close()
        default: return false
        }
        return true
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}

extension QuickOpenPanelController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        QuickOpenRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("file")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? QuickOpenCellView ?? QuickOpenCellView()
        cell.identifier = identifier
        cell.show(items[row])
        return cell
    }
}
