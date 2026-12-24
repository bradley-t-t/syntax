import AppKit

/// Keeps one document in step with its file: loads what other apps write, and follows the file when it goes and comes back.
@MainActor
final class DocumentDiskService {
    struct DeletedFile {
        let url: URL
        /// Nil when there were unsaved edits as the file went.
        let savedText: String?
    }

    private var diskCheckIsDue = false
    private(set) var deletedFile: DeletedFile?
    private var fileWatcher: DocumentFileWatcher?

    nonisolated init() {}

    /// Watches the file, or the nearest folder that a deleted file may come back through.
    func watchFile(of document: TextDocument) {
        fileWatcher = nil
        if let fileURL = document.fileURL {
            fileWatcher = DocumentFileWatcher(url: fileURL, events: [.delete, .rename, .write, .extend]) { [weak self, weak document] in
                guard let self, let document else { return }
                // Another file may stand in its place now.
                watchFile(of: document)
                checkForDiskChange(of: document)
            }
        } else if let deletedFile {
            var folder = deletedFile.url
            repeat {
                folder.deleteLastPathComponent()
                fileWatcher = DocumentFileWatcher(url: folder, events: [.delete, .rename, .write]) { [weak self, weak document] in
                    guard let self, let document else { return }
                    watchFile(of: document)
                }
            } while fileWatcher == nil && folder.pathComponents.count > 1
            // It may have come back before the watching began.
            reattach(document, to: deletedFile)
        }
    }

    func stopWatching() {
        fileWatcher = nil
    }

    /// The text has a file again.
    func forgetDeletedFile() {
        deletedFile = nil
    }

    /// Loads a file another app changed, or asks when there are unsaved edits. A file with the date it should have is only
    /// read when asked to.
    func checkForDiskChange(of document: TextDocument, reading: Bool = false) {
        guard document.savesUnderWay == 0 else {
            diskCheckIsDue = true
            return
        }
        diskCheckIsDue = false
        if let deletedFile, document.fileURL == nil { return reattach(document, to: deletedFile) }
        guard let url = document.fileURL, !document.conflicts.isAskingAboutDiskChange else { return }
        if fileWatcher == nil { watchFile(of: document) }
        let knownDate = document.fileModificationDate
        let known = document.writer.knownDigest
        Task {
            let disk = await Self.diskState(of: url, unlessModifiedAt: reading ? nil : knownDate, known: known)
            guard document.fileURL == url, document.savesUnderWay == 0, document.fileModificationDate == knownDate, document.writer.knownDigest == known else {
                checkForDiskChange(of: document, reading: reading)
                return
            }
            switch disk {
            case .unchanged(let date): document.fileModificationDate = date
            case .unreadable: break
            case .missing: detachFromDeletedFile(document)
            case .contents(let contents, let digest, let date):
                if contents.data() == document.currentContents.data() {
                    document.writer.knownDigest = digest
                    document.fileModificationDate = date
                } else if document.hasUnsavedText {
                    document.conflicts.askAboutDiskChange(of: document)
                } else {
                    document.load(contents, digest: digest, modifiedAt: date)
                }
            }
        }
    }

    @concurrent
    private nonisolated static func diskState(of url: URL, unlessModifiedAt date: Date?, known: ContentDigest?) async -> DiskState {
        DiskState(of: url, unlessModifiedAt: date, known: known)
    }

    /// Keeps the text of a deleted file as an unsaved document, so closing it asks and nothing puts the file back unasked.
    /// A page has no edits to lose, so it only stays on show.
    func detachFromDeletedFile(_ document: TextDocument) {
        guard let url = document.fileURL else { return }
        deletedFile = DeletedFile(url: url, savedText: document.hasUnsavedText ? nil : document.textStorage.string)
        document.fileURL = nil
        document.fileModificationDate = nil
        document.displayName = url.lastPathComponent
        if !document.showsPage { document.updateChangeCount(.changeDone) }
        updateWindowTitles(of: document)
    }

    /// AppKit calls a document without a file Untitled until told to look at its name again.
    private func updateWindowTitles(of document: TextDocument) {
        for controller in document.windowControllers { controller.synchronizeWindowTitleWithDocumentName() }
    }

    /// Follows a file that came back, as it does when a branch is switched and switched back.
    private func reattach(_ document: TextDocument, to file: DeletedFile) {
        guard FileManager.default.fileExists(atPath: file.url.path) else { return }
        deletedFile = nil
        document.displayName = nil
        document.fileURL = file.url
        updateWindowTitles(of: document)
        if document.textStorage.string == file.savedText {
            document.updateChangeCount(.changeCleared)
            discardDraft(of: document)
        }
        checkForDiskChange(of: document)
    }

    private func discardDraft(of document: TextDocument) {
        guard let draft = document.autosavedContentsFileURL else { return }
        document.autosavedContentsFileURL = nil
        try? FileManager.default.removeItem(at: draft)
    }
}
