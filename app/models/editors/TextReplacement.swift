import Foundation

/// One piece of a larger edit. `range` counts UTF-16 units of the text before any piece is applied.
struct TextReplacement: Sendable {
    let range: NSRange
    let text: String
    /// Whether a cursor right where text is inserted stays in front of it.
    var keepsCursorBefore = false

    var delta: Int { text.utf16.count - range.length }
}
