import Foundation

enum OpenRequestService {
    struct Request: Sendable {
        let fileURL: URL
        let position: CursorPosition?
    }

    /// Parses `syntax://open?path=<absolute path>&line=<n>&column=<n>`; nil for anything else.
    /// Any web page can send one of these links, so a link that is wrong in any part is refused whole.
    static func request(from url: URL) -> Request? {
        guard let link = URLComponents(url: url, resolvingAgainstBaseURL: false),
            link.scheme?.lowercased() == "syntax", link.host?.lowercased() == "open",
            link.path.isEmpty || link.path == "/",
            link.user == nil, link.password == nil, link.port == nil, link.fragment == nil,
            let items = link.queryItems
        else { return nil }

        var values: [String: String] = [:]
        for item in items {
            guard ["path", "line", "column"].contains(item.name), values[item.name] == nil, let value = item.value else {
                return nil
            }
            values[item.name] = value
        }
        guard let path = values["path"], path.hasPrefix("/"), !path.contains("\0"),
            !path.split(separator: "/").contains("..")
        else { return nil }

        // Reading a device or a pipe never ends, so only files and folders pass.
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFREG || kind == S_IFDIR else { return nil }
        let isFolder = kind == S_IFDIR
        let fileURL = URL(filePath: path, directoryHint: isFolder ? .isDirectory : .notDirectory)

        guard values["line"] != nil || values["column"] != nil else {
            return Request(fileURL: fileURL, position: nil)
        }
        guard !isFolder, let line = count(values["line"]), let column = count(values["column"] ?? "1") else { return nil }
        return Request(fileURL: fileURL, position: CursorPosition(line: line, column: column))
    }

    /// Capped at what the syntax command accepts, so that adding to a position never overflows.
    private static func count(_ text: String?) -> Int? {
        guard let text, let number = Int(text), (1...999_999_999).contains(number) else { return nil }
        return number
    }
}
