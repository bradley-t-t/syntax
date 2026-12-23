import AppKit

/// Every color follows the appearance it is drawn in: light, dark, and Increase Contrast in each.
struct Theme: Sendable {
    static let standard = Theme()

    let background = Self.dynamicColor { $0.background }
    let text = Self.dynamicColor { $0.text }
    let gutterText = Self.dynamicColor { $0.comment }
    let currentLine = Self.dynamicColor { $0.currentLine }
    let selection = Self.dynamicColor { $0.selection }

    private let keyword = Self.dynamicColor { $0.keyword }
    private let type = Self.dynamicColor { $0.type }
    private let function = Self.dynamicColor { $0.function }
    private let property = Self.dynamicColor { $0.property }
    private let number = Self.dynamicColor { $0.number }
    private let constant = Self.dynamicColor { $0.constant }
    private let string = Self.dynamicColor { $0.string }

    func color(for kind: TokenKind) -> NSColor {
        switch kind {
        case .variable, .punctuation: text
        case .comment: gutterText
        case .keyword, .tag, .heading: keyword
        case .type, .emphasis: type
        case .function, .link: function
        case .property, .attribute: property
        case .number: number
        case .constant: constant
        case .string, .code: string
        }
    }

    func font(size: CGFloat) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    private static func dynamicColor(_ component: @escaping @Sendable (ThemePalette) -> Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = component(.matching(appearance))
            return NSColor(
                srgbRed: CGFloat(value >> 16 & 0xFF) / 255,
                green: CGFloat(value >> 8 & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}
