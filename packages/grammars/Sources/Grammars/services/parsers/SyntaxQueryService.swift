import Foundation
import SyntaxArena
import TreeSitter

/// A compiled file of patterns, and what each capture's text must be for a pattern to count.
public final class SyntaxQueryService: Sendable {
    public struct Match {
        public let patternIndex: Int
        /// Valid only until the next match.
        public let captures: UnsafeBufferPointer<TSQueryCapture>
    }

    public enum Failure: Error {
        case invalid(Grammar, byteOffset: Int)
    }

    /// Far more than real code needs at once, and few enough to keep each step short.
    private static let openMatchLimit: UInt32 = 1024
    /// A longer capture is tested by its beginning.
    private static let testedLength = 1000

    public let captureNames: [String]
    /// The values a pattern sets with `#set!`, by pattern.
    public let settings: [[String: String]]
    private let tests: [[(capture: UInt32, predicate: SwiftTreeSitter.Predicate)]]
    private nonisolated(unsafe) let pointer: OpaquePointer

    public init(_ grammar: Grammar, contentsOf url: URL) throws {
        let source = try Data(contentsOf: url)
        var offset: UInt32 = 0
        var error = TSQueryErrorNone
        let query = source.withUnsafeBytes {
            ts_query_new(grammar.language.tsLanguage, $0.bindMemory(to: CChar.self).baseAddress, UInt32($0.count), &offset, &error)
        }
        guard let query else { throw Failure.invalid(grammar, byteOffset: Int(offset)) }
        pointer = query
        captureNames = (0..<ts_query_capture_count(query)).map { index in
            var length: UInt32 = 0
            return String(cString: ts_query_capture_name_for_id(query, index, &length))
        }
        var settings: [[String: String]] = []
        var tests: [[(capture: UInt32, predicate: SwiftTreeSitter.Predicate)]] = []
        for pattern in 0..<ts_query_pattern_count(query) {
            var set: [String: String] = [:]
            var needed: [(capture: UInt32, predicate: SwiftTreeSitter.Predicate)] = []
            for clause in Self.clauses(of: query, pattern) {
                switch (clause.name, clause.capture) {
                case ("set!", nil) where clause.values.count == 2: set[clause.values[0]] = clause.values[1]
                case ("eq?", let capture?): needed.append((capture, .eq(clause.values, captureNames: [])))
                case ("any-of?", let capture?): needed.append((capture, .anyOf(Set(clause.values), captureName: "")))
                case ("match?", let capture?):
                    needed.append((capture, .match(try NSRegularExpression(pattern: clause.values.first ?? ""), captureNames: [])))
                // `is-not? local` holds everywhere, because no query here marks locals.
                default: break
                }
            }
            settings.append(set)
            tests.append(needed)
        }
        self.settings = settings
        self.tests = tests
    }

    deinit {
        ts_query_delete(pointer)
    }

    /// Calls `body` with each match that touches `range` of the text.
    public func forEachMatch(
        in tree: SyntaxTree, _ text: UnsafeBufferPointer<UInt16>, range: NSRange, within budget: Budget,
        _ body: (Match) throws -> Void
    ) throws {
        let arena = tree.parser.arena
        var options = TSQueryCursorOptions(
            payload: budget.payload, progress_callback: { Budget.from($0!.pointee.payload).isSpent }
        )
        try withUnsafePointer(to: &options) { options in
            guard !arena.pointee.is_full, let cursor = syntax_arena_cursor(
                arena, pointer, tree.root, UInt32(range.location * 2), UInt32(NSMaxRange(range) * 2), Self.openMatchLimit, options
            ) else { return }
            defer { syntax_arena_delete_cursor(arena, cursor) }
            var match = TSQueryMatch()
            while syntax_arena_next_match(arena, cursor, &match) {
                try budget.check()
                let captures = UnsafeBufferPointer(start: match.captures, count: Int(match.capture_count))
                let pattern = Int(match.pattern_index)
                if tests[pattern].allSatisfy({ test in Self.holds(test, captures, text) }) {
                    try body(Match(patternIndex: pattern, captures: captures))
                }
            }
        }
        if arena.pointee.is_full { throw Budget.Excess.memory }
        // A cursor out of time ends as if there were no more matches.
        if let excess = budget.excess { throw excess }
    }

    private static func holds(
        _ test: (capture: UInt32, predicate: SwiftTreeSitter.Predicate), _ captures: UnsafeBufferPointer<TSQueryCapture>,
        _ text: UnsafeBufferPointer<UInt16>
    ) -> Bool {
        captures.allSatisfy { capture in
            guard capture.index == test.capture else { return true }
            let start = min(Int(ts_node_start_byte(capture.node)) / 2, text.count)
            let end = min(Int(ts_node_end_byte(capture.node)) / 2, text.count, start + testedLength)
            return test.predicate.evalulate(with: String(decoding: text[start..<end], as: UTF16.self))
        }
    }

    private static func clauses(
        of query: OpaquePointer, _ pattern: UInt32
    ) -> [(name: String, capture: UInt32?, values: [String])] {
        var count: UInt32 = 0
        let steps = UnsafeBufferPointer(start: ts_query_predicates_for_pattern(query, pattern, &count), count: Int(count))
        return steps.split { $0.type == TSQueryPredicateStepTypeDone }.map { steps in
            var values = steps.filter { $0.type == TSQueryPredicateStepTypeString }.map { step in
                var length: UInt32 = 0
                return String(cString: ts_query_string_value_for_id(query, step.value_id, &length))
            }
            return (values.removeFirst(), steps.first { $0.type == TSQueryPredicateStepTypeCapture }?.value_id, values)
        }
    }
}
