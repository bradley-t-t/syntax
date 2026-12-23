import Foundation

/// A file's path from the root, prepared for matching. Offsets count UTF-16 units of `text`.
struct IndexedFile: Sendable {
    let path: String
    /// The path with accents composed, the way a keyboard types them.
    let text: String
    let nameStart: Int
    let units: [UInt16]
    /// What a match at each unit is worth: high where a word starts.
    let bonuses: [Int32]
    /// One bit per group of letters present, to rule most files out without reading them.
    let letters: UInt64

    init(path: String) {
        self.path = path
        text = path.precomposedStringWithCanonicalMapping
        let original = Array(text.utf16)
        units = original.map(Self.folded)
        letters = Self.letters(in: units)
        nameStart = (original.lastIndex(of: UInt16(ascii: "/")) ?? -1) + 1
        var bonuses: [Int32] = []
        bonuses.reserveCapacity(original.count)
        for (position, unit) in original.enumerated() {
            if position == nameStart {
                bonuses.append(18)
            } else if position == 0 || Self.isSeparator(original[position - 1]) {
                bonuses.append(14)
            } else if Self.isCapital(unit), !Self.isCapital(original[position - 1]) {
                bonuses.append(12)
            } else {
                bonuses.append(0)
            }
        }
        self.bonuses = bonuses
    }

    /// The letter in lowercase without its accent.
    static func folded(_ unit: UInt16) -> UInt16 {
        if unit < 128 { return isCapital(unit) ? unit + 32 : unit }
        guard let scalar = Unicode.Scalar(unit) else { return unit }
        let plain = String(scalar).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).utf16
        return plain.count == 1 ? plain.first! : unit
    }

    static func letters(in units: [UInt16]) -> UInt64 {
        units.reduce(0) { $0 | 1 << UInt64($1 & 63) }
    }

    private static func isCapital(_ unit: UInt16) -> Bool {
        unit >= UInt16(ascii: "A") && unit <= UInt16(ascii: "Z")
    }

    private static func isSeparator(_ unit: UInt16) -> Bool {
        switch unit {
        case UInt16(ascii: "/"), UInt16(ascii: "_"), UInt16(ascii: "-"), UInt16(ascii: "."), UInt16(ascii: " "): true
        default: false
        }
    }
}

private extension UInt16 {
    init(ascii scalar: Unicode.Scalar) {
        self = UInt16(UInt8(ascii: scalar))
    }
}
