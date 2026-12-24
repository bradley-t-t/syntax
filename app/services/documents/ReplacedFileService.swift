import AppKit

/// Follows the file that the last save of one document replaced.
@MainActor
final class ReplacedFileService {
    /// Watches the file that the last save replaced, for an app that had it open and writes to it late.
    private var replacedFileWatcher: DocumentFileWatcherService?

    nonisolated init() {}

    /// A late write is moved to the file, where it counts as any other change.
    func watchReplacedFile(of replacement: FileReplacementService.Replacement, for document: TextDocument) {
        guard let saved = document.writer.knownDigest else { return }
        var expected = saved
        let file = replacement.replacedFile
        var seenDate = replacement.replacedFileDate
        var seen = replacement.replacedDigest
        let look: @MainActor () -> Void = { [weak document] in
            guard let document, let url = document.fileURL, let date = file.modificationDate, date != seenDate else { return }
            seenDate = date
            guard (try? file.seek(toOffset: 0)) != nil, let data = try? file.readToEnd() ?? Data() else { return }
            let digest = ContentDigest(of: data)
            guard digest != seen else { return }
            seen = digest
            do {
                guard try FileReplacementService.replace(url, with: data, expecting: expected, keepingVersion: expected == saved) != nil else { return }
                expected = digest
                document.disk.watchFile(of: document)
                document.checkForDiskChange(reading: true)
            } catch {
                do { try DocumentConflictService.keep(data, for: url) } catch { document.presentError(error) }
            }
        }
        replacedFileWatcher = DocumentFileWatcherService(descriptor: dup(file.fileDescriptor), events: [.write, .extend], onChange: look)
        look()
    }

    func stopWatching() {
        replacedFileWatcher = nil
    }
}
