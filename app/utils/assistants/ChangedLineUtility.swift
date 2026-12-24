import Foundation

enum ChangedLineUtility {
    /// Without the indentation that every line shares, which would fill a narrow card with space.
    static func lines(of edit: FileEdit) -> [ChangedLine] {
        let all = (edit.search + edit.replacement).filter { !$0.allSatisfy(\.isWhitespace) }
        let shared = all.dropFirst().reduce(all.first?.prefix(while: \.isWhitespace) ?? "") { Substring($0.commonPrefix(with: $1)) }
        let changes = edit.replacement.difference(from: edit.search)
        var removed: Set<Int> = []
        var added: Set<Int> = []
        for change in changes {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var lines: [ChangedLine] = []
        func add(_ kind: ChangedLine.Kind, _ text: String) {
            let shown = text.hasPrefix(shared) ? String(text.dropFirst(shared.count)) : text
            lines.append(ChangedLine(id: lines.count, kind: kind, text: shown))
        }
        var (old, new) = (0, 0)
        while old < edit.search.count || new < edit.replacement.count {
            if removed.contains(old) {
                add(.removed, edit.search[old])
                old += 1
            } else if added.contains(new) {
                add(.added, edit.replacement[new])
                new += 1
            } else {
                add(.same, edit.search[old])
                old += 1
                new += 1
            }
        }
        return lines
    }
}
