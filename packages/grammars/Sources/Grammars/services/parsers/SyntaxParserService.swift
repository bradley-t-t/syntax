import SyntaxArena
import TreeSitter

public typealias SyntaxRange = TreeSitter.TSRange

/// Parses UTF-16 text within a budget. The memory of its trees is its own and has a hard limit.
/// Once that is passed, the parser and every tree it made are of no more use, and each call throws.
public final class SyntaxParserService {
    public enum Failure: Error {
        case refused(Grammar)
    }

    private struct Source {
        let text: UnsafeBufferPointer<UInt16>
        let budget: Budget
    }

    /// One comment without an end is read to the end of the text over and over, between two calls for progress.
    /// So the text is handed out in pieces of this many units, and none once the budget is spent.
    private static let pieceLength = 16_384

    let arena: UnsafeMutablePointer<SyntaxArena>
    private let pointer: OpaquePointer?

    public init(memoryCapacity: Int) {
        arena = syntax_arena_new(memoryCapacity)
        pointer = syntax_arena_parser(arena)
    }

    /// In bytes.
    public var memoryUsed: Int { arena.pointee.used }

    /// Frees the parser with all it made.
    deinit {
        syntax_arena_destroy(arena)
    }

    /// Reads only `ranges` of the text, and all of it when there are none.
    public func parse(
        _ text: UnsafeBufferPointer<UInt16>, as grammar: Grammar, ranges: [SyntaxRange],
        reusing old: SyntaxTree?, within budget: Budget
    ) throws -> SyntaxTree {
        try budget.check()
        guard let pointer else { throw Budget.Excess.memory }
        let tree = withUnsafePointer(to: Source(text: text, budget: budget)) { source in
            syntax_arena_parse(
                arena, pointer, grammar.language.tsLanguage, ranges, UInt32(ranges.count), old?.pointer,
                TSInput(
                    payload: UnsafeMutableRawPointer(mutating: source),
                    read: { payload, offset, _, count in
                        let source = payload!.assumingMemoryBound(to: Source.self)
                        let text = source.pointee.text
                        let start = min(Int(offset) / 2, text.count)
                        let length = source.pointee.budget.isSpent ? 0 : min(text.count - start, SyntaxParserService.pieceLength)
                        count!.pointee = UInt32(length * 2)
                        return text.baseAddress.map { UnsafeRawPointer($0 + start).assumingMemoryBound(to: CChar.self) }
                    },
                    encoding: TSInputEncodingUTF16LE, decode: nil
                ),
                TSParseOptions(payload: budget.payload, progress_callback: { Budget.from($0!.pointee.payload).isSpent })
            )
        }
        if arena.pointee.is_full { throw Budget.Excess.memory }
        guard let tree else { throw budget.excess ?? Failure.refused(grammar) }
        let parsed = SyntaxTree(tree, of: self)
        // A parse that ended as the budget did may have missed the rest of the text.
        if let excess = budget.excess { throw excess }
        return parsed
    }
}

public final class SyntaxTree {
    let pointer: OpaquePointer
    let parser: SyntaxParserService

    init(_ pointer: OpaquePointer, of parser: SyntaxParserService) {
        self.pointer = pointer
        self.parser = parser
    }

    deinit {
        syntax_arena_delete_tree(parser.arena, pointer)
    }

    var root: TSNode { ts_tree_root_node(pointer) }

    /// Moves the nodes after an edit of the text. The next parse reads the edited part again.
    public func apply(_ edit: TSInputEdit) {
        withUnsafePointer(to: edit) { syntax_arena_edit(parser.arena, pointer, $0) }
    }

    /// The ranges it was parsed from, moved by the edits since.
    public var ranges: [SyntaxRange] {
        var count: UInt32 = 0
        guard !parser.arena.pointee.is_full, let ranges = ts_tree_included_ranges(pointer, &count) else { return [] }
        defer { free(ranges) }
        return Array(UnsafeBufferPointer(start: ranges, count: Int(count)))
    }
}
