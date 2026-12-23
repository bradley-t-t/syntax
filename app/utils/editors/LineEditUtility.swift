import Foundation

/// Each edit takes the lines it covers as ranges without their line endings, and returns replacements in order.
enum LineEditUtility {
    static func indent(_ lines: [NSRange], in text: NSString, style: IndentStyle) -> [TextReplacement] {
        filled(lines, in: text).map {
            TextReplacement(range: NSRange(location: $0.location, length: 0), text: style.unit)
        }
    }

    static func outdent(_ lines: [NSRange], in text: NSString, style: IndentStyle) -> [TextReplacement] {
        lines.compactMap { line in
            guard line.length > 0 else { return nil }
            var length = 0
            if text.character(at: line.location) == tab {
                length = 1
            } else {
                while length < min(style.width, line.length), text.character(at: line.location + length) == space { length += 1 }
            }
            guard length > 0 else { return nil }
            return TextReplacement(range: NSRange(location: line.location, length: length), text: "")
        }
    }

    static func toggleComment(_ lines: [NSRange], in text: NSString, style: CommentStyle) -> [TextReplacement] {
        let filled = filled(lines, in: text)
        let lines = filled.isEmpty ? Array(lines.prefix(1)) : filled
        switch style {
        case .line(let marker): return toggleLineComment(lines, in: text, marker: marker)
        case .block(let open, let close): return toggleBlockComment(lines, in: text, open: open, close: close)
        }
    }

    static func indentLength(of line: NSRange, in text: NSString) -> Int {
        var length = 0
        while length < line.length, isBlank(text.character(at: line.location + length)) { length += 1 }
        return length
    }

    private static let tab: unichar = 0x09
    private static let space: unichar = 0x20

    private static func isBlank(_ character: unichar) -> Bool {
        character == space || character == tab
    }

    private static func filled(_ lines: [NSRange], in text: NSString) -> [NSRange] {
        lines.filter { indentLength(of: $0, in: text) < $0.length }
    }

    private static func toggleLineComment(_ lines: [NSRange], in text: NSString, marker: String) -> [TextReplacement] {
        let indents = lines.map { indentLength(of: $0, in: text) }
        let markerLength = marker.utf16.count
        let commented = zip(lines, indents).allSatisfy { line, indent in
            has(marker, at: line.location + indent, before: line.upperBound, in: text)
        }
        if commented {
            return zip(lines, indents).map { line, indent in
                let start = line.location + indent
                let end = start + markerLength
                let hasSpace = end < line.upperBound && text.character(at: end) == space
                return TextReplacement(range: NSRange(location: start, length: markerLength + (hasSpace ? 1 : 0)), text: "")
            }
        }
        let column = indents.min() ?? 0
        return lines.map { TextReplacement(range: NSRange(location: $0.location + column, length: 0), text: marker + " ") }
    }

    private static func toggleBlockComment(_ lines: [NSRange], in text: NSString, open: String, close: String) -> [TextReplacement] {
        guard let first = lines.first, let last = lines.last else { return [] }
        let start = first.location + indentLength(of: first, in: text)
        var end = last.upperBound
        while end > start, isBlank(text.character(at: end - 1)) { end -= 1 }
        let openLength = open.utf16.count
        let closeLength = close.utf16.count

        if end - start >= openLength + closeLength,
           has(open, at: start, before: end, in: text),
           has(close, at: end - closeLength, before: end, in: text) {
            var opening = NSRange(location: start, length: openLength)
            var closing = NSRange(location: end - closeLength, length: closeLength)
            if opening.upperBound < closing.location, text.character(at: opening.upperBound) == space { opening.length += 1 }
            if closing.location > opening.upperBound, text.character(at: closing.location - 1) == space {
                closing = NSRange(location: closing.location - 1, length: closeLength + 1)
            }
            return [TextReplacement(range: opening, text: ""), TextReplacement(range: closing, text: "")]
        }
        return [
            TextReplacement(range: NSRange(location: start, length: 0), text: open + " "),
            TextReplacement(range: NSRange(location: end, length: 0), text: " " + close, keepsCursorBefore: true),
        ]
    }

    private static func has(_ marker: String, at location: Int, before end: Int, in text: NSString) -> Bool {
        let length = marker.utf16.count
        return location + length <= end && text.substring(with: NSRange(location: location, length: length)) == marker
    }
}
