import Foundation

struct FileContents: Sendable, Equatable {
    var text: String
    var hasBOM: Bool
    var lineEnding: LineEnding

    private static let byteOrderMark = Data([0xEF, 0xBB, 0xBF])

    init(data: Data) throws {
        hasBOM = data.starts(with: Self.byteOrderMark)
        guard let text = String(validating: data.dropFirst(hasBOM ? 3 : 0), as: UTF8.self) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        self.text = text
        lineEnding = text.firstRange(of: "\r\n") == nil ? .lf : .crlf
    }

    func data() -> Data {
        (hasBOM ? Self.byteOrderMark : Data()) + Data(text.utf8)
    }
}
