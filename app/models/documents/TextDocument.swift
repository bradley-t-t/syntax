import AppKit
import Synchronization

final class TextDocument: ConcurrentDocument {
    /// Contents read off the main thread, waiting to be shown.
    private nonisolated let unshownContents = Mutex<FileContents?>(nil)
    // Written on the main thread only. Read off it only by `data(ofType:)`, while AppKit holds the main thread still.
    private nonisolated(unsafe) let storage = NSTextStorage()
    private nonisolated(unsafe) var writtenBOM = false

    private static let languageKey = "language"
    private static let chatKey = "chat"

    nonisolated let writer = DocumentWriteService()
    let disk = DocumentDiskService()
    let conflicts = DocumentConflictService()
    private let replacedFile = ReplacedFileService()
    private let autosaving = DocumentAutosaveService()
    let sheets = DocumentSheetService()

    /// Nil until the assistant has shown this document.
    private(set) var openChats: FileChats?

    var chats: FileChats {
        if let openChats { return openChats }
        let chats = FileChats(document: self)
        openChats = chats
        return chats
    }

    /// The file its chats are kept under. An old version of a file has none.
    var chatFile: URL? { isInViewingMode ? nil : fileURL ?? disk.deletedFile?.url }

    private var isRestoringWindow = false
    /// Colors for printing, with the text they were worked out for.
    private var printedColors: (text: String, spans: [TokenSpan])?
    private(set) var savesUnderWay = 0
    /// Text just taken from the file, until AppKit counts that as an edit.
    private var loadedText: String?
    /// Whether the user picked the language, so a new file name no longer changes it.
    private var languageIsChosen = false

    /// Whether the window shows the formatted page and no editor. Decided when the file is opened, so one first saved as
    /// Markdown stays in the editor until it is closed.
    private(set) var showsPage = false
    /// The file was renamed to a Markdown name, and its page waits until every edit is saved.
    private var awaitsPage = false

    private(set) var lineEnding: LineEnding = .lf
    private(set) var language: LanguageID = .plainText

    var hasBOM: Bool { writtenBOM }

    var textStorage: NSTextStorage {
        showReadContents()
        return storage
    }

    /// An untitled document nobody has typed in, which the next opened file may replace.
    var isUntouched: Bool {
        fileURL == nil && autosavedContentsFileURL == nil && !hasUnsavedText && textStorage.length == 0
    }

    override nonisolated class var autosavesInPlace: Bool { true }

    /// AppKit makes a document on the thread that reads its file.
    nonisolated override init() {
        super.init()
    }

    override nonisolated class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { true }

    // MARK: Windows

    var editorWindow: EditorWindowController? {
        windowControllers.lazy.compactMap { $0 as? EditorWindowController }.first
    }

    override func makeWindowControllers() {
        guard let controller = SyntaxDocumentController.current else { return }
        showsPage = fileURL != nil && isMarkdownFile && fitsPage
        // The version browser and window restoration place windows themselves.
        let placesItself = isInViewingMode || isRestoringWindow
        addWindowController(placesItself ? controller.addWindow(folder: nil, beside: nil) : controller.window(for: self))
    }

    override func restoreWindow(
        withIdentifier identifier: NSUserInterfaceItemIdentifier, state: NSCoder,
        completionHandler: @escaping @Sendable (NSWindow?, (any Error)?) -> Void
    ) {
        isRestoringWindow = true
        super.restoreWindow(withIdentifier: identifier, state: state, completionHandler: completionHandler)
        isRestoringWindow = false
    }

    /// AppKit calls this off the main thread when it reads a draft back after a relaunch.
    nonisolated override func updateChangeCount(_ change: NSDocument.ChangeType) {
        guard Thread.isMainThread else {
            Task { @MainActor in self.updateChangeCount(change) }
            return
        }
        MainActor.assumeIsolated {
            super.updateChangeCount(change)
            didCount(change)
        }
    }

    /// An edit makes a preview tab stay.
    private func didCount(_ change: NSDocument.ChangeType) {
        if change == .changeDone, let loadedText {
            self.loadedText = nil
            if storage.string == loadedText { updateChangeCount(.changeCleared) }
        }
        if isDocumentEdited { editorWindow?.isPreview = false }
        // After AppKit has finished counting.
        if awaitsPage { Task { showPageWhenSaved() } }
        if hasUnautosavedChanges { saveAfterPause() }
    }

    // MARK: Reading

    nonisolated override func read(from data: Data, ofType typeName: String) throws {
        let contents = try FileContents(data: data)
        unshownContents.withLock { $0 = contents }
        writer.knownDigest = ContentDigest(of: data)
        if Thread.isMainThread {
            MainActor.assumeIsolated { showReadContents() }
        }
    }

    override func revert(toContentsOf url: URL, ofType typeName: String) throws {
        try super.revert(toContentsOf: url, ofType: typeName)
        undoManager?.removeAllActions()
    }

    private func showReadContents() {
        let read = unshownContents.withLock { contents in
            defer { contents = nil }
            return contents
        }
        guard let read else { return }
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: read.text)
        writtenBOM = read.hasBOM
        lineEnding = read.lineEnding
        updateLanguage()
        editorWindow?.documentFormatDidChange()
    }

    // MARK: Writing

    /// Save As keeps the file's own extension, or none.
    nonisolated override func fileNameExtension(forType typeName: String, saveOperation: NSDocument.SaveOperationType) -> String? {
        guard let name = fileURL?.pathExtension else { return "txt" }
        return name.isEmpty ? nil : name
    }

    override var savePanelShowsFileFormatsControl: Bool { false }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        savePanel.allowedContentTypes = []
        savePanel.allowsOtherFileTypes = true
        savePanel.isExtensionHidden = false
        savePanel.canSelectHiddenExtension = false
        if let file = fileURL ?? disk.deletedFile?.url {
            savePanel.nameFieldStringValue = file.lastPathComponent
            savePanel.directoryURL = file.deletingLastPathComponent()
        } else {
            savePanel.nameFieldStringValue = displayName + ".txt"
        }
        return true
    }

    override func canAsynchronouslyWrite(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
    ) -> Bool { true }

    /// Off the main thread, AppKit keeps the main thread blocked until this returns, so the text cannot change under it.
    nonisolated override func data(ofType typeName: String) throws -> Data {
        if let data = writer.dataToWrite { return data }
        if let unshown = unshownContents.withLock({ $0 }) { return unshown.data() }
        return FileContents(text: storage.string, hasBOM: writtenBOM).data()
    }

    /// Typing after a save starts a new undo step. Joined to the step before the save, it would never mark the document edited.
    override func changeCountToken(for saveOperation: NSDocument.SaveOperationType) -> Any {
        textView?.breakUndoCoalescing()
        return super.changeCountToken(for: saveOperation)
    }

    override func save(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let replacesOwnFile = saveOperation == .saveOperation || saveOperation == .autosaveInPlaceOperation
        guard replacesOwnFile, url == fileURL, savesUnderWay == 0 else {
            write(to: url, ofType: typeName, for: saveOperation, completionHandler: completionHandler)
            return
        }
        switch DiskState(of: url, unlessModifiedAt: fileModificationDate, known: writer.knownDigest) {
        case .unchanged(let date):
            fileModificationDate = date
        case .contents(let contents, let digest, let date) where contents.data() == currentContents.data():
            writer.knownDigest = digest
            fileModificationDate = date
        case .contents, .unreadable:
            conflicts.askAboutDiskChange(of: self)
            completionHandler(CocoaError(.userCancelled))
            return
        case .missing:
            // Only the user's own Save puts a deleted file back.
            if saveOperation == .autosaveInPlaceOperation {
                disk.detachFromDeletedFile(self)
                completionHandler(CocoaError(.userCancelled))
                return
            }
        }
        write(to: url, ofType: typeName, for: saveOperation, completionHandler: completionHandler)
    }

    private func write(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
        completionHandler: @escaping (Error?) -> Void
    ) {
        savesUnderWay += 1
        autosaving.saveDidStart()
        super.save(to: url, ofType: typeName, for: saveOperation) { error in
            self.savesUnderWay -= 1
            if error == nil { self.sheets.saveDidWork() }
            if error == nil, saveOperation != .autosaveElsewhereOperation { self.disk.forgetDeletedFile() }
            if let replacement = self.writer.takeReplacement() {
                // Not the date the file has by now, which may be another app's.
                self.fileModificationDate = replacement.modified
                self.replacedFile.watchReplacedFile(of: replacement, for: self)
            }
            // AppKit's own sheet would hold this save open, and a second Save waits for it in a loop where no sheet can be answered.
            let isConflict = url == self.fileURL && (error as? CocoaError)?.code == Self.changedByAnotherApp
            let isAutosave = saveOperation == .autosaveInPlaceOperation || saveOperation == .autosaveElsewhereOperation
            completionHandler(isConflict || (error != nil && !isAutosave) ? CocoaError(.userCancelled) : error)
            if isConflict, !isAutosave {
                // Saves if only the date was new, and asks otherwise.
                DocumentSheetService.onceNothingWaits { self.save(nil) }
            } else if let error, !isAutosave {
                self.sheets.tell(error, in: self)
            }
            if error == nil { self.showPageWhenSaved() }
            // A failed save is tried again, as there may be room by then.
            if error != nil, self.hasUnautosavedChanges { self.autosaving.saveAfterPause(of: DocumentAutosaveService.longestTimeUnsaved, in: self) }
            self.disk.watchFile(of: self)
            self.checkForDiskChange(reading: true)
        }
    }

    /// What AppKit answers a save with when the file has another date than the document. Its headers do not name it.
    private static let changedByAnotherApp = CocoaError.Code(rawValue: 67000)

    nonisolated override func writeSafely(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType) throws {
        guard saveOperation != .saveToOperation, saveOperation != .autosaveElsewhereOperation else {
            return try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        }
        let data = try data(ofType: typeName)
        let isOwnFile = saveOperation != .saveAsOperation && url == fileURL
        try writer.write(data, to: url, replacingOwnFile: isOwnFile, of: self) {
            try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        }
    }

    nonisolated override func write(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType, originalContentsURL: URL?
    ) throws {
        try writer.writeForAppKit(to: url) {
            try super.write(to: url, ofType: typeName, for: saveOperation, originalContentsURL: originalContentsURL)
        }
    }

    // MARK: Autosaving

    func saveAfterPause() {
        autosaving.saveAfterPause(in: self)
    }

    var currentContents: FileContents {
        FileContents(text: textStorage.string, hasBOM: writtenBOM, lineEnding: lineEnding)
    }

    // MARK: Changes on disk

    nonisolated override var fileURL: URL? {
        didSet {
            if fileURL != oldValue { Task { @MainActor [weak self] in self?.fileDidMove(from: oldValue) } }
        }
    }

    private func fileDidMove(from oldURL: URL?) {
        openChats?.fileDidMove(from: oldURL)
        disk.watchFile(of: self)
        // The file may have changed between being read and being watched.
        checkForDiskChange(reading: true)
        guard let oldURL else { return }
        awaitsPage = isMarkdownFile && !showsPage && (awaitsPage || detectLanguage(of: oldURL.lastPathComponent) != .markdown)
        showPageWhenSaved()
    }

    override func close() {
        disk.stopWatching()
        replacedFile.stopWatching()
        autosaving.stop()
        openChats?.stop()
        super.close()
    }

    nonisolated override func presentedItemDidChange() {
        Task { @MainActor in self.checkForDiskChange() }
    }

    nonisolated override func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable (Error?) -> Void) {
        Task { @MainActor in
            self.disk.detachFromDeletedFile(self)
            completionHandler(nil)
        }
    }

    /// Loads a file another app changed, or asks when there are unsaved edits. A file with the date it should have is only
    /// read when asked to.
    func checkForDiskChange(reading: Bool = false) {
        disk.checkForDiskChange(of: self, reading: reading)
    }

    /// Typing is counted as an edit only when its undo step closes, so an open step counts here.
    var hasUnsavedText: Bool {
        isDocumentEdited || hasUnautosavedChanges || (undoManager?.groupingLevel ?? 0) > 0
    }

    func load(_ contents: FileContents, digest: ContentDigest, modifiedAt date: Date) {
        writer.didLoad(digest)
        // Without an editor nothing is undone, so no edit is counted.
        loadedText = textView == nil ? nil : contents.text
        DocumentTextService.replaceText(of: self, with: contents.text) { self.setFormat(contents.lineEnding, hasBOM: contents.hasBOM) }
        updateLanguage()
        fileModificationDate = date
        updateChangeCount(.changeCleared)
    }

    // MARK: Changing the text

    var textView: NSTextView? { storage.layoutManagers.first?.firstTextView }

    /// For a new document that starts with text.
    func fill(with text: String) {
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: text)
        updateChangeCount(.changeDone)
    }

    func convert(to newEnding: LineEnding) {
        DocumentTextService.convert(self, to: newEnding)
    }

    func setFormat(_ newEnding: LineEnding, hasBOM: Bool) {
        let oldEnding = lineEnding
        let hadBOM = writtenBOM
        undoManager?.registerUndo(withTarget: self) { $0.setFormat(oldEnding, hasBOM: hadBOM) }
        lineEnding = newEnding
        writtenBOM = hasBOM
        editorWindow?.documentFormatDidChange()
    }

    /// Saving a page nobody edited would only change the file's date, and a duplicate would open its source.
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if showsPage, item.action == #selector(duplicate(_:)) { return false }
        if showsPage, !hasUnsavedText, item.action == #selector(save(_:)) { return false }
        return super.validateUserInterfaceItem(item)
    }

    // MARK: Language

    private var isMarkdownFile: Bool { detectedLanguage == .markdown }

    var canEditPage: Bool { !isInViewingMode && textStorage.string.utf8.count <= PageEditorConstants.byteLimit }

    private var fitsPage: Bool { textStorage.string.utf8.count <= MarkdownPreviewViewController.byteLimit }

    private var detectedLanguage: LanguageID {
        detectLanguage(of: (fileURL ?? disk.deletedFile?.url)?.lastPathComponent ?? displayName)
    }

    private func detectLanguage(of fileName: String) -> LanguageID {
        let text = storage.string as NSString
        let firstLine = text.substring(with: text.lineRange(for: NSRange(location: 0, length: 0)))
        return LanguageID.detect(fileName: fileName, firstLine: firstLine)
    }

    /// Saves any edits first, then swaps the editor for the page.
    private func showPageWhenSaved() {
        guard awaitsPage, savesUnderWay == 0 else { return }
        guard !hasUnsavedText else {
            // An open typing step cannot be saved yet. Counting it comes back here, and so does a finished save.
            if isDocumentEdited || hasUnautosavedChanges { DocumentAutosaveService.autosaveNow(self) }
            return
        }
        awaitsPage = false
        guard isMarkdownFile, fitsPage else { return }
        // Undo would change text that is no longer on show.
        undoManager?.removeAllActions()
        showsPage = true
        editorWindow?.documentFormatDidChange()
        editorWindow?.focusContent()
    }

    func updateLanguage() {
        if showsPage, !isMarkdownFile {
            showsPage = false
            editorWindow?.documentFormatDidChange()
        }
        guard !languageIsChosen else { return }
        let detected = detectedLanguage
        guard detected != language else { return }
        language = detected
        editorWindow?.documentFormatDidChange()
    }

    func choose(language newLanguage: LanguageID) {
        languageIsChosen = true
        language = newLanguage
        editorWindow?.documentFormatDidChange()
        invalidateRestorableState()
    }

    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        if languageIsChosen { coder.encode(language.rawValue as NSString, forKey: Self.languageKey) }
        if let chat = openChats?.current, !chat.messages.isEmpty { coder.encode(chat.id.uuidString as NSString, forKey: Self.chatKey) }
    }

    override func restoreState(with coder: NSCoder) {
        super.restoreState(with: coder)
        let name = coder.decodeObject(of: NSString.self, forKey: Self.languageKey) as String?
        if let language = name.flatMap(LanguageID.init) { choose(language: language) }
        let chat = (coder.decodeObject(of: NSString.self, forKey: Self.chatKey) as String?).flatMap(UUID.init)
        if let chat, OpenChatService.document(holding: chat) == nil { Task { await chats.show(chat) } }
    }

    // MARK: Printing

    override func printDocument(_ sender: Any?) {
        guard !showsPage else { return super.printDocument(sender) }
        Task {
            let highlighter = TreeSitterHighlighterService()
            let text = textStorage.string
            await highlighter.reset(text: text, language: language, revision: 0)
            let whole = NSRange(location: 0, length: (text as NSString).length)
            printedColors = (text, (try? await highlighter.highlights(in: whole).spans) ?? [])
            super.printDocument(sender)
        }
    }

    override func printOperation(withSettings settings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = printInfo.copy() as? NSPrintInfo ?? NSPrintInfo()
        for (key, value) in settings { info.dictionary()[key] = value }
        if showsPage, let operation = editorWindow?.printOperation(fileName: displayName, printInfo: info) { return operation }
        let text = textStorage.string
        // The text may have changed since, and old colors would land on the wrong words.
        let spans = printedColors.flatMap { $0.text == text ? $0.spans : nil } ?? []
        return PrintService.operation(text: text, spans: spans, fileName: displayName, printInfo: info)
    }
}
