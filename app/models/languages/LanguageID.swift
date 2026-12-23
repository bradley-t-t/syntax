enum LanguageID: String, CaseIterable, Sendable {
    case plainText, swift, javascript, typescript, tsx, python, html, css, json, yaml, markdown, shell, sql, toml, xml

    static func detect(fileName: String, firstLine: String) -> LanguageID {
        .plainText
    }

    var displayName: String {
        switch self {
        case .plainText: "Plain Text"
        case .swift: "Swift"
        case .javascript: "JavaScript"
        case .typescript: "TypeScript"
        case .tsx: "TSX"
        case .python: "Python"
        case .html: "HTML"
        case .css: "CSS"
        case .json: "JSON"
        case .yaml: "YAML"
        case .markdown: "Markdown"
        case .shell: "Shell"
        case .sql: "SQL"
        case .toml: "TOML"
        case .xml: "XML"
        }
    }

    var usesSpacesOnly: Bool {
        self == .yaml
    }
}
