import AppKit
import Synchronization

/// Writes one document to its file, and knows what the file held when it was last read or written here.
final class DocumentWriteService: Sendable {
    private struct FileState {
        /// What the file held when it was last read or written here.
        var known: ContentDigest?
        /// When a version was last made of what the file held. Nil when that is not in Versions yet.
        var versionDate: Date?
        /// The bytes to save, while AppKit writes them itself.
        var dataToWrite: Data?
        /// The document's own file and what it must still hold, while AppKit replaces it.
        var ownFile: (url: URL, known: ContentDigest)?
        var replacement: FileReplacementService.Replacement?

        var needsVersion: Bool { versionDate.map { $0.timeIntervalSinceNow < -3600 } ?? true }
    }

    private let fileState = Mutex(FileState())

    var knownDigest: ContentDigest? {
        get { fileState.withLock { $0.known } }
        set { fileState.withLock { $0.known = newValue } }
    }

    /// The bytes to save, while AppKit writes them itself.
    var dataToWrite: Data? { fileState.withLock { $0.dataToWrite } }

    /// What the last save replaced, handed out once.
    func takeReplacement() -> FileReplacementService.Replacement? {
        fileState.withLock { state in
            defer { state.replacement = nil }
            return state.replacement
        }
    }

    /// The file was loaded again, and what it holds is not in Versions yet.
    func didLoad(_ digest: ContentDigest) {
        fileState.withLock { state in
            state.known = digest
            state.versionDate = nil
        }
    }

    /// The document's own file is swapped for the new one, so whatever another app wrote there meanwhile is never lost.
    func write(
        _ data: Data, to url: URL, replacingOwnFile replacesOwnFile: Bool, of document: TextDocument, writeWithAppKit: () throws -> Void
    ) throws {
        fileState.withLock { $0.dataToWrite = data }
        defer { fileState.withLock { $0.dataToWrite = nil } }
        let state = fileState.withLock { $0 }
        let known = replacesOwnFile ? state.known : nil
        if let known {
            document.unblockUserInteraction()
            do {
                if let replacement = try FileReplacementService.replace(url, with: data, expecting: known, keepingVersion: state.needsVersion) {
                    fileState.withLock { state in
                        state.known = ContentDigest(of: data)
                        state.replacement = replacement
                        if state.needsVersion { state.versionDate = .now }
                    }
                    return
                }
                // The volume cannot swap files.
                if try FileReplacementService.move(data, to: url, expecting: known, keepingVersion: state.needsVersion) {
                    fileState.withLock { state in
                        state.known = ContentDigest(of: data)
                        if state.needsVersion { state.versionDate = .now }
                    }
                    return
                }
            } catch {
                // The check after every save finds the other text and asks.
                throw CocoaError(.userCancelled)
            }
            fileState.withLock { $0.ownFile = (url, known) }
        }
        defer { fileState.withLock { $0.ownFile = nil } }
        do {
            try writeWithAppKit()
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

    /// Looks at the document's own file once more, as late as AppKit allows: after it wrote the new file elsewhere, or before it
    /// writes over the old one.
    func writeForAppKit(to place: URL, write: () throws -> Void) throws {
        guard let file = fileState.withLock({ $0.ownFile }) else { return try write() }
        let writesInPlace = place.resolvingSymlinksInPath() == file.url.resolvingSymlinksInPath()
        do {
            if writesInPlace { try FileReplacementService.check(file.url, expecting: file.known) }
            try write()
            if !writesInPlace { try FileReplacementService.check(file.url, expecting: file.known) }
        } catch is FileReplacementService.ChangedMeanwhile {
            throw CocoaError(.userCancelled)
        }
    }
}
