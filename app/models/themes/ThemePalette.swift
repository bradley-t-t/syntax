import AppKit

/// The colors of one appearance, as 0xRRGGBB in sRGB.
struct ThemePalette: Sendable {
    let background: Int
    let currentLine: Int
    let selection: Int
    let text: Int
    let comment: Int
    let keyword: Int
    let type: Int
    let function: Int
    let property: Int
    let number: Int
    let constant: Int
    let string: Int

    static func matching(_ appearance: NSAppearance) -> ThemePalette {
        switch appearance.bestMatch(from: [
            .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        ]) {
        case .darkAqua: ThemeConstants.dark
        case .accessibilityHighContrastAqua: ThemeConstants.lightHighContrast
        case .accessibilityHighContrastDarkAqua: ThemeConstants.darkHighContrast
        default: ThemeConstants.light
        }
    }
}
