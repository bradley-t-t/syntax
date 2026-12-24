struct AssistantModel: Codable, Hashable, Identifiable, Sendable {
    let providerID: String
    let name: String
    let title: String
    /// The most tokens one reply may hold, where the service says.
    var replyLimit: Int?

    var id: String { providerID + "/" + name }
}
