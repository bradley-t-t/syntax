protocol AssistantReplying: Sendable {
    /// Fails when the service cannot be used, so it also checks the address and the key.
    func models() async throws -> [AssistantModel]
    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error>
}
