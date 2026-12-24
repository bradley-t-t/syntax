import Foundation

/// Splits a reply, whole or still arriving, into its text, its code and its edits.
enum ReplyPartUtility {
    private enum Place {
        case text, code, search, replacement
    }

    static func parts(of reply: String) -> [ReplyPart] {
        var parts: [ReplyPart] = []
        var place = Place.text
        var lines: [String] = []
        var search: [String] = []
        /// Some models put an edit in a code fence, whose marks are then left out.
        var isFenced = false

        func finish() {
            let text = lines.joined(separator: "\n")
            lines = []
            guard text.contains(where: { !$0.isWhitespace }) else { return }
            parts.append(place == .code ? .code(text) : .text(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        }

        for line in withoutThoughts(reply).split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            switch place {
            case .text, .code:
                if trimmed.hasPrefix("<<<<<<<") {
                    isFenced = place == .code
                    finish()
                    place = .search
                } else if trimmed.hasPrefix("```") {
                    if isFenced {
                        isFenced = false
                    } else {
                        finish()
                        place = place == .code ? .text : .code
                    }
                } else {
                    lines.append(line)
                }
            case .search:
                if trimmed == "=======" {
                    search = lines
                    lines = []
                    place = .replacement
                } else {
                    lines.append(line)
                }
            case .replacement:
                if trimmed.hasPrefix(">>>>>>>") {
                    parts.append(.edit(FileEdit(search: search, replacement: lines), isComplete: true))
                    lines = []
                    place = .text
                } else {
                    lines.append(line)
                }
            }
        }
        switch place {
        case .text, .code: finish()
        case .search: parts.append(.edit(FileEdit(search: lines, replacement: []), isComplete: false))
        case .replacement: parts.append(.edit(FileEdit(search: search, replacement: lines), isComplete: false))
        }
        return parts
    }

    /// Local models may write their thoughts at the start of the reply.
    private static func withoutThoughts(_ reply: String) -> Substring {
        let start = reply.drop(while: \.isWhitespace)
        guard start.hasPrefix("<think>") else { return reply[...] }
        guard let end = start.range(of: "</think>") else { return "" }
        return start[end.upperBound...]
    }
}
