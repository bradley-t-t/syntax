import Foundation

/// Finds typed letters, in order, in a file's path. A match in the file name always beats one that
/// needs the folders; within each, word starts and runs of letters beat scattered ones.
struct FuzzyMatchUtility {
    private static let none = Int32.min / 2
    private static let run: Int32 = 16
    private static let gap: Int32 = 1
    private static let inName: Int32 = 1_000_000

    private let pattern: [UInt16]
    private let letters: UInt64
    /// Best score with a letter matched exactly here, one row per typed letter.
    private var matched: [Int32] = []
    /// Best score with a letter matched here or earlier.
    private var reached: [Int32] = []

    init(pattern: String) {
        self.pattern = pattern.precomposedStringWithCanonicalMapping.utf16.map(IndexedFile.folded)
        letters = IndexedFile.letters(in: self.pattern)
    }

    mutating func score(_ file: IndexedFile) -> Int32? {
        guard !pattern.isEmpty, letters & file.letters == letters else { return nil }
        if let start = firstMatch(in: file.units, from: file.nameStart) {
            return Self.inName + fill(file, from: start).score
        }
        guard let start = firstMatch(in: file.units, from: 0) else { return nil }
        return fill(file, from: start).score
    }

    /// Where the letters of the best match are.
    mutating func offsets(in file: IndexedFile) -> [Int] {
        guard !pattern.isEmpty,
              let start = firstMatch(in: file.units, from: file.nameStart) ?? firstMatch(in: file.units, from: 0)
        else { return [] }
        let width = file.units.count - start
        var column = fill(file, from: start).column
        var offsets = [start + column]
        for row in stride(from: pattern.count - 1, to: 0, by: -1) {
            let before = (row - 1) * width + column - 1
            let runs = matched[before] + max(file.bonuses[start + column], Self.run)
            column -= 1
            if matched[before] == Self.none || runs != matched[row * width + column + 1] {
                while reached[(row - 1) * width + column] != matched[(row - 1) * width + column] { column -= 1 }
            }
            offsets.append(start + column)
        }
        return offsets.reversed()
    }

    /// The place of the first typed letter when all of them follow in order.
    private func firstMatch(in units: [UInt16], from start: Int) -> Int? {
        var first: Int?
        var row = 0
        for position in start..<units.count where units[position] == pattern[row] {
            if first == nil { first = position }
            row += 1
            if row == pattern.count { return first }
        }
        return nil
    }

    private mutating func fill(_ file: IndexedFile, from start: Int) -> (score: Int32, column: Int) {
        let width = file.units.count - start
        let size = width * pattern.count
        if matched.count < size {
            matched = Array(repeating: 0, count: size)
            reached = matched
        }
        return matched.withUnsafeMutableBufferPointer { matched in
            reached.withUnsafeMutableBufferPointer { reached in
                file.units.withUnsafeBufferPointer { units in
                    file.bonuses.withUnsafeBufferPointer { bonuses in
                        var best = (score: Self.none, column: 0)
                        for row in 0..<pattern.count {
                            let letter = pattern[row]
                            let isLast = row == pattern.count - 1
                            var soFar = Self.none
                            for column in 0..<width {
                                var score = Self.none
                                if units[start + column] == letter {
                                    let bonus = bonuses[start + column]
                                    if row == 0 {
                                        score = bonus
                                    } else if column > 0 {
                                        let before = (row - 1) * width + column - 1
                                        let runs = matched[before] == Self.none ? Self.none : matched[before] + max(bonus, Self.run)
                                        let jumps = reached[before] == Self.none ? Self.none : reached[before] + bonus
                                        score = max(runs, jumps)
                                    }
                                }
                                soFar = max(score, soFar == Self.none ? Self.none : soFar - Self.gap)
                                matched[row * width + column] = score
                                reached[row * width + column] = soFar
                                if isLast, score > best.score { best = (score, column) }
                            }
                        }
                        return best
                    }
                }
            }
        }
    }
}
