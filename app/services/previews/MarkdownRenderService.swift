import cmark_gfm
import cmark_gfm_extensions
import Foundation

/// Turns GitHub-flavored Markdown into HTML whose blocks carry `data-sourcepos="line:column-line:column"`.
actor MarkdownRenderService {
    private static let extensionNames = ["table", "strikethrough", "tasklist", "autolink"]

    init() {
        cmark_gfm_core_extensions_ensure_registered()
    }

    /// Raw HTML and links to script are left out, because CMARK_OPT_UNSAFE is not passed.
    func html(from markdown: String) -> String {
        let options = CMARK_OPT_DEFAULT | CMARK_OPT_SOURCEPOS
        guard let parser = cmark_parser_new(options) else { return "" }
        defer { cmark_parser_free(parser) }
        for name in Self.extensionNames {
            if let syntax = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, syntax)
            }
        }
        var markdown = markdown
        markdown.withUTF8 { bytes in
            bytes.withMemoryRebound(to: CChar.self) { cmark_parser_feed(parser, $0.baseAddress, $0.count) }
        }
        guard let document = cmark_parser_finish(parser) else { return "" }
        defer { cmark_node_free(document) }
        guard let html = cmark_render_html(document, options, cmark_parser_get_syntax_extensions(parser)) else { return "" }
        defer { free(html) }
        return String(cString: html)
    }
}
