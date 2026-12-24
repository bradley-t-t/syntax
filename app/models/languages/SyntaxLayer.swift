import Foundation
import Grammars

/// One language's parse of the text: the whole file, or one stretch of it in an embedded language.
final class SyntaxLayer {
    /// What tells one embedded stretch from another.
    struct Key: Hashable {
        let grammar: Grammar
        let startByte: UInt32
    }

    struct Embedded {
        let grammar: Grammar
        let ranges: [SyntaxRange]

        var key: Key { Key(grammar: grammar, startByte: ranges[0].start_byte) }
        var length: Int { Int(ranges[ranges.count - 1].end_byte - ranges[0].start_byte) / 2 }
    }

    let grammar: Grammar
    /// None for the whole text.
    private var ranges: [SyntaxRange]
    private let configuration: LanguageRegistryService.Configuration
    private var tree: SyntaxTree?
    private var isCurrent = false

    init(grammar: Grammar, ranges: [SyntaxRange] = []) throws {
        self.grammar = grammar
        self.ranges = ranges
        configuration = try LanguageRegistryService.shared.configuration(for: grammar)
    }

    var key: Key { Key(grammar: grammar, startByte: ranges.first?.start_byte ?? 0) }

    func apply(_ edit: TSInputEdit) {
        guard let tree else { return }
        let touched = ranges.isEmpty || ranges.contains { edit.start_byte <= $0.end_byte && edit.old_end_byte >= $0.start_byte }
        tree.apply(edit)
        if !ranges.isEmpty { ranges = tree.ranges }
        if touched { isCurrent = false }
    }

    /// Brings the tree up to date.
    func parse(_ source: SourceText, ranges: [SyntaxRange], with parser: SyntaxParserService, within budget: Budget) throws {
        if isCurrent, ranges.elementsEqual(self.ranges, by: { $0.start_byte == $1.start_byte && $0.end_byte == $1.end_byte }) { return }
        // Whether a `*` opens or closes depends on text far from it, which the inline Markdown parser does not track.
        // A paragraph is short, so it is read again whole.
        let old = grammar == .markdownInline ? nil : tree
        tree = try source.withUnits { try parser.parse($0, as: grammar, ranges: ranges, reusing: old, within: budget) }
        self.ranges = ranges
        isCurrent = true
    }

    func paint(_ source: SourceText, in range: NSRange, on canvas: inout SpanCanvas, within budget: Budget) throws {
        guard let tree else { return }
        try source.withUnits { text in
            try configuration.highlights.forEachMatch(in: tree, text, range: range, within: budget) { match in
                for capture in match.captures {
                    canvas.add(
                        configuration.effects[Int(capture.index)], from: ts_node_start_byte(capture.node) / 2,
                        to: ts_node_end_byte(capture.node) / 2, patternIndex: match.patternIndex
                    )
                }
            }
        }
        canvas.flush()
        try budget.check()
    }

    /// The stretches of other languages that touch `range`.
    func embedded(_ source: SourceText, in range: NSRange, within budget: Budget) throws -> [Embedded] {
        guard let tree, let query = configuration.injections else { return [] }
        var found: [Embedded] = []
        try source.withUnits { text in
            try query.forEachMatch(in: tree, text, range: range, within: budget) { match in
                var name = query.settings[match.patternIndex]["injection.language"]
                var content: TSNode?
                for capture in match.captures {
                    switch query.captureNames[Int(capture.index)] {
                    case "injection.language": name = source.string(in: Self.range(of: capture.node))
                    case "injection.content": content = capture.node
                    default: break
                    }
                }
                guard let content, let name, let grammar = LanguageRegistryService.shared.grammar(named: name),
                      NSIntersectionRange(Self.range(of: content), range).length > 0
                else { return }
                let ranges = try Self.ranges(of: content, within: budget)
                if !ranges.isEmpty { found.append(Embedded(grammar: grammar, ranges: ranges)) }
            }
        }
        return found
    }

    private static func range(of node: TSNode) -> NSRange {
        let start = Int(ts_node_start_byte(node)) / 2
        return NSRange(location: start, length: Int(ts_node_end_byte(node)) / 2 - start)
    }

    /// The node without its children, which are the outer language's own marks, such as the `>` of a quote.
    private static func ranges(of node: TSNode, within budget: Budget) throws -> [SyntaxRange] {
        var ranges: [SyntaxRange] = []
        var start = (point: ts_node_start_point(node), byte: ts_node_start_byte(node))
        func close(at point: TSPoint, _ byte: UInt32) {
            guard byte > start.byte else { return }
            ranges.append(SyntaxRange(start_point: start.point, end_point: point, start_byte: start.byte, end_byte: byte))
        }
        var cursor = ts_tree_cursor_new(node)
        defer { ts_tree_cursor_delete(&cursor) }
        var hasChild = ts_tree_cursor_goto_first_child(&cursor)
        while hasChild {
            let child = ts_tree_cursor_current_node(&cursor)
            if ts_node_is_named(child) {
                close(at: ts_node_start_point(child), ts_node_start_byte(child))
                start = (ts_node_end_point(child), ts_node_end_byte(child))
                try budget.check()
            }
            hasChild = ts_tree_cursor_goto_next_sibling(&cursor)
        }
        close(at: ts_node_end_point(node), ts_node_end_byte(node))
        return ranges
    }
}
