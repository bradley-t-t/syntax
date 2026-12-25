import AppKit
import UniformTypeIdentifiers

final class SyntaxDocumentController: NSDocumentController, FileOpening {
    private enum Placement {
        /// Beside files of the same folder, or beside other single files.
        case automatic
        case preview
        case tab(beside: EditorWindowController)
        case newWindow(folder: FolderModel?)
    }

    private(set) var editorWindows: [EditorWindowController] = []
    private var placement = Placement.automatic
    /// The last file asked for. A slower preview of an earlier one is dropped.
    private var latestRequest: URL?
    private var leftOpen: OpenWindows?
    private var noting: Task<Void, Never>?

    static var current: SyntaxDocumentController? { shared as? SyntaxDocumentController }

    override init() {
        super.init()
        // Documents time their own saves, because AppKit's do not wait for a pause in typing. Zero would mean every 15 seconds.
        autosavingDelay = 24 * 60 * 60
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Opening files

    func openFile(at url: URL, asPreview: Bool) {
        open(url, placement: asPreview ? .preview : .automatic)
    }

    func openFile(at url: URL, movingTo position: CursorPosition) {
        open(url, placement: .automatic) { $0.moveCursor(to: position) }
    }

    func openFile(at url: URL, showing chat: ChatSummary.ID) {
        open(url, placement: .automatic) { window in
            Task { await window.textDocument?.chats.show(chat) }
        }
    }

    func openFileInNewWindow(at url: URL) {
        open(url, placement: .newWindow(folder: frontWindow?.folder))
    }

    func openUntitled(containing text: String) {
        do {
            guard let document = try openUntitledDocumentAndDisplay(false) as? TextDocument else { return }
            document.fill(with: text)
            document.makeWindowControllers()
            document.showWindows()
        } catch {
            presentError(error)
        }
    }

    private func open(_ url: URL, placement: Placement, then finish: ((EditorWindowController) -> Void)? = nil) {
        let url = url.followingLink
        latestRequest = url
        openDocument(withContentsOf: url, display: false) { document, _, error in
            if let error { self.presentUnlessCancelled(error) }
            guard let document = document as? TextDocument else { return }
            if document.windowControllers.isEmpty {
                if case .preview = placement, self.latestRequest != url {
                    document.close()
                    return
                }
                self.place(placement) { document.makeWindowControllers() }
            }
            document.showWindows()
            guard let window = document.editorWindow else { return }
            if case .preview = placement {} else {
                window.isPreview = false
                window.focusContent()
            }
            finish?(window)
        }
    }

    private func presentUnlessCancelled(_ error: any Error) {
        if (error as? CocoaError)?.code != .userCancelled { presentError(error) }
    }

    override func openDocument(
        withContentsOf url: URL, display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void
    ) {
        let url = url.followingLink
        switch try? FileKindService.kind(of: url) {
        case .folder: openFolder(at: url)
        case .video: playVideo(at: url)
        case .text, .binary, nil:
            super.openDocument(withContentsOf: url, display: displayDocument, completionHandler: completionHandler)
            return
        }
        completionHandler(nil, false, CocoaError(.userCancelled))
    }

    private func playVideo(at url: URL) {
        guard let player = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.QuickTimePlayerX") else { return }
        NSWorkspace.shared.open([url], withApplicationAt: player, configuration: NSWorkspace.OpenConfiguration())
    }

    /// AppKit also calls this while it reads a file off the main thread.
    nonisolated override func typeForContents(of url: URL) throws -> String {
        guard try FileKindService.kind(of: url) == .text else {
            throw DocumentError.notText(fileName: url.lastPathComponent)
        }
        let type = try url.resourceValues(forKeys: [.typeIdentifierKey]).typeIdentifier
        return type.flatMap { Self.declaredTypes.contains($0) ? $0 : nil } ?? UTType.data.identifier
    }

    private nonisolated static let declaredTypes: Set<String> = {
        let declarations = Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]] ?? []
        return Set(declarations.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] })
    }()

    override var defaultType: String? { UTType.plainText.identifier }

    /// Every file can be picked, whatever its type: the contents decide.
    override func beginOpenPanel(
        _ openPanel: NSOpenPanel, forTypes inTypes: [String]?, completionHandler: @escaping (Int) -> Void
    ) {
        openPanel.canChooseDirectories = true
        super.beginOpenPanel(openPanel, forTypes: nil, completionHandler: completionHandler)
    }

    // MARK: Folders

    func openFolder(at url: URL) {
        let folder = folderModel(for: url)
        noteNewRecentDocumentURL(url)
        if let open = windowsFrontFirst.first(where: { $0.folder === folder }) {
            open.showWindow(nil)
        } else if let front = frontWindow, front.folder == nil, front.isEmpty, front.tabs.count == 1 {
            removeDocument(from: front)
            front.folder = folder
        } else {
            addWindow(folder: folder, beside: nil).showWindow(nil)
        }
    }

    @objc func openFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Open"
        panel.begin { response in
            if response == .OK, let url = panel.url { self.openFolder(at: url) }
        }
    }

    /// The same model for every window showing a folder, so their sidebars match and the folder is watched once.
    func folderModel(for url: URL) -> FolderModel {
        let root = url.standardizedFileURL
        return editorWindows.lazy.compactMap(\.folder).first { $0.rootURL.standardizedFileURL.path == root.path }
            ?? FolderModel(rootURL: root)
    }

    // MARK: Windows

    /// Also sent by the + button of the tab bar.
    @objc func newWindowForTab(_ sender: Any?) {
        guard let front = frontWindow else { return newDocument(sender) }
        place(.tab(beside: front)) { newDocument(sender) }
    }

    /// The window for a document about to be shown: a new one, or one with nothing to lose.
    func window(for document: TextDocument) -> EditorWindowController {
        switch placement {
        case .newWindow(let folder):
            return addWindow(folder: folder, beside: nil)
        case .tab(let host):
            return addWindow(folder: host.folder, beside: host)
        case .preview:
            guard let front = frontWindow else { return addWindow(folder: nil, beside: nil) }
            let window = front.tabs.first { $0.isEmpty || $0.isReplaceablePreview } ?? addWindow(folder: front.folder, beside: front)
            removeDocument(from: window)
            window.isPreview = true
            return window
        case .automatic:
            guard let url = document.fileURL, let host = host(for: url) else { return addWindow(folder: nil, beside: nil) }
            guard let empty = host.tabs.first(where: \.isEmpty) else { return addWindow(folder: host.folder, beside: host) }
            removeDocument(from: empty)
            return empty
        }
    }

    func addWindow(folder: FolderModel?, beside host: EditorWindowController?) -> EditorWindowController {
        let window = EditorWindowController(folder: folder, opener: self, beside: host)
        editorWindows.append(window)
        return window
    }

    func windowWillClose(_ window: EditorWindowController) {
        editorWindows.removeAll { $0 === window }
        windowsDidChange()
    }

    // MARK: Windows after a crash

    var hasWindowsToReopen: Bool { leftOpen != nil }

    /// Notes what is open, once the change under way is complete.
    func windowsDidChange() {
        for window in editorWindows { window.updateOpenFiles(among: editorWindows) }
        guard leftOpen == nil else { return }
        noting?.cancel()
        noting = Task {
            guard !Task.isCancelled else { return }
            OpenWindows(groups: windowGroups).save()
        }
    }

    private var windowGroups: [OpenWindows.Group] {
        var seen: Set<ObjectIdentifier> = []
        return editorWindows.compactMap { window in
            guard !seen.contains(ObjectIdentifier(window)) else { return nil }
            let tabs = window.window?.tabGroup?.windows.compactMap { $0.windowController as? EditorWindowController } ?? [window]
            seen.formUnion(tabs.map(ObjectIdentifier.init))
            let files = tabs.compactMap { $0.textDocument?.fileURL?.path }
            guard !files.isEmpty || window.folder != nil else { return nil }
            let selected = window.window?.tabGroup?.selectedWindow?.windowController as? EditorWindowController ?? window
            return OpenWindows.Group(
                folder: window.folder?.rootURL.path, files: files,
                selectedFile: selected.textDocument?.fileURL?.path,
                // Tabs behind it keep the size they had when they were last in front.
                frame: NSStringFromRect(selected.window?.frame ?? .zero)
            )
        }
    }

    func prepareToReopenWindows() {
        leftOpen = OpenWindows.afterCrash()
    }

    /// Opens what was open before a crash and macOS did not bring back, or a new document when nothing came back.
    func reopenWindows() {
        Task {
            if let groups = leftOpen?.groups {
                for group in groups { await reopen(group) }
                leftOpen = nil
                OpenWindows.didReopen()
                windowsDidChange()
            }
            // AppKit opens none when it had windows to restore, even if every file is gone.
            if editorWindows.isEmpty { newDocument(nil) }
        }
    }

    private func reopen(_ group: OpenWindows.Group) async {
        let folder = group.folder.map { URL(filePath: $0, directoryHint: .isDirectory) }
            .flatMap { (try? FileKindService.kind(of: $0)) == .folder ? folderModel(for: $0) : nil }
        var host = group.files.lazy.compactMap { self.openWindow(of: $0) }.first
        let wasOpen = host != nil
        for file in group.files where openWindow(of: file) == nil && FileManager.default.fileExists(atPath: file) {
            let placement = host.map { Placement.tab(beside: $0) } ?? .newWindow(folder: folder)
            // AppKit may answer with neither a document nor an error, which its async form does not allow for.
            let document = await withCheckedContinuation { opened in
                openDocument(withContentsOf: URL(filePath: file), display: false) { document, _, _ in
                    opened.resume(returning: document as? TextDocument)
                }
            }
            guard let document, document.windowControllers.isEmpty else { continue }
            place(placement) { document.makeWindowControllers() }
            if host == nil { document.editorWindow?.window?.setFrame(NSRectFromString(group.frame), display: false) }
            document.showWindows()
            host = document.editorWindow
        }
        if host == nil, let folder, !editorWindows.contains(where: { $0.folder === folder }) {
            let window = addWindow(folder: folder, beside: nil)
            window.window?.setFrame(NSRectFromString(group.frame), display: false)
            window.showWindow(nil)
        }
        if !wasOpen, let selected = group.selectedFile.flatMap({ openWindow(of: $0) }) { selected.showWindow(nil) }
    }

    private func openWindow(of path: String) -> EditorWindowController? {
        editorWindows.first { $0.textDocument?.fileURL?.path == path }
    }

    private func place(_ placement: Placement, _ show: () -> Void) {
        self.placement = placement
        show()
        self.placement = .automatic
    }

    private func host(for url: URL) -> EditorWindowController? {
        let windows = windowsFrontFirst
        return windows.first { $0.folder?.contains(url) == true } ?? windows.first { $0.folder == nil }
    }

    private func removeDocument(from window: EditorWindowController) {
        guard let document = window.textDocument else { return }
        document.removeWindowController(window)
        document.close()
    }

    private var frontWindow: EditorWindowController? { windowsFrontFirst.first }

    private var windowsFrontFirst: [EditorWindowController] {
        let main = [NSApp.mainWindow].compactMap { $0 }
        let ordered = (main + NSApp.orderedWindows).compactMap { $0.windowController as? EditorWindowController }
        return ordered + editorWindows.filter { window in !ordered.contains { $0 === window } }
    }
}

private extension FolderModel {
    func contains(_ url: URL) -> Bool {
        let root = rootURL.resolvingSymlinksInPath().path
        return url.resolvingSymlinksInPath().path.hasPrefix(root == "/" ? root : root + "/")
    }
}

private extension URL {
    /// The file a symbolic link leads to, so saving writes that file and leaves the link in place.
    var followingLink: URL {
        guard (try? resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true,
              let path = realpath(path, nil) else { return self }
        defer { free(path) }
        return URL(filePath: String(cString: path))
    }
}
