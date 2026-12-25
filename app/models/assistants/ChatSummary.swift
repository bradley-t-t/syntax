import Foundation

/// What the list of saved chats shows of one.
struct ChatSummary: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var title: String
    /// The path of the file it is about. Nil when that was never saved.
    var file: String?
    var fileName: String
    var updated: Date
    /// True once the user has typed the title.
    var isNamedByUser: Bool?
    /// How many questions the chat had when a model last named it.
    var namedAfter: Int?

    private static let titleLimit = 60
    private static let questionsBetweenNames = 3

    /// Version 1.5 did not mark a typed title, so one that is neither the first question nor from a model counts as typed.
    func isNamedAutomatically(firstQuestion: String) -> Bool {
        isNamedByUser != true && (namedAfter != nil || title == Self.title(from: firstQuestion))
    }

    /// A chat is named after its first reply, and looked at again as it goes on, because its subject may change.
    func isDueForName(firstQuestion: String, questionCount: Int) -> Bool {
        isNamedAutomatically(firstQuestion: firstQuestion) && namedAfter.map { questionCount - $0 >= Self.questionsBetweenNames } ?? true
    }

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
