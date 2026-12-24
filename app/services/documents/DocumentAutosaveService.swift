import AppKit

/// Decides when the edits of one document are saved unasked.
@MainActor
final class DocumentAutosaveService {
    private var pendingSave: Task<Void, Never>?
    /// When the first edit was made that no save has started for.
    private var firstUnsavedEdit: ContinuousClock.Instant?

    nonisolated init() {}

    private static let pauseBeforeSaving = Duration.seconds(2)
    static let longestTimeUnsaved = Duration.seconds(30)

    func saveDidStart() {
        firstUnsavedEdit = nil
    }

    func stop() {
        pendingSave?.cancel()
    }

    /// Saves once typing has paused, or has gone on for too long.
    func saveAfterPause(of pause: Duration = pauseBeforeSaving, in document: TextDocument) {
        let now = ContinuousClock.now
        let first = firstUnsavedEdit ?? now
        firstUnsavedEdit = first
        pendingSave?.cancel()
        pendingSave = Task { [weak document] in
            try? await Task.sleep(until: min(now + pause, first + Self.longestTimeUnsaved))
            guard !Task.isCancelled, let document else { return }
            // An open typing step is not counted as an edit yet.
            document.textView?.breakUndoCoalescing()
            if document.hasUnautosavedChanges { Self.autosaveNow(document) }
        }
    }

    static func autosaveNow(_ document: TextDocument) {
        document.autosave(withImplicitCancellability: false) { [weak document] error in
            if let error, let document { document.sheets.tellOnce(error, in: document) }
        }
    }
}
