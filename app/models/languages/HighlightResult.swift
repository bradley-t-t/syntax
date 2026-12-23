import Foundation

struct HighlightResult: Sendable {
    let spans: [TokenSpan]
    let range: NSRange
    let revision: Int
}
