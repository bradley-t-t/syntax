/// One AI service, or one program on this Mac that answers for it.
struct AssistantProvider: Identifiable, Hashable, Sendable {
    enum Kind: Sendable {
        /// Anthropic's Messages API.
        case messages
        /// OpenAI's Chat Completions API, which most other services and local servers also speak.
        case completions
        case claudeCode
        case codex
    }

    enum Place: CaseIterable, Sendable {
        case cloud, app, local

        var title: String {
            switch self {
            case .cloud: "With an API Key"
            case .app: "With Your Subscription"
            case .local: "On Your Own Computer"
            }
        }
    }

    let id: String
    let name: String
    let kind: Kind
    let place: Place
    let help: String
    /// The API's address, or for a program its name.
    var address = ""
    /// Who receives the file, where that is not the name.
    var company: String?
    /// Where a person makes a key.
    var keyPage: String?
}
