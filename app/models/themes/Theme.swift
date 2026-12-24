import AppKit

/// Every color follows the appearance it is drawn in: light, dark, and Increase Contrast in each.
struct Theme: Identifiable, Sendable {
    let id: String
    let name: String
    let light: ThemePalette
    let dark: ThemePalette

    let background: NSColor
    let text: NSColor
    let gutterText: NSColor
    let currentLine: NSColor
    let selection: NSColor
    let accent: NSColor

    private let keyword: NSColor
    private let type: NSColor
    private let property: NSColor
    private let number: NSColor
    private let constant: NSColor
    private let string: NSColor

    init(id: String, name: String, light: ThemePalette, dark: ThemePalette) {
        self.id = id
        self.name = name
        self.light = light
        self.dark = dark
        func color(_ component: @escaping @Sendable (ThemePalette) -> Int) -> NSColor {
            NSColor(name: nil) { appearance in
                NSColor(rgb: component(.matching(appearance, light: light, dark: dark)))
            }
        }
        background = color { $0.background }
        text = color { $0.text }
        gutterText = color { $0.comment }
        currentLine = color { $0.currentLine }
        selection = color { $0.selection }
        accent = color { $0.function }
        keyword = color { $0.keyword }
        type = color { $0.type }
        property = color { $0.property }
        number = color { $0.number }
        constant = color { $0.constant }
        string = color { $0.string }
    }

    func color(for kind: TokenKind) -> NSColor {
        switch kind {
        case .variable, .punctuation: text
        case .comment: gutterText
        case .keyword, .tag, .heading: keyword
        case .type, .emphasis: type
        case .function, .link: accent
        case .property, .attribute: property
        case .number: number
        case .constant: constant
        case .string, .code: string
        }
    }

    func font(size: CGFloat) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

extension NSColor {
    /// `rgb` is 0xRRGGBB in sRGB.
    convenience init(rgb: Int) {
        self.init(
            srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1
        )
    }
}
