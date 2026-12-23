import Foundation

/// Where each line starts, in UTF-16 units. Lines count from 1 and end at a line feed, so LF and CRLF count alike.
struct LineIndex: Sendable {
    static let longLineLimit = 20_000

    private var starts: [Int]
    private(set) var length: Int
    private(set) var longLineCount = 0

    var lineCount: Int { starts.count }

    init(text: NSString) {
        length = text.length
        starts = [0] + Self.lineStarts(in: text, range: NSRange(location: 0, length: text.length))
        longLineCount = longLines(1...starts.count)
    }

    /// `range` is what was replaced, in the old text. `text` is the whole text after the edit.
    mutating func replace(_ range: NSRange, withLength newLength: Int, in text: NSString) {
        let first = line(at: range.location)
        let last = line(at: range.upperBound)
        let delta = newLength - range.length
        let inserted = Self.lineStarts(in: text, range: NSRange(location: range.location, length: newLength))
        longLineCount -= longLines(first...last)

        starts.withUnsafeMutableBufferPointer { starts in
            for index in last..<starts.count { starts[index] += delta }
        }
        starts.replaceSubrange(first..<last, with: inserted)
        length += delta
        longLineCount += longLines(first...(first + inserted.count))
    }

    func line(at offset: Int) -> Int {
        var low = 0
        var high = starts.count
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= offset { low = middle } else { high = middle }
        }
        return low + 1
    }

    func start(ofLine line: Int) -> Int {
        starts[line - 1]
    }

    /// Includes the line's own ending.
    func range(ofLine line: Int) -> NSRange {
        let end = line < starts.count ? starts[line] : length
        return NSRange(location: starts[line - 1], length: end - starts[line - 1])
    }

    /// Leaves out the line's own ending.
    func contentRange(ofLine line: Int, in text: NSString) -> NSRange {
        var range = range(ofLine: line)
        if range.length > 0, text.character(at: range.upperBound - 1) == 0x0A {
            range.length -= 1
            if range.length > 0, text.character(at: range.upperBound - 1) == 0x0D { range.length -= 1 }
        }
        return range
    }

    func lines(in range: NSRange) -> ClosedRange<Int> {
        line(at: range.location)...line(at: range.upperBound)
    }

    private func longLines(_ lines: ClosedRange<Int>) -> Int {
        lines.count { range(ofLine: $0).length > Self.longLineLimit }
    }

    private static func lineStarts(in text: NSString, range: NSRange) -> [Int] {
        var found: [Int] = []
        let chunk = min(range.length, 65_536)
        withUnsafeTemporaryAllocation(of: unichar.self, capacity: max(chunk, 1)) { buffer in
            var location = range.location
            while location < range.upperBound {
                let count = min(chunk, range.upperBound - location)
                text.getCharacters(buffer.baseAddress!, range: NSRange(location: location, length: count))
                for index in 0..<count where buffer[index] == 0x0A { found.append(location + index + 1) }
                location += count
            }
        }
        return found
    }
}
