/// A heading, a function or another landmark of a file.
struct OutlineItem: Identifiable, Hashable, Sendable {
    enum Kind: Sendable {
        case heading, section, type, function, key, element

        var symbol: String {
            switch self {
            case .heading: "number"
            case .section: "bookmark"
            case .type: "cube"
            case .function: "function"
            case .key: "key"
            case .element: "chevron.left.forwardslash.chevron.right"
            }
        }
    }

    let title: String
    let kind: Kind
    /// Counted from 1.
    let line: Int
    /// 0 for the outermost.
    var level: Int

    var id: Int { line }
}
