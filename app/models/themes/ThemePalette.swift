import AppKit

/// The colors of one appearance, as 0xRRGGBB in sRGB.
/// Text, comments and tokens keep at least 4.5:1 against `background`, `currentLine` and `selection`; the high contrast palettes keep 7:1 against the first two.
/// Tokens differ in lightness as well as hue, which keeps them apart for red-green color blindness.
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

    static let light = ThemePalette(
        background: 0xFFFFFF, currentLine: 0xF4F5F7, selection: 0xCDE2FF,
        text: 0x1D1D1F, comment: 0x5F636A,
        keyword: 0x8A0079, type: 0x5C1FAA, function: 0x2A57D5,
        property: 0xB93105, number: 0x603700, constant: 0x0B722F, string: 0x005044
    )
    static let dark = ThemePalette(
        background: 0x1C1C1E, currentLine: 0x262629, selection: 0x1D3759,
        text: 0xE8E8ED, comment: 0x9EA1A9,
        keyword: 0xFFABB6, type: 0xB18CF4, function: 0x8FBCFF,
        property: 0xF88C52, number: 0xF0C844, constant: 0x97FCA1, string: 0x2BDAD9
    )
    static let lightHighContrast = ThemePalette(
        background: 0xFFFFFF, currentLine: 0xEDEEF1, selection: 0xB5D3FF,
        text: 0x000000, comment: 0x44474C,
        keyword: 0x99006D, type: 0x610094, function: 0x0042BC,
        property: 0x641300, number: 0x744300, constant: 0x235931, string: 0x00392B
    )
    static let darkHighContrast = ThemePalette(
        background: 0x000000, currentLine: 0x1C1C1F, selection: 0x1E4272,
        text: 0xFFFFFF, comment: 0xABAEB5,
        keyword: 0xFFB8BC, type: 0xD5BBFF, function: 0x7DAFFF,
        property: 0xF99747, number: 0xFBC547, constant: 0xC4FC97, string: 0x2EF7EB
    )

    static func matching(_ appearance: NSAppearance) -> ThemePalette {
        switch appearance.bestMatch(from: [
            .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        ]) {
        case .darkAqua: .dark
        case .accessibilityHighContrastAqua: .lightHighContrast
        case .accessibilityHighContrastDarkAqua: .darkHighContrast
        default: .light
        }
    }
}
