import AppKit

struct Theme: Sendable {
    static let standard = Theme()

    var background: NSColor { .textBackgroundColor }
    var text: NSColor { .textColor }
    var gutterText: NSColor { .secondaryLabelColor }
    var currentLine: NSColor { .quaternarySystemFill }
    var selection: NSColor { .selectedTextBackgroundColor }

    func color(for kind: TokenKind) -> NSColor {
        text
    }

    func font(size: CGFloat) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}
