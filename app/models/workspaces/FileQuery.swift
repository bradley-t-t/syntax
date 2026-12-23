import Foundation

/// What is typed into quick open: a name, and a line and column after colons, as compilers print them.
struct FileQuery {
    let pattern: String
    let position: CursorPosition?

    init(_ text: String) {
        let match = text.wholeMatch(of: /(?<name>.*?)(?::(?<line>\d*)(?::(?<column>\d*))?)?:?/)
        let name = match.map { String($0.output.name) } ?? text
        pattern = name.filter { !$0.isWhitespace }
        position = match?.output.line.flatMap { Int($0) }.map { line in
            let column = match?.output.column.flatMap { Int($0) } ?? 1
            return CursorPosition(line: max(line, 1), column: max(column, 1))
        }
    }
}
