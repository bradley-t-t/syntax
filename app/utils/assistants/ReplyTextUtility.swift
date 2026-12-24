import Foundation

/// Turns the Markdown of a reply into text with bold, links and code, one paragraph or list item to a line.
enum ReplyTextUtility {
    static func attributed(_ markdown: String) -> AttributedString {
        var result = AttributedString()
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() {
            if index > 0 { result += AttributedString("\n") }
            result += attributed(line: line)
        }
        return result
    }

    private static func attributed(line: Substring) -> AttributedString {
        if let heading = line.firstMatch(of: /^#{1,6}\s+(.*)$/) {
            var text = inline(String(heading.1))
            text.inlinePresentationIntent = .stronglyEmphasized
            return text
        }
        if let item = line.firstMatch(of: /^(\s*)[-*+]\s+(.*)$/) {
            return AttributedString(String(item.1) + "•  ") + inline(String(item.2))
        }
        return inline(String(line))
    }

    private static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}
