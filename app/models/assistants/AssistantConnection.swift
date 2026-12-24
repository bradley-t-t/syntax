/// A service the user has set up. Its key is in the keychain, never here.
struct AssistantConnection: Codable, Identifiable, Sendable {
    let id: String
    var address: String
    var models: [AssistantModel]
}
