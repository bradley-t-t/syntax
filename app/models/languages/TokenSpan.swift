import Foundation

/// `range` counts UTF-16 units from the start of the text.
struct TokenSpan: Sendable {
    let kind: TokenKind
    let range: NSRange
}
