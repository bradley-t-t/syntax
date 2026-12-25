import OSLog

/// Has a model name a chat by its subject. A chat that cannot be named keeps the name it has.
@MainActor
enum ChatNamingService {
    private static let log = Logger(subsystem: "com.taylorurl.Syntax", category: "Chats")
    private static var asking: Set<ChatSummary.ID> = []

    static func nameIfDue(_ id: ChatSummary.ID, messages: [ChatMessage], by model: AssistantModel) async {
        let history = ChatHistoryService.shared
        let questions = messages.filter(\.isUser)
        guard let first = questions.first?.text, let chat = history.summary(of: id),
              chat.isDueForName(firstQuestion: first, questionCount: questions.count), asking.insert(id).inserted
        else { return }
        defer { asking.remove(id) }
        let request = AssistantRequest(
            rules: AssistantPromptConstants.namingRules, file: "The open file is \(chat.fileName).",
            turns: [.init(isUser: true, text: ChatNameUtility.question(about: messages, named: chat.namedAfter == nil ? nil : chat.title))],
            choices: ReplyChoices(effort: model.options?.efforts.first)
        )
        var answer = ""
        do {
            for try await event in AssistantConnectionService.shared.reply(to: request, from: model) {
                switch event {
                case .text(let text): answer += text
                case .cutShort: return
                case .thinking, .note: break
                }
            }
        } catch {
            log.error("chat not named: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let name = ChatNameUtility.name(from: answer) else { return }
        history.setName(name, of: id, firstQuestion: first, questionCount: questions.count)
    }
}
