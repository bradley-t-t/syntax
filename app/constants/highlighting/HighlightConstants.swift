import Grammars

/// Where color stops, so a large or broken file stays readable as plain text. Lengths count UTF-16 units.
enum HighlightConstants {
    /// Seconds for the first color of a text, and for each request after it.
    static let firstBudget = 2.8
    static let laterBudget = 2.0
    /// What the parser may hold for one document, in bytes, its use of the thread's stack included. The rest of the
    /// 500 MB that a document may take is the copies of the text.
    static let memory = 420 * 1024 * 1024
    /// What all open documents may hold together. Only documents at work at the same moment may pass it.
    static let sharedMemory = 1024 * 1024 * 1024
    /// Room for every nested call that fits in `memory`.
    static let stackSize = 256 * 1024 * 1024
    static let textLength = 8 * 1024 * 1024
    static let markdownLength = 1024 * 1024
    static let markdownInlineLength = 256 * 1024
    /// Past this the highlighter does not even keep the text.
    static let heldLength = 64 * 1024 * 1024
    static let lineLength = 20_000
    /// Markdown, an HTML block in it, a script in that.
    static let embeddingDepth = 3
    /// A longer edit is new text, not typing.
    static let typedLength = 64
    /// How long typing must rest before color is tried again after a stop. It is part of the budget.
    static let retryPause = 1.0

    /// What a text of this length is likely to need. Good code takes about 50 bytes for each unit, and up to twice
    /// that while an edit is parsed.
    static func usualMemory(forLength length: Int) -> Int {
        min(memory, 16 * 1024 * 1024 + length * 128)
    }

    static func textLength(for grammar: Grammar) -> Int {
        switch grammar {
        case .markdown: markdownLength
        case .markdownInline: markdownInlineLength
        default: textLength
        }
    }
}
