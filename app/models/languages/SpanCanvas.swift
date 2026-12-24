import Foundation

/// Collects overlapping colors for one range and gives back spans that never overlap.
struct SpanCanvas {
    private struct Stroke {
        let start: UInt32
        let end: UInt32
        let order: UInt32
        let kind: TokenKind?
    }

    private let range: NSRange
    private var kinds: [TokenKind?]
    private var strokes: [Stroke] = []

    init(range: NSRange) {
        self.range = range
        kinds = Array(repeating: nil, count: range.length)
    }

    mutating func add(_ effect: TokenKindConstants.Effect, from start: UInt32, to end: UInt32, patternIndex: Int) {
        guard end > start, end > range.location, start < NSMaxRange(range) else { return }
        switch effect {
        case .color(let kind): strokes.append(Stroke(start: start, end: end, order: UInt32(patternIndex), kind: kind))
        case .plain: strokes.append(Stroke(start: start, end: end, order: UInt32(patternIndex), kind: nil))
        case .none: break
        }
    }

    /// Paints what was added since the last call. An inner node covers the node around it, and on the
    /// same text the later pattern of the query wins.
    mutating func flush() {
        strokes.sort {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end > $1.end }
            return $0.order < $1.order
        }
        // Nodes nest, so the last one opened is on top until it ends, and each unit is painted once.
        var open: [Stroke] = []
        var position = range.location
        func paint(to end: Int, _ kinds: inout [TokenKind?]) {
            let end = min(end, NSMaxRange(range))
            guard end > position else { return }
            if let top = open.last {
                for index in (position - range.location)..<(end - range.location) { kinds[index] = top.kind }
            }
            position = end
        }
        for stroke in strokes {
            while let top = open.last, top.end <= stroke.start {
                paint(to: Int(top.end), &kinds)
                open.removeLast()
            }
            paint(to: Int(stroke.start), &kinds)
            open.append(stroke)
        }
        while let top = open.last {
            paint(to: Int(top.end), &kinds)
            open.removeLast()
        }
        strokes.removeAll(keepingCapacity: true)
    }

    mutating func clear(_ target: NSRange) {
        let part = NSIntersectionRange(target, range)
        for index in 0..<part.length { kinds[part.location - range.location + index] = nil }
    }

    var spans: [TokenSpan] {
        var spans: [TokenSpan] = []
        var start = 0
        while start < kinds.count {
            var end = start + 1
            while end < kinds.count, kinds[end] == kinds[start] { end += 1 }
            if let kind = kinds[start] {
                spans.append(TokenSpan(kind: kind, range: NSRange(location: range.location + start, length: end - start)))
            }
            start = end
        }
        return spans
    }
}
