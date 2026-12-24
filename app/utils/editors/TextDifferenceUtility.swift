import Foundation

extension NSString {
    /// UTF-16 units, never ending inside a surrogate pair or a CRLF.
    func commonPrefixLength(with other: NSString) -> Int {
        let limit = min(length, other.length)
        var count = 0
        while count < limit, character(at: count) == other.character(at: count) { count += 1 }
        return wholeCharacterBoundary(before: count, in: other)
    }

    func commonSuffixLength(with other: NSString, after prefix: Int) -> Int {
        let limit = min(length, other.length) - prefix
        var count = 0
        while count < limit, character(at: length - count - 1) == other.character(at: other.length - count - 1) { count += 1 }
        while count > 0, splitsCharacter(at: length - count) || other.splitsCharacter(at: other.length - count) { count -= 1 }
        return count
    }

    private func wholeCharacterBoundary(before index: Int, in other: NSString) -> Int {
        var index = index
        while index > 0, splitsCharacter(at: index) || other.splitsCharacter(at: index) { index -= 1 }
        return index
    }

    private func splitsCharacter(at index: Int) -> Bool {
        guard index > 0, index < length else { return false }
        let before = character(at: index - 1)
        let after = character(at: index)
        return UTF16.isLeadSurrogate(before) && UTF16.isTrailSurrogate(after) || before == 0x0D && after == 0x0A
    }
}
