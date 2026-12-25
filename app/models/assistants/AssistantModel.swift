struct AssistantModel: Codable, Hashable, Identifiable, Sendable {
    let providerID: String
    let name: String
    let title: String
    /// The most tokens one reply may hold, where the service says.
    var replyLimit: Int?
    /// Nil until the service has been asked.
    var options: ModelOptions?
    /// Another name the service knows it by.
    var alias: String?

    var id: String { providerID + "/" + name }
}
