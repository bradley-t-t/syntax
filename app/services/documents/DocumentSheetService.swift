import AppKit

/// Shows the sheets of one document, each when no save waits.
@MainActor
final class DocumentSheetService {
    /// Why saves have failed since the last one that worked, so each reason is told once.
    private var toldFailures: Set<String> = []

    nonisolated init() {}

    func saveDidWork() {
        toldFailures = []
    }

    /// Says why something the user asked for failed, unless a sheet is still saying so.
    func tell(_ error: any Error, in document: TextDocument) {
        if document.windowForSheet?.attachedSheet == nil { toldFailures = [] }
        tellOnce(error, in: document)
    }

    func tellOnce(_ error: any Error, in document: TextDocument) {
        let error = error as NSError
        guard error.domain != NSCocoaErrorDomain || error.code != NSUserCancelledError, let window = document.windowForSheet,
              toldFailures.insert("\(error.domain) \(error.code)").inserted else { return }
        Self.onceNothingWaits { document.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil) }
    }

    /// AppKit waits for an earlier save in a modal loop, which never ends if a sheet begins or ends in it. The default mode comes after it.
    static func onceNothingWaits(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.default]) { MainActor.assumeIsolated { action() } }
    }
}
