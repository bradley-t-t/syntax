import AppKit

/// Changes the text of a whole document as one undo step.
@MainActor
enum DocumentTextService {
    /// Replaces only the part that differs, as one undo step, so the cursor and the scroll position stay.
    static func replaceText(of document: TextDocument, with text: String, alongside change: (() -> Void)? = nil) {
        let storage = document.textStorage
        let old = storage.string as NSString
        let new = text as NSString
        let prefix = old.commonPrefixLength(with: new)
        let suffix = old.commonSuffixLength(with: new, after: prefix)
        let range = NSRange(location: prefix, length: old.length - prefix - suffix)
        let replacement = new.substring(with: NSRange(location: prefix, length: new.length - prefix - suffix))
        guard let textView = document.textView, let undoManager = document.undoManager else {
            storage.replaceCharacters(in: range, with: replacement)
            change?()
            document.undoManager?.removeAllActions()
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

    /// Changes the text as if it were typed: it can be undone, and is saved after a pause. A page has no editor to count the
    /// edit or show it, so both are done here.
    static func edit(_ document: TextDocument, to text: String) {
        replaceText(of: document, with: text)
        guard document.textView == nil else { return }
        document.updateChangeCount(.changeDone)
        document.editorWindow?.documentFormatDidChange()
    }

    /// Takes in an edit that is already on show, and keeps its undo steps, in the document's page.
    static func take(_ text: String, fromPageOf document: TextDocument) {
        replaceText(of: document, with: document.lineEnding.applied(to: text))
        document.updateChangeCount(.changeDone)
    }

    /// Changes every line ending, as one undo step.
    static func convert(_ document: TextDocument, to newEnding: LineEnding) {
        guard newEnding != document.lineEnding else { return }
        let text = document.textStorage.string
        let cursor = document.textView?.selectedRange().location ?? 0
        let before = (text as NSString).substring(to: cursor)
        let changeEnding = { document.setFormat(newEnding, hasBOM: document.hasBOM) }
        replaceText(of: document, with: newEnding.applied(to: text), alongside: changeEnding)
        document.textView?.setSelectedRange(NSRange(location: (newEnding.applied(to: before) as NSString).length, length: 0))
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
