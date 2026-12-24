/// The themes to choose from, first the app's own. The rest take their hues from the color schemes they are named for, with the
/// lightness moved until every one keeps the contrast that `ThemeConstants` asks for.
enum ThemeListConstants {
    static let themes = [
        Theme(id: "syntax", name: "Syntax", light: ThemeConstants.light, dark: ThemeConstants.dark),
        Theme(
            id: "github", name: "GitHub",
            light: ThemePalette(
                background: 0xFFFFFF, currentLine: 0xF6F8FA, selection: 0xCCE4FF,
                text: 0x1F2328, comment: 0x59636E,
                keyword: 0xC2202B, type: 0x953800, function: 0x763FDC,
                property: 0x0550AE, number: 0x0550AE, constant: 0x116329, string: 0x0A3069
            ),
            dark: ThemePalette(
                background: 0x0D1117, currentLine: 0x161B22, selection: 0x1D3B63,
                text: 0xE6EDF3, comment: 0x9FA5AD,
                keyword: 0xFF8077, type: 0xFFA657, function: 0xD2A8FF,
                property: 0x79C0FF, number: 0x79C0FF, constant: 0x7EE787, string: 0xA5D6FF
            )
        ),
        Theme(
            id: "catppuccin", name: "Catppuccin",
            light: ThemePalette(
                background: 0xEFF1F5, currentLine: 0xE6E9EF, selection: 0xDADDE5,
                text: 0x4C4F69, comment: 0x5D6073,
                keyword: 0x7D26ED, type: 0x875612, function: 0x0A53E3,
                property: 0x116A6F, number: 0xA73E01, constant: 0xC10E34, string: 0x2C6E1D
            ),
            dark: ThemePalette(
                background: 0x1E1E2E, currentLine: 0x28283D, selection: 0x333446,
                text: 0xCDD6F4, comment: 0x999FB6,
                keyword: 0xCBA6F7, type: 0xF9E2AF, function: 0x89B4FA,
                property: 0x94E2D5, number: 0xFAB387, constant: 0xF38BA8, string: 0xA6E3A1
            )
        ),
        Theme(
            id: "gruvbox", name: "Gruvbox",
            light: ThemePalette(
                background: 0xFBF1C7, currentLine: 0xF2E5BC, selection: 0xEDDFB3,
                text: 0x3C3836, comment: 0x6B6056,
                keyword: 0x9D0006, type: 0x87580F, function: 0x69650C,
                property: 0x076678, number: 0x8F3F71, constant: 0xAF3A03, string: 0x3A6C4D
            ),
            dark: ThemePalette(
                background: 0x282828, currentLine: 0x32302F, selection: 0x403C39,
                text: 0xEBDBB2, comment: 0xB4A794,
                keyword: 0xFC8678, type: 0xFABD2F, function: 0xB8BB26,
                property: 0x90AFA3, number: 0xD895A7, constant: 0xFE8828, string: 0x8EC07C
            )
        ),
        Theme(
            id: "solarized", name: "Solarized",
            light: ThemePalette(
                background: 0xFDF6E3, currentLine: 0xEEE8D5, selection: 0xE7EADB,
                text: 0x566B72, comment: 0x586B72,
                keyword: 0x5F6E00, type: 0x826200, function: 0x1D6CA2,
                property: 0x585EBC, number: 0xBE2A72, constant: 0xB44214, string: 0x1E726C
            ),
            dark: ThemePalette(
                background: 0x002B36, currentLine: 0x073642, selection: 0x0D3E4C,
                text: 0x97A5A5, comment: 0x98A6A8,
                keyword: 0x97AD00, type: 0xCF9C00, function: 0x5BAAE1,
                property: 0x9B9FD7, number: 0xE485B3, constant: 0xEE885E, string: 0x2FB5AB
            )
        ),
        Theme(
            id: "nord", name: "Nord",
            light: ThemePalette(
                background: 0xECEFF4, currentLine: 0xE5E9F0, selection: 0xD8E1EC,
                text: 0x2E3440, comment: 0x57637B,
                keyword: 0x476489, type: 0x2E6C6B, function: 0x326883,
                property: 0x81547C, number: 0x835378, constant: 0x9B4B37, string: 0x4F6A39
            ),
            dark: ThemePalette(
                background: 0x2E3440, currentLine: 0x3B4252, selection: 0x3C475B,
                text: 0xD8DEE9, comment: 0xAFB6C5,
                keyword: 0xA0B8D0, type: 0x92BEBD, function: 0x88C0D0,
                property: 0xD8B4D2, number: 0xC8ADC3, constant: 0xDEAA9A, string: 0xA3BE8C
            )
        ),
        Theme(
            id: "rosePine", name: "Rosé Pine",
            light: ThemePalette(
                background: 0xFAF4ED, currentLine: 0xF4EDE8, selection: 0xEAE4E1,
                text: 0x575279, comment: 0x66627D,
                keyword: 0x286983, type: 0x3F6C74, function: 0xB33D37,
                property: 0x735B8D, number: 0x90590F, constant: 0x9D4C63, string: 0x865D15
            ),
            dark: ThemePalette(
                background: 0x191724, currentLine: 0x21202E, selection: 0x302E40,
                text: 0xE0DEF4, comment: 0x9895B1,
                keyword: 0x51A2C3, type: 0x9CCFD8, function: 0xEBBCBA,
                property: 0xC4A7E7, number: 0xF6C177, constant: 0xEB7194, string: 0xF6C177
            )
        ),
        Theme(
            id: "tokyoNight", name: "Tokyo Night",
            light: ThemePalette(
                background: 0xE1E2E7, currentLine: 0xD8DAE3, selection: 0xC8CEE5,
                text: 0x3053A5, comment: 0x46558B,
                keyword: 0x6F13E8, type: 0x005E7D, function: 0x1254AE,
                property: 0x305F58, number: 0x884700, constant: 0xAE0838, string: 0x475F2E
            ),
            dark: ThemePalette(
                background: 0x1A1B26, currentLine: 0x24283B, selection: 0x29355A,
                text: 0xC0CAF5, comment: 0x979FC3,
                keyword: 0xBB9AF7, type: 0x2AC3DE, function: 0x7AA2F7,
                property: 0x73DACA, number: 0xFF9E64, constant: 0xF77890, string: 0x9ECE6A
            )
        ),
        Theme(
            id: "dracula", name: "Dracula",
            light: ThemePalette(
                background: 0xFFFBEB, currentLine: 0xF3EFDD, selection: 0xE4E0ED,
                text: 0x1F1F1F, comment: 0x696349,
                keyword: 0xA3144D, type: 0x036A96, function: 0x14710A,
                property: 0x644AC9, number: 0x644AC9, constant: 0x9E4B13, string: 0x756113
            ),
            dark: ThemePalette(
                background: 0x282A36, currentLine: 0x313341, selection: 0x3C3E4F,
                text: 0xF8F8F2, comment: 0xA4AED0,
                keyword: 0xFF81C9, type: 0x8BE9FD, function: 0x50FA7B,
                property: 0xFFB86C, number: 0xC098F9, constant: 0xC098F9, string: 0xF1FA8C
            )
        ),
    ]
}
