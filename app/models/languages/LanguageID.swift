import Foundation

enum LanguageID: String, CaseIterable, Sendable {
    case plainText, swift, javascript, typescript, tsx, python, html, css, json, yaml, markdown, shell, sql, toml, xml

    /// Goes by the whole name, then the extension, then the first line. Never by the system's type identifiers,
    /// which take `.ts` for video.
    static func detect(fileName: String, firstLine: String) -> LanguageID {
        let name = fileName.lowercased()
        if let language = byName[name] { return language }
        if name.hasPrefix(".env.") { return .shell }
        if let language = byExtension[(name as NSString).pathExtension] { return language }
        if name.contains(".env.") { return .shell }
        return detect(firstLine: firstLine)
    }

    private static let byName = table([
        .shell: """
            makefile gnumakefile .env .envrc .profile .zshrc .zshenv .zprofile .zlogin .zlogout \
            .bashrc .bash_profile .bash_login .bash_logout .bash_aliases .kshrc
            """,
        .json: ".babelrc .eslintrc .swcrc .swift-format composer.lock flake.lock package.resolved pipfile.lock",
        .toml: "cargo.lock poetry.lock uv.lock pipfile",
        .yaml: ".clang-format .clang-tidy .clangd .prettierrc",
    ])

    private static let byExtension = table([
        .plainText: "txt text log",
        .swift: "swift swiftinterface",
        .javascript: "js jsx mjs cjs",
        .typescript: "ts mts cts",
        .tsx: "tsx",
        .python: "py pyi pyw",
        .html: "html htm xhtml",
        .css: "css",
        .json: "json jsonc jsonl ndjson geojson webmanifest ipynb",
        .yaml: "yaml yml",
        .markdown: "md markdown mdown mkd mdx",
        .shell: "sh bash zsh ksh command mk env",
        .sql: "sql ddl dml psql pgsql mysql",
        .toml: "toml",
        .xml: """
            xml xsd xsl xslt svg plist rss atom xib storyboard entitlements xcscheme xcworkspacedata \
            csproj vcxproj resx gpx kml wsdl
            """,
    ])

    private static func table(_ names: [LanguageID: String]) -> [String: LanguageID] {
        Dictionary(uniqueKeysWithValues: names.flatMap { language, names in
            names.split(separator: " ").map { (String($0), language) }
        })
    }

    private static func detect(firstLine: String) -> LanguageID {
        let line = firstLine.trimmingPrefix("\u{FEFF}").lowercased()
        if line.hasPrefix("#!") { return detect(shebang: line.dropFirst(2)) }
        if line.hasPrefix("#compdef") || line.hasPrefix("#autoload") { return .shell }
        if line.hasPrefix("<!doctype html") || line.hasPrefix("<html") { return .html }
        if line.hasPrefix("<?xml") { return .xml }
        return .plainText
    }

    /// Reads past `env` with its options and settings to the interpreter, and past a version such as `python3.12`.
    private static func detect(shebang: Substring) -> LanguageID {
        let program = shebang.split(whereSeparator: \.isWhitespace)
            .filter { !$0.hasPrefix("-") && !$0.contains("=") }
            .map { (String($0) as NSString).lastPathComponent }
            .first { $0 != "env" } ?? ""
        return switch program.prefix(while: { $0.isLetter || $0 == "-" }) {
        case "sh", "bash", "zsh", "ksh", "dash": .shell
        case "python", "pypy": .python
        case "node", "nodejs", "bun": .javascript
        case "deno", "ts-node", "tsx": .typescript
        case "swift": .swift
        default: .plainText
        }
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
