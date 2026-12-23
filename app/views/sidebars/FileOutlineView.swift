import AppKit

/// An outline whose Return key opens the selected row.
final class FileOutlineView: NSOutlineView {
    var onReturn: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let isReturn = event.charactersIgnoringModifiers == "\r" || event.charactersIgnoringModifiers == "\u{3}"
        if isReturn, event.modifierFlags.isDisjoint(with: [.command, .option, .control]) {
            onReturn?()
        } else {
            super.keyDown(with: event)
        }
    }
}
