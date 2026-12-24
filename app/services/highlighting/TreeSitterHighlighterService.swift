import Foundation
import Grammars
import Synchronization

/// Colors one document. Edits only mark the tree, and the next request for color parses them together.
actor TreeSitterHighlighterService: HighlightProviding {
    /// The change that a budget ran out on.
    private struct Stop {
        let change: Int
        /// Typing must rest before the next try.
        var needsRest = true
    }

    nonisolated let id = UUID()
    private let executor = HighlightExecutorService()
    /// Edits and resets on their way in. Work in progress ends for them.
    private nonisolated let arrivals = Atomic<Int>(0)
    private var parser: SyntaxParserService?
    /// Nil when the text is too long to keep, or an edit did not fit it. Only `reset` brings it back.
    private var source: SourceText?
    private var language = LanguageID.plainText
    private var revision = 0
    /// Counts edits and resets.
    private var change = 0
    private var root: SyntaxLayer?
    private var embedded: [SyntaxLayer] = []
    private var hasColor = false
    private var stop: Stop?

    nonisolated var unownedExecutor: UnownedSerialExecutor { executor.asUnownedSerialExecutor() }

    /// Lets go of the trees on the highlighter's own thread, because a large one takes a while.
    isolated deinit {
        dropTrees()
        HighlightMemoryService.shared.remove(id)
    }

    nonisolated func reset(text: String, language: LanguageID, revision: Int) async {
        arrivals.add(1, ordering: .sequentiallyConsistent)
        await start(text, language, revision)
    }

    /// An edit no newer than the text is dropped.
    nonisolated func apply(_ edit: TextEdit) async {
        arrivals.add(1, ordering: .sequentiallyConsistent)
        await take(edit)
    }

    private func start(_ text: String, _ language: LanguageID, _ revision: Int) {
        arrivals.subtract(1, ordering: .sequentiallyConsistent)
        change += 1
        releaseTrees()
        source = text.utf16.count <= HighlightConstants.heldLength ? SourceText(text) : nil
        self.language = language
        self.revision = revision
        stop = nil
    }

    private func take(_ edit: TextEdit) {
        arrivals.subtract(1, ordering: .sequentiallyConsistent)
        guard edit.revision > revision else { return }
        revision = edit.revision
        change += 1
        guard let length = source?.length, edit.range.location >= 0, NSMaxRange(edit.range) <= length,
              let moved = source?.apply(edit)
        else {
            source = nil
            return releaseTrees()
        }
        root?.apply(moved)
        for layer in embedded { layer.apply(moved) }
        if max(edit.range.length, edit.replacement.utf16.count) > HighlightConstants.typedLength {
            hasColor = false
            stop?.needsRest = false
        }
    }

    /// The spans are in order and never overlap. Throws `CancellationError` when an edit or a reset arrives meanwhile.
    func highlights(in range: NSRange) async throws -> HighlightResult {
        let asked = change
        var firstBudget = HighlightConstants.firstBudget
        if let stop, stop.change != change, stop.needsRest {
            try await Task.sleep(for: .seconds(HighlightConstants.retryPause))
            guard change == asked else { throw CancellationError() }
            firstBudget -= HighlightConstants.retryPause
        }
        guard let source, stop?.change != change, let grammar = Grammar(rawValue: language.rawValue) else {
            return result([], range)
        }
        let length = source.length
        guard length <= HighlightConstants.textLength(for: grammar) else {
            releaseTrees()
            return result([], range)
        }
        HighlightMemoryService.shared.hold(HighlightConstants.usualMemory(forLength: length), isBusy: true, for: self)
        defer { HighlightMemoryService.shared.hold(parser?.memoryUsed ?? 0, isBusy: false, for: self) }
        var seconds = hasColor ? HighlightConstants.laterBudget : firstBudget
        while true {
            let budget = Budget(
                seconds: seconds, isInterrupted: { self.arrivals.load(ordering: .relaxed) > 0 || Task.isCancelled }
            )
            let hadTree = root != nil
            do {
                let spans = try colors(of: source, grammar, in: result([], range).range, within: budget)
                hasColor = root != nil
                stop = nil
                return result(spans, range)
            } catch Budget.Excess.interrupted {
                throw CancellationError()
            } catch Budget.Excess.memory where hadTree {
                // Once more from nothing, without the old tree beside the new one.
                dropTrees()
                seconds = budget.remainingSeconds
            } catch is Budget.Excess {
                stop = Stop(change: change)
                dropTrees()
                return result([], range)
            }
        }
    }

    /// Lets go of the memory that `HighlightMemoryService` wants for another document. The next request parses again.
    func releaseTrees() {
        dropTrees()
        HighlightMemoryService.shared.hold(0, isBusy: false, for: self)
    }

    private func result(_ spans: [TokenSpan], _ range: NSRange) -> HighlightResult {
        let visible = NSIntersectionRange(range, NSRange(location: 0, length: source?.length ?? 0))
        return HighlightResult(spans: spans, range: visible, revision: revision)
    }

    private func colors(
        of source: SourceText, _ grammar: Grammar, in range: NSRange, within budget: Budget
    ) throws -> [TokenSpan] {
        let parts = source.colorableRanges(in: range)
        guard !parts.isEmpty else { return [] }
        let parser = self.parser ?? SyntaxParserService(memoryCapacity: HighlightConstants.memory)
        self.parser = parser
        let root = try self.root ?? SyntaxLayer(grammar: grammar)
        self.root = root
        try root.parse(source, ranges: [], with: parser, within: budget)

        let known = Dictionary(embedded.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var used: [SyntaxLayer.Key: SyntaxLayer] = [:]
        var spans: [TokenSpan] = []
        for part in parts {
            var canvas = SpanCanvas(range: part)
            try root.paint(source, in: part, on: &canvas, within: budget)
            try paintEmbedded(
                in: root, source, part, on: &canvas, depth: 1, with: parser, within: budget, known: known, used: &used
            )
            spans += canvas.spans
        }
        embedded = Array(used.values)
        return spans
    }

    private func paintEmbedded(
        in parent: SyntaxLayer, _ source: SourceText, _ range: NSRange, on canvas: inout SpanCanvas,
        depth: Int, with parser: SyntaxParserService, within budget: Budget,
        known: [SyntaxLayer.Key: SyntaxLayer], used: inout [SyntaxLayer.Key: SyntaxLayer]
    ) throws {
        guard depth <= HighlightConstants.embeddingDepth else { return }
        for found in try parent.embedded(source, in: range, within: budget) {
            guard found.length <= HighlightConstants.textLength(for: found.grammar) else { continue }
            let layer = try used[found.key] ?? known[found.key] ?? SyntaxLayer(grammar: found.grammar, ranges: found.ranges)
            try layer.parse(source, ranges: found.ranges, with: parser, within: budget)
            used[found.key] = layer
            for part in found.ranges {
                let start = Int(part.start_byte) / 2
                let part = NSIntersectionRange(NSRange(location: start, length: Int(part.end_byte) / 2 - start), range)
                guard part.length > 0 else { continue }
                // Inline Markdown keeps the color of its heading. Any other language starts from plain text.
                if found.grammar != .markdownInline { canvas.clear(part) }
                try layer.paint(source, in: part, on: &canvas, within: budget)
            }
            try paintEmbedded(
                in: layer, source, range, on: &canvas, depth: depth + 1, with: parser, within: budget, known: known, used: &used
            )
        }
    }

    private func dropTrees() {
        root = nil
        embedded = []
        parser = nil
        hasColor = false
    }
}
