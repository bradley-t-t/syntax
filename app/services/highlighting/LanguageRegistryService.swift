import Foundation
import Grammars
import Synchronization

/// Loads each grammar's queries on first use and keeps them for the life of the app.
final class LanguageRegistryService: Sendable {
    static let shared = LanguageRegistryService()

    struct Configuration: Sendable {
        let highlights: SyntaxQueryService
        let injections: SyntaxQueryService?
        /// What each capture of `highlights` does, by its index.
        let effects: [TokenKindConstants.Effect]
    }

    enum Failure: Error {
        case noQuery(Grammar)
    }

    private let loaded = Mutex<[Grammar: Configuration]>([:])

    func configuration(for grammar: Grammar) throws -> Configuration {
        try loaded.withLock { loaded in
            if let known = loaded[grammar] { return known }
            guard let folder = Bundle.main.url(forResource: grammar.rawValue, withExtension: nil, subdirectory: "queries")
            else { throw Failure.noQuery(grammar) }
            let highlights = try SyntaxQueryService(grammar, contentsOf: folder.appending(path: "highlights.scm"))
            let injections = folder.appending(path: "injections.scm")
            let configuration = Configuration(
                highlights: highlights,
                injections: FileManager.default.fileExists(atPath: injections.path) ? try SyntaxQueryService(grammar, contentsOf: injections) : nil,
                effects: highlights.captureNames.map { TokenKindConstants.effects[$0] ?? .none }
            )
            loaded[grammar] = configuration
            return configuration
        }
    }

    /// The grammar for a language named inside another file, such as the word after a Markdown code fence.
    func grammar(named name: String) -> Grammar? {
        let name = name.lowercased()
        if let grammar = Grammar(rawValue: name) { return grammar }
        return switch name {
        case "js", "jsx", "mjs", "cjs", "node": .javascript
        case "ts", "mts", "cts": .typescript
        case "py", "python3": .python
        case "htm", "xhtml": .html
        case "jsonc", "json5", "jsonl": .json
        case "yml": .yaml
        case "md": .markdown
        case "sh", "bash", "zsh", "ksh", "shellscript", "makefile", "make": .shell
        case "postgres", "postgresql", "psql", "mysql", "sqlite": .sql
        case "svg", "plist", "xsd", "xsl": .xml
        default: nil
        }
    }
}
