enum ReplyPart: Hashable, Sendable {
    case text(String)
    case code(String)
    /// `isComplete` is false while the edit is still arriving.
    case edit(FileEdit, isComplete: Bool)
}
