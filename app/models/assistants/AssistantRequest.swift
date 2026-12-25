/// What is sent to a model: the rules, the open file, and the conversation, oldest first and ending with the user.
struct AssistantRequest: Sendable {
    struct Turn: Sendable {
        let isUser: Bool
        var text: String
    }

    let rules: String
    let file: String
    let turns: [Turn]
    let choices: ReplyChoices
}
