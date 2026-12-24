import Foundation
import Grammars

/// The highlighter's own copy of the text, in the UTF-16 units that both ranges and the parser count in.
struct SourceText {
    private var units: [UInt16]

    private static let newline: UInt16 = 0x0A

    init(_ text: String) {
        units = Array(text.utf16)
    }

    var length: Int { units.count }

    /// Replaces the edited text and returns the same edit in the parser's terms.
    mutating func apply(_ edit: TextEdit) -> TSInputEdit {
        let start = edit.range.location
        let startPoint = point(at: start, from: 0, at: TSPoint(row: 0, column: 0))
        let oldEnd = NSMaxRange(edit.range)
        let oldEndPoint = point(at: oldEnd, from: start, at: startPoint)
        units.replaceSubrange(start..<oldEnd, with: edit.replacement.utf16)
        let newEnd = start + edit.replacement.utf16.count
        return TSInputEdit(
            start_byte: UInt32(start * 2), old_end_byte: UInt32(oldEnd * 2), new_end_byte: UInt32(newEnd * 2),
            start_point: startPoint, old_end_point: oldEndPoint,
            new_end_point: point(at: newEnd, from: start, at: startPoint)
        )
    }

    func withUnits<Result>(_ body: (UnsafeBufferPointer<UInt16>) throws -> Result) rethrows -> Result {
        try units.withUnsafeBufferPointer(body)
    }

    func string(in range: NSRange) -> String? {
        guard range.location >= 0, NSMaxRange(range) <= units.count else { return nil }
        return String(decoding: units[range.location..<NSMaxRange(range)], as: UTF16.self)
    }

    /// The parts of `range` on lines short enough to color.
    func colorableRanges(in range: NSRange) -> [NSRange] {
        var parts: [NSRange] = []
        var position = range.location
        let limit = HighlightConstants.lineLength
        units.withUnsafeBufferPointer { units in
            while position < NSMaxRange(range) {
                var lineStart = position
                while lineStart > 0, units[lineStart - 1] != Self.newline, position - lineStart <= limit { lineStart -= 1 }
                var lineEnd = position
                while lineEnd < units.count, units[lineEnd] != Self.newline { lineEnd += 1 }
                let next = min(lineEnd + 1, NSMaxRange(range))
                if lineEnd - lineStart <= limit {
                    if let last = parts.last, NSMaxRange(last) == position {
                        parts[parts.count - 1].length = next - last.location
                    } else {
                        parts.append(NSRange(position..<next))
                    }
                }
                position = next
            }
        }
        return parts
    }

    private func point(at offset: Int, from known: Int, at knownPoint: TSPoint) -> TSPoint {
        units.withUnsafeBufferPointer { units in
            var row = Int(knownPoint.row)
            var lineStart = known - Int(knownPoint.column) / 2
            var index = known
            while index < offset {
                if units[index] == Self.newline {
                    row += 1
                    lineStart = index + 1
                }
                index += 1
            }
            return TSPoint(row: UInt32(row), column: UInt32((offset - lineStart) * 2))
        }
    }
}
