import Foundation

enum PathService {
    struct Resolution {
        let target: OpenTarget
        let isNew: Bool
    }

    /// The app refuses a link with a larger line or column.
    private static let largestNumber = 999_999_999

    /// Creates the file when nothing is at the path. A name that exists wins over reading its end as `:line:column`.
    static func resolve(_ argument: String) throws(CommandFailure) -> Resolution {
        if let url = try existingItem(at: argument) {
            return Resolution(target: .item(url), isNew: false)
        }
        // Compilers end a position with a colon, which gets pasted along with it.
        if argument.wholeMatch(of: /(?s).+:[0-9]+:/) != nil {
            return try resolve(String(argument.dropLast()))
        }
        guard let ending = argument.firstMatch(of: /(?::([0-9]+))?:([0-9]+)$/), ending.range.lowerBound > argument.startIndex else {
            return Resolution(target: .item(try createFile(at: argument)), isNew: true)
        }
        let last = try number(ending.2, in: argument)
        // The last number alone is tried first, for a file whose own name ends in a colon and a number.
        if let digits = ending.1 {
            let first = try number(digits, in: argument)
            let longer = String(argument.dropLast(ending.2.count + 1))
            if let url = try existingItem(at: longer) {
                return try resolution(of: url, named: longer, line: last, column: 1)
            }
            return try resolution(at: String(argument[..<ending.range.lowerBound]), line: first, column: last)
        }
        return try resolution(at: String(argument[..<ending.range.lowerBound]), line: last, column: 1)
    }

    private static func number(_ digits: Substring, in argument: String) throws(CommandFailure) -> Int {
        guard let number = Int(digits), number <= largestNumber else {
            throw CommandFailure(message: "\(argument): \(digits) is too large for a line or column")
        }
        return number
    }

    private static func resolution(at path: String, line: Int, column: Int) throws(CommandFailure) -> Resolution {
        if let url = try existingItem(at: path) {
            return try resolution(of: url, named: path, line: line, column: column)
        }
        let url = try createFile(at: path)
        return Resolution(target: .position(url, line: max(line, 1), column: max(column, 1)), isNew: true)
    }

    private static func resolution(
        of url: URL, named path: String, line: Int, column: Int
    ) throws(CommandFailure) -> Resolution {
        guard !url.hasDirectoryPath else {
            throw CommandFailure(message: "\(path) is a folder, so it has no line \(line)")
        }
        return Resolution(target: .position(url, line: max(line, 1), column: max(column, 1)), isNew: false)
    }

    private static func existingItem(at path: String) throws(CommandFailure) -> URL? {
        var info = stat()
        guard stat(path, &info) == 0 else {
            if errno == ENOENT || errno == ENOTDIR { return nil }
            throw failure(path)
        }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFREG || kind == S_IFDIR else {
            throw CommandFailure(message: "\(path) is not a file or a folder")
        }
        return try absoluteURL(for: path, isDirectory: kind == S_IFDIR)
    }

    private static func createFile(at path: String) throws(CommandFailure) -> URL {
        guard !path.isEmpty else { throw CommandFailure(message: "a file name is empty") }
        guard !path.hasSuffix("/") else { throw CommandFailure(message: "there is no folder at \(path)") }
        if let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) {
            throw CommandFailure(message: "\(path) is a link to \(target), which does not exist")
        }
        let descriptor = open(path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0o666)
        guard descriptor >= 0 else { throw failure(path) }
        close(descriptor)
        return try absoluteURL(for: path, isDirectory: false)
    }

    /// Resolves links in the folder but not the last name, so a linked file opens under the name that was typed.
    private static func absoluteURL(for path: String, isDirectory: Bool) throws(CommandFailure) -> URL {
        let name = (path as NSString).lastPathComponent
        let isWhole = [".", "..", "/"].contains(name)
        let parent = (path as NSString).deletingLastPathComponent
        let folder = isWhole ? path : (parent.isEmpty ? "." : parent)
        guard let resolved = realpath(folder, nil) else { throw failure(path) }
        defer { free(resolved) }
        let base = URL(filePath: String(cString: resolved), directoryHint: .isDirectory)
        return isWhole ? base : base.appending(path: name, directoryHint: isDirectory ? .isDirectory : .notDirectory)
    }

    private static func failure(_ path: String) -> CommandFailure {
        CommandFailure(message: "\(path): \(String(cString: strerror(errno)))")
    }
}
