/// One chat as it is kept on disk.
struct SavedChat: Codable, Sendable {
    var summary: ChatSummary
    var messages: [ChatMessage]
}
