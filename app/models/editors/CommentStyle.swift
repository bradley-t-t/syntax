enum CommentStyle: Sendable {
    case line(String)
    case block(open: String, close: String)

    init?(language: LanguageID) {
        switch language {
        case .swift, .javascript, .typescript, .tsx: self = .line("//")
        case .python, .yaml, .shell, .toml: self = .line("#")
        case .sql: self = .line("--")
        case .css: self = .block(open: "/*", close: "*/")
        case .html, .xml, .markdown: self = .block(open: "<!--", close: "-->")
        case .plainText, .json: return nil
        }
    }
}
