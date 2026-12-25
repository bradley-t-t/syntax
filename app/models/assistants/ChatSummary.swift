import Foundation

/// What the list of saved chats shows of one.
struct ChatSummary: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var title: String
    /// The path of the file it is about. Nil when that was never saved.
    var file: String?
    var fileName: String
    var updated: Date

    private static let titleLimit = 60

    /// What `file` holds for a file. macOS spells some folders in two ways, such as /tmp and /private/tmp.
    static func path(of url: URL) -> String {
        url.deletingLastPathComponent().resolvingSymlinksInPath().appending(path: url.lastPathComponent).path
    }

    /// The first line of a question, as a name for the chat it starts.
    static func title(from question: String) -> String {
        let line = question.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? "Chat"
        return line.count > titleLimit ? line.prefix(titleLimit).trimmingCharacters(in: .whitespaces) + "…" : line
    }
}
