import Foundation

enum DocumentError: LocalizedError {
    case notText(fileName: String)
    case notUTF8

    var errorDescription: String? {
        switch self {
        case .notText(let fileName): "“\(fileName)” isn’t a text file."
        case .notUTF8: "The file isn’t valid UTF-8 text."
        }
    }

    var failureReason: String? {
        switch self {
        case .notText: "It holds binary data, such as an image, an archive or a program."
        case .notUTF8: "It uses another text encoding, or part of it is damaged."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notText: "Open it with the app that made it."
        case .notUTF8: "Convert the file to UTF-8, then open it again. The file has not been changed."
        }
    }
}
