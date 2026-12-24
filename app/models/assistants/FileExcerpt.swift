import Foundation

/// The open file as a model is told about it.
struct FileExcerpt: Sendable {
    let name: String
    let language: String
    let text: String
    let selection: ClosedRange<Int>?
    /// The lines `text` holds when the file is too long to send whole.
    let part: ClosedRange<Int>?

    /// In UTF-16 units, about fifty thousand tokens.
    static let limit = 200_000
}

extension FileExcerpt {
    @MainActor
    init(document: TextDocument, selection: ClosedRange<Int>?) {
        let whole = document.textStorage.string as NSString
        name = document.displayName
        language = document.language.displayName
        self.selection = selection
        guard whole.length > Self.limit else {
            text = whole as String
            part = nil
            return
        }
        let index = LineIndex(text: whole)
        let cursor = min(document.textView?.selectedRange().location ?? 0, whole.length)
        let start = max(0, min(cursor - Self.limit / 2, whole.length - Self.limit))
        let first = start == 0 ? 1 : min(index.line(at: start) + 1, index.lineCount)
        let last = max(first, index.line(at: start + Self.limit) - 1)
        let from = index.start(ofLine: first)
        text = whole.substring(with: NSRange(location: from, length: max(0, index.range(ofLine: last).upperBound - from)))
        part = first...last
    }
}
