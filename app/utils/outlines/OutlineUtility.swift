import Foundation

/// Finds the landmarks of a file by the shape of its lines, which also works while the file is half written.
enum OutlineUtility {
    private struct Rule {
        let kind: OutlineItem.Kind
        /// Group 1 is the space before the landmark, and group 2 its title.
        let pattern: String
    }

    /// In UTF-16 units. A longer file would keep a processor busy after every change.
    private static let limit = 3_000_000
    private static let titleLimit = 120
    /// Data files are all keys, so only the outer two levels help.
    private static let keyLevels = 2

    static func hasOutline(_ language: LanguageID) -> Bool { !rules(for: language).isEmpty }

    static func items(in text: String, language: LanguageID) -> [OutlineItem] {
        let source = text as NSString
        let rules = rules(for: language)
        guard !rules.isEmpty, source.length <= limit else { return [] }
        let index = LineIndex(text: source)
        let whole = NSRange(location: 0, length: source.length)
        let skipped = language == .markdown ? fences(in: source, whole) : []
        var found: [Int: (item: OutlineItem, indent: Int)] = [:]
        for rule in rules {
            guard let expression = try? NSRegularExpression(pattern: rule.pattern, options: [.anchorsMatchLines, .caseInsensitive]) else { continue }
            for match in expression.matches(in: text, range: whole) {
                let titleRange = match.range(at: 2)
                guard titleRange.location != NSNotFound, !skipped.contains(where: { $0.contains(titleRange.location) }) else { continue }
                let line = index.line(at: titleRange.location)
                let title = clean(source.substring(with: titleRange), language)
                guard found[line] == nil, !title.isEmpty else { continue }
                let space = source.substring(with: match.range(at: 1))
                let indent = language == .markdown ? space.count : space.reduce(0) { $0 + ($1 == "\t" ? IndentStyle.tabWidth : 1) }
                found[line] = (OutlineItem(title: title, kind: rule.kind, line: line, level: 0), indent)
            }
        }
        return nested(found.values.sorted { $0.item.line < $1.item.line })
    }

    /// The level of each landmark, from how far it is indented beside those before it.
    private static func nested(_ found: [(item: OutlineItem, indent: Int)]) -> [OutlineItem] {
        var indents: [Int] = []
        return found.compactMap { item, indent in
            while let last = indents.last, last >= indent { indents.removeLast() }
            var item = item
            item.level = indents.count
            indents.append(indent)
            return item.kind == .key && item.level >= keyLevels ? nil : item
        }
    }

    private static func fences(in source: NSString, _ whole: NSRange) -> [NSRange] {
        let expression = try? NSRegularExpression(pattern: "^ {0,3}(```+|~~~+)[\\s\\S]*?(?:^ {0,3}\\1|\\z)", options: .anchorsMatchLines)
        return expression?.matches(in: source as String, range: whole).map(\.range) ?? []
    }

    private static func clean(_ title: String, _ language: LanguageID) -> String {
        var title = title
        if language == .markdown {
            title = title.replacing(/\[\^[^\]]+\]/, with: "").replacing(/!?\[([^\]]*)\]\([^)]*\)/) { String($0.1) }
                .replacing(/\\([[:punct:]])|~~|[*`]|\s+#+\s*$/) { $0.1.map(String.init) ?? "" }
        } else if language == .html {
            title = title.replacing(/<[^>]*>/, with: "")
        }
        title = title.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(["\"", "'"]))
        return title.count > titleLimit ? title.prefix(titleLimit) + "…" : title
    }

    private static func rules(for language: LanguageID) -> [Rule] {
        switch language {
        case .plainText: []
        case .markdown: [Rule(kind: .heading, pattern: "^ {0,3}(#{1,6})[ \\t]+(.+)$")]
        case .swift:
            [
                Rule(kind: .section, pattern: "^([ \\t]*)// MARK:[ \\t]*-?[ \\t]*(.+)$"),
                Rule(kind: .type, pattern: swiftStart + "(?:class|struct|enum|protocol|extension|actor)[ \\t]+(?!func\\b|var\\b|let\\b)([\\w.]+)"),
                Rule(kind: .function, pattern: swiftStart + "func[ \\t]+([^\\s(<]+)"),
                Rule(kind: .function, pattern: swiftStart + "(init|deinit|subscript)\\b[?!]?[ \\t]*[(<{]"),
            ]
        case .javascript, .typescript, .tsx:
            [
                Rule(kind: .type, pattern: scriptStart + "(?:abstract[ \\t]+)?(?:class|interface|enum|namespace)[ \\t]+([\\w$]+)"),
                Rule(kind: .type, pattern: scriptStart + "type[ \\t]+([\\w$]+)[^=\\n]*="),
                Rule(kind: .function, pattern: scriptStart + "(?:async[ \\t]+)?function[ \\t*]+([\\w$]+)"),
                Rule(
                    kind: .function,
                    pattern: scriptStart + "(?:const|let|var)[ \\t]+([\\w$]+)[^=\\n]*=[ \\t]*(?:async[ \\t]*)?(?:function\\b|\\([^\\n]*(?:=>|$)|[\\w$]+[ \\t]*=>)"
                ),
                Rule(
                    kind: .function,
                    pattern: "^([ \\t]+)(?:(?:public|private|protected|static|async|override|readonly|get|set)[ \\t]+)*"
                        + "(?!(?:if|for|while|switch|catch|function|return|await|with)\\b)([\\w$#]+)[ \\t]*\\([^;\\n]*\\)[^;=\\n]*\\{[ \\t]*$"
                ),
            ]
        case .python:
            [
                Rule(kind: .type, pattern: "^([ \\t]*)class[ \\t]+(\\w+)"),
                Rule(kind: .function, pattern: "^([ \\t]*)(?:async[ \\t]+)?def[ \\t]+(\\w+)"),
            ]
        case .html:
            [
                Rule(kind: .heading, pattern: "^([ \\t]*).*?<h[1-6][^>]*>(.+?)</h[1-6]>"),
                Rule(kind: .element, pattern: "^([ \\t]*)<(head|body|header|nav|main|section|article|aside|footer|form|table|script|style)\\b"),
            ]
        case .xml:
            [
                Rule(kind: .key, pattern: "^([ \\t]*)<key>(.+?)</key>"),
                Rule(kind: .element, pattern: "^([ \\t]*)<[\\w:.-]+[^>\\n]*?[ \\t](?:id|name)=\"([^\"]+)\""),
            ]
        case .css: [Rule(kind: .element, pattern: "^([ \\t]*)([^\\s{}/*;][^{};\\n]*?)[ \\t]*\\{")]
        case .json: [Rule(kind: .key, pattern: "^([ \\t]*)\"((?:[^\"\\\\\\n]|\\\\.)+)\"[ \\t]*:")]
        case .yaml: [Rule(kind: .key, pattern: "^( *)(?:- )?([\\w\"'./$-][^:#\\n]*):(?=\\s|$)")]
        case .toml: [Rule(kind: .key, pattern: "^([ \\t]*)\\[\\[?([^\\]\\n]+)\\]")]
        case .shell:
            [
                Rule(kind: .function, pattern: "^([ \\t]*)(?:function[ \\t]+)?([\\w:.-]+)[ \\t]*\\(\\)"),
                Rule(kind: .function, pattern: "^([ \\t]*)function[ \\t]+([\\w:.-]+)"),
            ]
        case .sql:
            [
                Rule(
                    kind: .type,
                    pattern: "^([ \\t]*)create[ \\t]+(?:or[ \\t]+replace[ \\t]+)?(?:unique[ \\t]+|temp(?:orary)?[ \\t]+|materialized[ \\t]+)*"
                        + "(?:table|view|function|procedure|trigger|index|type|policy|schema)[ \\t]+(?:if[ \\t]+not[ \\t]+exists[ \\t]+)?([\\w.\"]+)"
                )
            ]
        }
    }

    private static let swiftStart = "^([ \\t]*)(?:(?:@\\w+(?:\\([^)\\n]*\\))?|public|private|fileprivate|internal|open|package|final|static|class|override"
        + "|mutating|nonmutating|nonisolated(?:\\(\\w+\\))?|isolated|convenience|required|indirect|prefix|postfix|infix)[ \\t]+)*"
    private static let scriptStart = "^([ \\t]*)(?:(?:export|default|declare)[ \\t]+)*"
}
