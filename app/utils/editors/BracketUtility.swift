import Foundation

enum BracketUtility {
    private static let reach = 50_000
    private static let pairs: [(open: unichar, close: unichar)] = [(0x28, 0x29), (0x5B, 0x5D), (0x7B, 0x7D)]

    /// The bracket touching the cursor and its partner, or nothing when there is no pair within reach.
    static func pair(around cursor: Int, in text: NSString) -> [NSRange] {
        for location in [cursor - 1, cursor] where location >= 0 && location < text.length {
            let character = text.character(at: location)
            for pair in pairs where character == pair.open || character == pair.close {
                guard let match = partner(of: location, pair: pair, forward: character == pair.open, in: text) else { return [] }
                return [NSRange(location: location, length: 1), NSRange(location: match, length: 1)]
            }
        }
        return []
    }

    private static func partner(of location: Int, pair: (open: unichar, close: unichar), forward: Bool, in text: NSString) -> Int? {
        let start = forward ? location : max(0, location - reach)
        let end = forward ? min(text.length, location + reach) : location + 1
        return withUnsafeTemporaryAllocation(of: unichar.self, capacity: end - start) { buffer in
            text.getCharacters(buffer.baseAddress!, range: NSRange(location: start, length: end - start))
            var depth = 0
            var index = location - start
            while buffer.indices.contains(index) {
                if buffer[index] == pair.open { depth += forward ? 1 : -1 }
                if buffer[index] == pair.close { depth += forward ? -1 : 1 }
                if depth == 0 { return start + index }
                index += forward ? 1 : -1
            }
            return nil
        }
    }
}
