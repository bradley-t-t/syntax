@_exported import SwiftTreeSitter
@_exported import TreeSitter
import TreeSitterBash
import TreeSitterCSS
import TreeSitterHTML
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterPython
import TreeSitterSql
import TreeSitterSwift
import TreeSitterTOML
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterXML
import TreeSitterYAML

/// Every parser the package links. The raw value names the grammar's folder of queries.
public enum Grammar: String, CaseIterable, Sendable {
    case swift, javascript, typescript, tsx, python, html, css, json, yaml, shell, sql, toml, xml
    case markdown
    case markdownInline = "markdown-inline"

    public var language: Language {
        switch self {
        case .swift: Language(tree_sitter_swift())
        case .javascript: Language(tree_sitter_javascript())
        case .typescript: Language(tree_sitter_typescript())
        case .tsx: Language(tree_sitter_tsx())
        case .python: Language(tree_sitter_python())
        case .html: Language(tree_sitter_html())
        case .css: Language(tree_sitter_css())
        case .json: Language(tree_sitter_json())
        case .yaml: Language(tree_sitter_yaml())
        case .shell: Language(tree_sitter_bash())
        case .sql: Language(tree_sitter_sql())
        case .toml: Language(tree_sitter_toml())
        case .xml: Language(tree_sitter_xml())
        case .markdown: Language(tree_sitter_markdown())
        case .markdownInline: Language(tree_sitter_markdown_inline())
        }
    }
}
