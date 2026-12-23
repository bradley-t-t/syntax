import AppKit
import Synchronization

final class TextDocument: ConcurrentDocument {
    /// Contents read off the main thread, waiting to be shown.
    private nonisolated let unshownContents = Mutex<FileContents?>(nil)
    // Written on the main thread only. Read off it only by `data(ofType:)`, while AppKit holds the main thread still.
    private nonisolated(unsafe) let storage = NSTextStorage()
    private nonisolated(unsafe) var writtenBOM = false
    private nonisolated let fileState = Mutex(FileState())

    private static let languageKey = "language"

    private struct FileState {
        /// What the file held when it was last read or written here.
        var known: ContentDigest?
        /// When a version was last made of what the file held. Nil when that is not in Versions yet.
        var versionDate: Date?
        /// The bytes to save, while AppKit writes them itself.
        var dataToWrite: Data?
        var replacement: FileReplacementService.Replacement?

        var needsVersion: Bool { versionDate.map { $0.timeIntervalSinceNow < -3600 } ?? true }
    }

    private struct DeletedFile {
        let url: URL
        /// Nil when there were unsaved edits as the file went.
        let savedText: String?
    }

    private var isRestoringWindow = false
    private var isAskingAboutDiskChange = false
    private var printedSpans: [TokenSpan] = []
    private var savesUnderWay = 0
    private var diskCheckIsDue = false
    private var deletedFile: DeletedFile?
    private var fileWatcher: DocumentFileWatcher?
    /// Watches the file that the last save replaced, for an app that had it open and writes to it late.
    private var replacedFileWatcher: DocumentFileWatcher?
    private var pendingSave: Task<Void, Never>?
    /// When the first edit was made that no save has started for.
    private var firstUnsavedEdit: ContinuousClock.Instant?
    /// Text just taken from the file, until AppKit counts that as an edit.
    private var loadedText: String?
    /// Why saves have failed since the last one that worked, so each reason is told once.
    private var toldFailures: Set<String> = []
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
        fileState.withLock { $0.known = ContentDigest(of: data) }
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
        if let file = fileURL ?? deletedFile?.url {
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
        if let data = fileState.withLock({ $0.dataToWrite }) { return data }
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
        switch DiskState(of: url, unlessModifiedAt: fileModificationDate, known: knownDigest) {
        case .unchanged(let date):
            fileModificationDate = date
        case .contents(let contents, let digest, let date) where contents.data() == currentContents.data():
            knownDigest = digest
            fileModificationDate = date
        case .contents, .unreadable:
            askAboutDiskChange()
            completionHandler(CocoaError(.userCancelled))
            return
        case .missing:
            // Only the user's own Save puts a deleted file back.
            if saveOperation == .autosaveInPlaceOperation {
                detachFromDeletedFile()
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
        firstUnsavedEdit = nil
        super.save(to: url, ofType: typeName, for: saveOperation) { error in
            self.savesUnderWay -= 1
            if error == nil { self.toldFailures = [] }
            if error == nil, saveOperation != .autosaveElsewhereOperation { self.deletedFile = nil }
            if let replacement = self.fileState.withLock({ state in
                defer { state.replacement = nil }
                return state.replacement
            }) {
                // Not the date the file has by now, which may be another app's.
                self.fileModificationDate = replacement.modified
                self.watchReplacedFile(of: replacement)
            }
            // AppKit's own sheet would hold this save open, and a second Save waits for it in a loop where no sheet can be answered.
            let isConflict = url == self.fileURL && (error as? CocoaError)?.code == Self.changedByAnotherApp
            let isAutosave = saveOperation == .autosaveInPlaceOperation || saveOperation == .autosaveElsewhereOperation
            completionHandler(isConflict || (error != nil && !isAutosave) ? CocoaError(.userCancelled) : error)
            if isConflict, !isAutosave {
                // Saves if only the date was new, and asks otherwise.
                self.onceNothingWaits { self.save(nil) }
            } else if let error, !isAutosave {
                self.tell(error)
            }
            if error == nil { self.showPageWhenSaved() }
            // A failed save is tried again, as there may be room by then.
            if error != nil, self.hasUnautosavedChanges { self.saveAfterPause(of: Self.longestTimeUnsaved) }
            self.watchFile()
            self.checkForDiskChange(reading: true)
        }
    }

    /// What AppKit answers a save with when the file has another date than the document. Its headers do not name it.
    private static let changedByAnotherApp = CocoaError.Code(rawValue: 67000)

    /// The document's own file is swapped for the new one, so whatever another app wrote there meanwhile is never lost.
    nonisolated override func writeSafely(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType) throws {
        guard saveOperation != .saveToOperation, saveOperation != .autosaveElsewhereOperation else {
            return try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        }
        let data = try data(ofType: typeName)
        fileState.withLock { $0.dataToWrite = data }
        defer { fileState.withLock { $0.dataToWrite = nil } }
        let state = fileState.withLock { $0 }
        let known = saveOperation != .saveAsOperation && url == fileURL ? state.known : nil
        if let known {
            unblockUserInteraction()
            do {
                if let replacement = try FileReplacementService.replace(url, with: data, expecting: known, keepingVersion: state.needsVersion) {
                    fileState.withLock { state in
                        state.known = ContentDigest(of: data)
                        state.replacement = replacement
                        if state.needsVersion { state.versionDate = .now }
                    }
                    return
                }
            } catch {
                // The check after every save finds the other text and asks.
                throw CocoaError(.userCancelled)
            }
        }
        do {
            try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        } catch let error as CocoaError where error.code == .fileWriteInvalidFileName {
            // AppKit writes to a longer name first, and the volume may take none.
            do {
                guard try FileReplacementService.move(data, to: url, expecting: known) else { throw error }
            } catch is FileReplacementService.ChangedMeanwhile {
                throw CocoaError(.userCancelled)
            }
        }
        fileState.withLock { $0.known = ContentDigest(of: data) }
    }

    private var knownDigest: ContentDigest? {
        get { fileState.withLock { $0.known } }
        set { fileState.withLock { $0.known = newValue } }
    }

    // MARK: Autosaving

    private static let pauseBeforeSaving = Duration.seconds(2)
    private static let longestTimeUnsaved = Duration.seconds(30)

    /// Saves once typing has paused, or has gone on for too long.
    func saveAfterPause(of pause: Duration = pauseBeforeSaving) {
        let now = ContinuousClock.now
        let first = firstUnsavedEdit ?? now
        firstUnsavedEdit = first
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(until: min(now + pause, first + Self.longestTimeUnsaved))
            guard !Task.isCancelled, let self else { return }
            // An open typing step is not counted as an edit yet.
            textView?.breakUndoCoalescing()
            if hasUnautosavedChanges { autosaveNow() }
        }
    }

    private func autosaveNow() {
        autosave(withImplicitCancellability: false) { [weak self] error in
            if let error { self?.tellOnce(error) }
        }
    }

    /// Says why something the user asked for failed, unless a sheet is still saying so.
    private func tell(_ error: any Error) {
        if windowForSheet?.attachedSheet == nil { toldFailures = [] }
        tellOnce(error)
    }

    private func tellOnce(_ error: any Error) {
        let error = error as NSError
        guard error.domain != NSCocoaErrorDomain || error.code != NSUserCancelledError, let window = windowForSheet,
              toldFailures.insert("\(error.domain) \(error.code)").inserted else { return }
        onceNothingWaits { self.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil) }
    }

    /// AppKit waits for an earlier save in a modal loop, which never ends if a sheet begins or ends in it. The default mode comes after it.
    private func onceNothingWaits(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.default]) { MainActor.assumeIsolated { action() } }
    }

    private var currentContents: FileContents {
        FileContents(text: textStorage.string, hasBOM: writtenBOM, lineEnding: lineEnding)
    }

    // MARK: Changes on disk

    nonisolated override var fileURL: URL? {
        didSet {
            if fileURL != oldValue { Task { @MainActor [weak self] in self?.fileDidMove(from: oldValue) } }
        }
    }

    private func fileDidMove(from oldURL: URL?) {
        watchFile()
        // The file may have changed between being read and being watched.
        checkForDiskChange(reading: true)
        guard let oldURL else { return }
        awaitsPage = isMarkdownFile && !showsPage && (awaitsPage || detectLanguage(of: oldURL.lastPathComponent) != .markdown)
        showPageWhenSaved()
    }

    /// Watches the file, or the nearest folder that a deleted file may come back through.
    private func watchFile() {
        fileWatcher = nil
        if let fileURL {
            fileWatcher = DocumentFileWatcher(url: fileURL, events: [.delete, .rename, .write, .extend]) { [weak self] in
                // Another file may stand in its place now.
                self?.watchFile()
                self?.checkForDiskChange()
            }
        } else if let deletedFile {
            var folder = deletedFile.url
            repeat {
                folder.deleteLastPathComponent()
                fileWatcher = DocumentFileWatcher(url: folder, events: [.delete, .rename, .write]) { [weak self] in
                    self?.watchFile()
                }
            } while fileWatcher == nil && folder.pathComponents.count > 1
            // It may have come back before the watching began.
            reattach(to: deletedFile)
        }
    }

    /// A late write is moved to the file, where it counts as any other change.
    private func watchReplacedFile(of replacement: FileReplacementService.Replacement) {
        guard let saved = knownDigest else { return }
        var expected = saved
        let file = replacement.replacedFile
        var seenDate = replacement.replacedFileDate
        var seen = replacement.replacedDigest
        let look: @MainActor () -> Void = { [weak self] in
            guard let self, let url = fileURL, let date = file.modificationDate, date != seenDate else { return }
            seenDate = date
            guard (try? file.seek(toOffset: 0)) != nil, let data = try? file.readToEnd() ?? Data() else { return }
            let digest = ContentDigest(of: data)
            guard digest != seen else { return }
            seen = digest
            do {
                guard try FileReplacementService.replace(url, with: data, expecting: expected, keepingVersion: expected == saved) != nil else { return }
                expected = digest
                watchFile()
                checkForDiskChange(reading: true)
            } catch {
                do { try keep(data, for: url) } catch { presentError(error) }
            }
        }
        replacedFileWatcher = DocumentFileWatcher(descriptor: dup(file.fileDescriptor), events: [.write, .extend], onChange: look)
        look()
    }

    private func keep(_ data: Data, for url: URL) throws {
        let copy = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: copy) }
        do {
            try data.write(to: copy)
            try FileReplacementService.keep(copy, for: url)
        } catch let error as CocoaError {
            // The file the user knows, not the copy.
            throw CocoaError(error.code, userInfo: [NSURLErrorKey: url, NSFilePathErrorKey: url.path, NSUnderlyingErrorKey: error])
        }
    }

    override func close() {
        fileWatcher = nil
        replacedFileWatcher = nil
        pendingSave?.cancel()
        super.close()
    }

    nonisolated override func presentedItemDidChange() {
        Task { @MainActor in self.checkForDiskChange() }
    }

    nonisolated override func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable (Error?) -> Void) {
        Task { @MainActor in
            self.detachFromDeletedFile()
            completionHandler(nil)
        }
    }

    /// Loads a file another app changed, or asks when there are unsaved edits. A file with the date it should have is only
    /// read when asked to.
    func checkForDiskChange(reading: Bool = false) {
        guard savesUnderWay == 0 else {
            diskCheckIsDue = true
            return
        }
        diskCheckIsDue = false
        if let deletedFile, fileURL == nil { return reattach(to: deletedFile) }
        guard let url = fileURL, !isAskingAboutDiskChange else { return }
        if fileWatcher == nil { watchFile() }
        let knownDate = fileModificationDate
        let known = knownDigest
        Task {
            let disk = await Self.diskState(of: url, unlessModifiedAt: reading ? nil : knownDate, known: known)
            guard fileURL == url, savesUnderWay == 0, fileModificationDate == knownDate, knownDigest == known else {
                checkForDiskChange(reading: reading)
                return
            }
            switch disk {
            case .unchanged(let date): fileModificationDate = date
            case .unreadable: break
            case .missing: detachFromDeletedFile()
            case .contents(let contents, let digest, let date):
                if contents.data() == currentContents.data() {
                    knownDigest = digest
                    fileModificationDate = date
                } else if hasUnsavedText {
                    askAboutDiskChange()
                } else {
                    load(contents, digest: digest, modifiedAt: date)
                }
            }
        }
    }

    @concurrent
    private nonisolated static func diskState(of url: URL, unlessModifiedAt date: Date?, known: ContentDigest?) async -> DiskState {
        DiskState(of: url, unlessModifiedAt: date, known: known)
    }

    /// Typing is counted as an edit only when its undo step closes, so an open step counts here.
    var hasUnsavedText: Bool {
        isDocumentEdited || hasUnautosavedChanges || (undoManager?.groupingLevel ?? 0) > 0
    }

    private func askAboutDiskChange() {
        guard !isAskingAboutDiskChange, fileURL != nil, windowForSheet != nil else { return }
        isAskingAboutDiskChange = true
        onceNothingWaits { self.showDiskChangeAlert() }
    }

    private func showDiskChangeAlert() {
        guard let url = fileURL, let window = windowForSheet else {
            isAskingAboutDiskChange = false
            return
        }
        let alert = NSAlert()
        alert.messageText = "Another app changed “\(url.lastPathComponent)”."
        alert.informativeText = """
            You also have unsaved edits. If you keep them, they replace the file, and the other version stays under \
            File > Revert To > Browse All Versions, or beside the file on a disk that keeps no versions. \
            If you load the changed file, Undo brings your edits back.
            """
        alert.addButton(withTitle: "Keep My Edits")
        alert.addButton(withTitle: "Load Changed File")
        alert.beginSheetModal(for: window) { response in
            self.onceNothingWaits {
                self.isAskingAboutDiskChange = false
                switch response {
                case .alertFirstButtonReturn: self.replaceChangedFile(at: url)
                case .alertSecondButtonReturn: self.loadChangedFile(at: url)
                default: break
                }
            }
        }
    }

    private func replaceChangedFile(at url: URL) {
        do {
            // Kept elsewhere first. A file that changes again after that is asked about again.
            if let data = try? Data(contentsOf: url) {
                try keep(data, for: url)
                knownDigest = ContentDigest(of: data)
            }
            save(nil)
        } catch {
            tell(error)
        }
    }

    private func loadChangedFile(at url: URL) {
        switch DiskState(of: url, unlessModifiedAt: nil, known: nil) {
        case .contents(let contents, let digest, let date): load(contents, digest: digest, modifiedAt: date)
        case .unreadable(let error): presentError(error)
        case .missing: detachFromDeletedFile()
        case .unchanged: break
        }
    }

    private func load(_ contents: FileContents, digest: ContentDigest, modifiedAt date: Date) {
        fileState.withLock { state in
            state.known = digest
            state.versionDate = nil
        }
        // Without an editor nothing is undone, so no edit is counted.
        loadedText = textView == nil ? nil : contents.text
        replaceText(with: contents.text) { self.setFormat(contents.lineEnding, hasBOM: contents.hasBOM) }
        updateLanguage()
        fileModificationDate = date
        updateChangeCount(.changeCleared)
    }

    /// Keeps the text of a deleted file as an unsaved document, so closing it asks and nothing puts the file back unasked.
    /// A page has no edits to lose, so it only stays on show.
    private func detachFromDeletedFile() {
        guard let url = fileURL else { return }
        deletedFile = DeletedFile(url: url, savedText: hasUnsavedText ? nil : textStorage.string)
        fileURL = nil
        fileModificationDate = nil
        displayName = url.lastPathComponent
        if !showsPage { updateChangeCount(.changeDone) }
        updateWindowTitles()
    }

    /// AppKit calls a document without a file Untitled until told to look at its name again.
    private func updateWindowTitles() {
        for controller in windowControllers { controller.synchronizeWindowTitleWithDocumentName() }
    }

    /// Follows a file that came back, as it does when a branch is switched and switched back.
    private func reattach(to file: DeletedFile) {
        guard FileManager.default.fileExists(atPath: file.url.path) else { return }
        deletedFile = nil
        displayName = nil
        fileURL = file.url
        updateWindowTitles()
        if textStorage.string == file.savedText {
            updateChangeCount(.changeCleared)
            discardDraft()
        }
        checkForDiskChange()
    }

    private func discardDraft() {
        guard let draft = autosavedContentsFileURL else { return }
        autosavedContentsFileURL = nil
        try? FileManager.default.removeItem(at: draft)
    }

    // MARK: Changing the text

    var textView: NSTextView? { storage.layoutManagers.first?.firstTextView }

    /// Replaces only the part that differs, as one undo step, so the cursor and the scroll position stay.
    private func replaceText(with text: String, alongside change: (() -> Void)? = nil) {
        let old = textStorage.string as NSString
        let new = text as NSString
        let prefix = old.commonPrefixLength(with: new)
        let suffix = old.commonSuffixLength(with: new, after: prefix)
        let range = NSRange(location: prefix, length: old.length - prefix - suffix)
        let replacement = new.substring(with: NSRange(location: prefix, length: new.length - prefix - suffix))
        guard let textView, let undoManager else {
            storage.replaceCharacters(in: range, with: replacement)
            change?()
            undoManager?.removeAllActions()
            return
        }
        textView.breakUndoCoalescing()
        // Closed here, the step is counted now and not after the caller has marked the document saved.
        let groupedByEvent = undoManager.groupsByEvent
        if undoManager.groupingLevel == 0 { undoManager.groupsByEvent = false }
        undoManager.beginUndoGrouping()
        if textView.shouldChangeText(in: range, replacementString: replacement) {
            storage.replaceCharacters(in: range, with: replacement)
            textView.didChangeText()
        }
        change?()
        undoManager.endUndoGrouping()
        undoManager.groupsByEvent = groupedByEvent
    }

    /// For a new document that starts with text.
    func fill(with text: String) {
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: text)
        updateChangeCount(.changeDone)
    }

    /// Changes every line ending, as one undo step.
    func convert(to newEnding: LineEnding) {
        guard newEnding != lineEnding else { return }
        let text = textStorage.string
        let cursor = textView?.selectedRange().location ?? 0
        let before = (text as NSString).substring(to: cursor)
        let changeEnding = { self.setFormat(newEnding, hasBOM: self.writtenBOM) }
        replaceText(with: newEnding.applied(to: text), alongside: changeEnding)
        textView?.setSelectedRange(NSRange(location: (newEnding.applied(to: before) as NSString).length, length: 0))
    }

    private func setFormat(_ newEnding: LineEnding, hasBOM: Bool) {
        let oldEnding = lineEnding
        let hadBOM = writtenBOM
        undoManager?.registerUndo(withTarget: self) { $0.setFormat(oldEnding, hasBOM: hadBOM) }
        lineEnding = newEnding
        writtenBOM = hasBOM
        editorWindow?.documentFormatDidChange()
    }

    /// Saving a page nobody can edit would only change the file's date, and a duplicate would open its source.
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if showsPage, item.action == #selector(save(_:)) || item.action == #selector(duplicate(_:)) { return false }
        return super.validateUserInterfaceItem(item)
    }

    // MARK: Language

    private var isMarkdownFile: Bool { detectedLanguage == .markdown }

    private var fitsPage: Bool { textStorage.string.utf8.count <= MarkdownPreviewViewController.byteLimit }

    private var detectedLanguage: LanguageID {
        detectLanguage(of: (fileURL ?? deletedFile?.url)?.lastPathComponent ?? displayName)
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
            if isDocumentEdited || hasUnautosavedChanges { autosaveNow() }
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
    }

    override func restoreState(with coder: NSCoder) {
        super.restoreState(with: coder)
        let name = coder.decodeObject(of: NSString.self, forKey: Self.languageKey) as String?
        if let language = name.flatMap(LanguageID.init) { choose(language: language) }
    }

    // MARK: Printing

    override func printDocument(_ sender: Any?) {
        guard !showsPage else { return super.printDocument(sender) }
        Task {
            let highlighter = TreeSitterHighlighter()
            let text = textStorage.string
            await highlighter.reset(text: text, language: language, revision: 0)
            let whole = NSRange(location: 0, length: (text as NSString).length)
            printedSpans = (try? await highlighter.highlights(in: whole).spans) ?? []
            super.printDocument(sender)
        }
    }

    override func printOperation(withSettings settings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = printInfo.copy() as? NSPrintInfo ?? NSPrintInfo()
        for (key, value) in settings { info.dictionary()[key] = value }
        if showsPage, let operation = editorWindow?.printOperation(fileName: displayName, printInfo: info) { return operation }
        return PrintService.operation(text: textStorage.string, spans: printedSpans, fileName: displayName, printInfo: info)
    }
}

private extension LineEnding {
    func applied(to text: String) -> String {
        let whole = { (text: NSString) in NSRange(location: 0, length: text.length) }
        let source = text as NSString
        let unix = source.replacingOccurrences(of: "\r\n", with: "\n", options: .literal, range: whole(source)) as NSString
        guard self == .crlf else { return unix as String }
        return unix.replacingOccurrences(of: "\n", with: "\r\n", options: .literal, range: whole(unix))
    }
}

private extension NSString {
    /// UTF-16 units, never ending inside a surrogate pair or a CRLF.
    func commonPrefixLength(with other: NSString) -> Int {
        let limit = min(length, other.length)
        var count = 0
        while count < limit, character(at: count) == other.character(at: count) { count += 1 }
        return wholeCharacterBoundary(before: count, in: other)
    }

    func commonSuffixLength(with other: NSString, after prefix: Int) -> Int {
        let limit = min(length, other.length) - prefix
        var count = 0
        while count < limit, character(at: length - count - 1) == other.character(at: other.length - count - 1) { count += 1 }
        while count > 0, splitsCharacter(at: length - count) || other.splitsCharacter(at: other.length - count) { count -= 1 }
        return count
    }

    private func wholeCharacterBoundary(before index: Int, in other: NSString) -> Int {
        var index = index
        while index > 0, splitsCharacter(at: index) || other.splitsCharacter(at: index) { index -= 1 }
        return index
    }

    private func splitsCharacter(at index: Int) -> Bool {
        guard index > 0, index < length else { return false }
        let before = character(at: index - 1)
        let after = character(at: index)
        return UTF16.isLeadSurrogate(before) && UTF16.isTrailSurrogate(after) || before == 0x0D && after == 0x0A
    }
}
