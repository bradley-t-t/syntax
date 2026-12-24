import Foundation

/// Finds the lines an edit names. A model may get the space around a line wrong, so that is forgiven when nothing else fits.
enum FileEditUtility {
    private struct Line {
        let text: String
        /// Without the line's ending.
        let range: NSRange
    }

    static func apply(_ edit: FileEdit, to text: String, lineEnding: LineEnding) -> Result<AppliedEdit, FileEdit.Failure> {
        let ending = lineEnding.rawValue
        guard edit.search.contains(where: { !$0.allSatisfy(\.isWhitespace) }) else {
            guard text.allSatisfy(\.isWhitespace) else { return .failure(.missing) }
            let new = edit.replacement.joined(separator: ending) + ending
            return .success(AppliedEdit(old: text, new: new, location: 0))
        }
        let source = text as NSString
        let index = LineIndex(text: source)
        let lines = (1...index.lineCount).map { number in
            let range = index.contentRange(ofLine: number, in: source)
            return Line(text: source.substring(with: range), range: range)
        }
        return place(of: edit.search, in: lines).map { found in
            var replacement = edit.replacement
            if let indent = missingIndent(of: edit.search, in: lines[found]) {
                replacement = replacement.map { $0.allSatisfy(\.isWhitespace) ? $0 : indent + $0 }
            }
            // A removal takes a line beside it along, so that undoing it finds the place again.
            var range = found
            if replacement.isEmpty {
                if range.lowerBound > 0 {
                    range = (range.lowerBound - 1)..<range.upperBound
                    replacement = [lines[range.lowerBound].text]
                } else if range.upperBound < lines.count {
                    range = range.lowerBound..<(range.upperBound + 1)
                    replacement = [lines[range.upperBound - 1].text]
                }
            }
            let start = lines[range.lowerBound].range.location
            let old = NSRange(location: start, length: lines[range.upperBound - 1].range.upperBound - start)
            return AppliedEdit(old: source.substring(with: old), new: replacement.joined(separator: ending), location: start)
        }
    }

    /// Where the text an edit put in is now, or nil when it has changed or is there more than once.
    static func location(of applied: AppliedEdit, in text: String) -> Int? {
        let source = text as NSString
        let length = applied.new.utf16.count
        let place = NSRange(location: applied.location, length: length)
        if place.upperBound <= source.length, source.substring(with: place) == applied.new { return place.location }
        let first = source.range(of: applied.new, options: .literal)
        guard first.location != NSNotFound else { return nil }
        let rest = NSRange(location: first.location + 1, length: source.length - first.location - 1)
        return source.range(of: applied.new, options: .literal, range: rest).location == NSNotFound ? first.location : nil
    }

    private static func place(of search: [String], in lines: [Line]) -> Result<Range<Int>, FileEdit.Failure> {
        let ways: [(String) -> String] = [
            { $0 },
            { String($0.reversed().drop(while: \.isWhitespace).reversed()) },
            { $0.trimmingCharacters(in: .whitespaces) },
        ]
        for way in ways {
            let wanted = search.map(way)
            let there = lines.map { way($0.text) }
            guard there.count >= wanted.count else { break }
            let starts = (0...(there.count - wanted.count)).filter { start in
                wanted.indices.allSatisfy { there[start + $0] == wanted[$0] }
            }
            if starts.count > 1 { return .failure(.repeated) }
            if let start = starts.first { return .success(start..<(start + wanted.count)) }
        }
        return .failure(.missing)
    }

    /// The space the file has before each line and the model left out.
    private static func missingIndent(of search: [String], in lines: ArraySlice<Line>) -> String? {
        for (wanted, line) in zip(search, lines) where !wanted.allSatisfy(\.isWhitespace) {
            let given = String(wanted.prefix(while: \.isWhitespace))
            let real = String(line.text.prefix(while: \.isWhitespace))
            return real != given && real.hasSuffix(given) ? String(real.dropLast(given.count)) : nil
        }
        return nil
    }
}
