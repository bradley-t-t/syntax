/// One change a reply asks for: whole lines of the file, and the lines to put there.
struct FileEdit: Hashable, Sendable {
    var search: [String]
    var replacement: [String]

    enum State: Codable, Sendable {
        case waiting, applied(AppliedEdit), discarded, failed(String)
    }

    enum Failure: Error {
        case missing, repeated
    }
}

/// What an edit did, kept so that it can be undone. `new` is never empty unless the whole file is.
struct AppliedEdit: Codable, Sendable {
    let old: String
    let new: String
    /// In UTF-16 units.
    let location: Int
}
