import Foundation

/// `range` is the replaced text, in UTF-16 units of the text before the edit.
struct TextEdit: Sendable {
    let range: NSRange
    let replacement: String
    let revision: Int
}
