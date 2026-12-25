import cmark_gfm
import cmark_gfm_extensions
import Foundation

/// Turns GitHub-flavored Markdown into HTML whose blocks carry `data-sourcepos="line:column-line:column"`.
actor MarkdownRenderService {
    private static let extensionNames = ["table", "strikethrough", "tasklist", "autolink"]

    init() {
        cmark_gfm_core_extensions_ensure_registered()
    }

    /// How many lines at the start hold the settings between `---` lines that a file may have there.
    nonisolated static func frontMatterLength(of markdown: String) -> Int {
        var rest = markdown[...]
        var count = 0
        var hasKey = false
        while !rest.isEmpty {
            let end = rest.firstIndex(where: \.isNewline) ?? rest.endIndex
            let line = rest[..<end].trimmingCharacters(in: .whitespaces)
            let isIndented = rest.first?.isWhitespace == true
            rest = rest[end...].dropFirst()
            count += 1
            if count == 1 {
                guard line == "---", !isIndented else { return 0 }
            } else if !isIndented, line == "---" || line == "..." {
                return count
            } else if count == 2, line.isEmpty {
                return 0
            } else if !isIndented, !line.isEmpty, !line.hasPrefix("#") {
                // Anything but a key or a list item is text, and the line above it is a rule.
                let isListItem = hasKey && line.contains(/^-(\s|$)/)
                guard isListItem || line.contains(/^[^\s:][^:]*:(\s|$)/) else { return 0 }
                hasKey = true
            }
        }
        return 0
    }

    /// Empties the lines of the front matter. The lines stay, so the others keep their numbers.
    private static func withoutFrontMatter(_ markdown: String) -> String {
        let count = frontMatterLength(of: markdown)
        guard count > 0 else { return markdown }
        var rest = markdown[...]
        for _ in 0..<count { rest = rest[(rest.firstIndex(where: \.isNewline) ?? rest.endIndex)...].dropFirst() }
        return String(repeating: "\n", count: count) + rest
    }

    /// The one HTML tag a table needs, as a cell has no other way to start a new line.
    private static func showLineBreaks(in document: UnsafeMutablePointer<cmark_node>) {
        guard let walk = cmark_iter_new(document) else { return }
        defer { cmark_iter_free(walk) }
        var breaks: [UnsafeMutablePointer<cmark_node>] = []
        while cmark_iter_next(walk) != CMARK_EVENT_DONE {
            guard let node = cmark_iter_get_node(walk), cmark_node_get_type(node) == CMARK_NODE_HTML_INLINE,
                  let tag = cmark_node_get_literal(node), String(cString: tag).lowercased().contains(/^<br\s*\/?>$/) else { continue }
            breaks.append(node)
        }
        for node in breaks {
            guard let new = cmark_node_new(CMARK_NODE_LINEBREAK) else { continue }
            if cmark_node_replace(node, new) == 1 { cmark_node_free(node) } else { cmark_node_free(new) }
        }
    }

    /// Raw HTML and links to script are left out, because CMARK_OPT_UNSAFE is not passed.
    func html(from markdown: String) -> String {
        let options = CMARK_OPT_DEFAULT | CMARK_OPT_SOURCEPOS | CMARK_OPT_FOOTNOTES
        guard let parser = cmark_parser_new(options) else { return "" }
        defer { cmark_parser_free(parser) }
        for name in Self.extensionNames {
            if let syntax = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, syntax)
            }
        }
        var markdown = Self.withoutFrontMatter(markdown)
        markdown.withUTF8 { bytes in
            bytes.withMemoryRebound(to: CChar.self) { cmark_parser_feed(parser, $0.baseAddress, $0.count) }
        }
        guard let document = cmark_parser_finish(parser) else { return "" }
        defer { cmark_node_free(document) }
        Self.showLineBreaks(in: document)
        guard let html = cmark_render_html(document, options, cmark_parser_get_syntax_extensions(parser)) else { return "" }
        defer { free(html) }
        return String(cString: html)
    }
}
