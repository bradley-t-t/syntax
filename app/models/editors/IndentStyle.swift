import Foundation

struct IndentStyle: Sendable, Equatable {
    /// How many columns a tab character spans on screen.
    static let tabWidth = 4
    private static let sampleLength = 100_000

    let usesTabs: Bool
    let width: Int

    var unit: String { usesTabs ? "\t" : String(repeating: " ", count: width) }

    /// Reads the start of the text, and falls back to what is usual for the language.
    static func detect(in text: NSString, language: LanguageID) -> IndentStyle {
        let sample = text.substring(to: min(text.length, sampleLength))
        var tabLines = 0
        var spaceLines = 0
        var steps: [Int: Int] = [:]
        var previous = 0
        for line in sample.utf8.split(separator: 0x0A) {
            let spaces = line.prefix { $0 == 0x20 }.count
            guard let first = line.dropFirst(spaces).first, first != 0x0D else { continue }
            if first == 0x09, spaces == 0 {
                tabLines += 1
                continue
            }
            if spaces > 0 { spaceLines += 1 }
            let step = spaces - previous
            if [2, 3, 4, 8].contains(step) { steps[step, default: 0] += 1 }
            previous = spaces
        }
        if tabLines > spaceLines, !language.usesSpacesOnly {
            return IndentStyle(usesTabs: true, width: tabWidth)
        }
        let common = steps.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key
        return IndentStyle(usesTabs: false, width: common ?? usualWidth(for: language))
    }

    private static func usualWidth(for language: LanguageID) -> Int {
        switch language {
        case .javascript, .typescript, .tsx, .html, .css, .json, .yaml, .xml, .markdown: 2
        case .plainText, .swift, .python, .shell, .sql, .toml: 4
        }
    }
}
