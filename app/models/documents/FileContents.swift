import Foundation

/// The text of a file, kept so that `data()` returns the bytes it was read from.
struct FileContents: Sendable, Equatable {
    var text: String
    var hasBOM: Bool
    var lineEnding: LineEnding

    private static let byteOrderMark = Data([0xEF, 0xBB, 0xBF])

    init(text: String, hasBOM: Bool = false, lineEnding: LineEnding = .lf) {
        self.text = text
        self.hasBOM = hasBOM
        self.lineEnding = lineEnding
    }

    init(data: Data) throws {
        let hasBOM = data.starts(with: Self.byteOrderMark)
        let body = data.dropFirst(hasBOM ? Self.byteOrderMark.count : 0)
        guard let text = String(validating: body, as: UTF8.self) else {
            throw DocumentError.notUTF8
        }
        self.init(text: text, hasBOM: hasBOM, lineEnding: Self.mainLineEnding(in: body))
    }

    func data() -> Data {
        (hasBOM ? Self.byteOrderMark : Data()) + Data(text.utf8)
    }

    /// The more common ending, so Return in a mixed file adds the kind it mostly has.
    private static func mainLineEnding(in bytes: Data) -> LineEnding {
        bytes.withUnsafeBytes { buffer in
            var lines = 0
            var carriageReturns = 0
            var previous: UInt8 = 0
            for byte in buffer {
                if byte == 0x0A {
                    lines += 1
                    if previous == 0x0D { carriageReturns += 1 }
                }
                previous = byte
            }
            return carriageReturns * 2 > lines ? .crlf : .lf
        }
    }
}
