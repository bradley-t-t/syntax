import Foundation

enum OpenRequestService {
    struct Request: Sendable {
        let fileURL: URL
        let position: CursorPosition?
    }

    /// Parses `syntax://open?path=<absolute path>&line=<n>&column=<n>`; nil for anything else.
    static func request(from url: URL) -> Request? {
        nil
    }
}
