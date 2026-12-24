import AppKit

/// Asks which text stays when another app changed a file that has unsaved edits here.
@MainActor
final class DocumentConflictService {
    private(set) var isAskingAboutDiskChange = false

    nonisolated init() {}

    func askAboutDiskChange(of document: TextDocument) {
        guard !isAskingAboutDiskChange, document.fileURL != nil, document.windowForSheet != nil else { return }
        isAskingAboutDiskChange = true
        DocumentSheetService.onceNothingWaits { self.showDiskChangeAlert(for: document) }
    }

    private func showDiskChangeAlert(for document: TextDocument) {
        guard let url = document.fileURL, let window = document.windowForSheet else {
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
            DocumentSheetService.onceNothingWaits {
                self.isAskingAboutDiskChange = false
                switch response {
                case .alertFirstButtonReturn: self.replaceChangedFile(at: url, of: document)
                case .alertSecondButtonReturn: self.loadChangedFile(at: url, of: document)
                default: break
                }
            }
        }
    }

    private func replaceChangedFile(at url: URL, of document: TextDocument) {
        do {
            // Kept elsewhere first. A file that changes again after that is asked about again.
            if let data = try? Data(contentsOf: url) {
                try Self.keep(data, for: url)
                document.writer.knownDigest = ContentDigest(of: data)
            }
            document.save(nil)
        } catch {
            document.sheets.tell(error, in: document)
        }
    }

    private func loadChangedFile(at url: URL, of document: TextDocument) {
        switch DiskState(of: url, unlessModifiedAt: nil, known: nil) {
        case .contents(let contents, let digest, let date): document.load(contents, digest: digest, modifiedAt: date)
        case .unreadable(let error): document.presentError(error)
        case .missing: document.disk.detachFromDeletedFile(document)
        case .unchanged: break
        }
    }

    static func keep(_ data: Data, for url: URL) throws {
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
}
