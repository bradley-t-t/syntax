import Foundation

/// Talks to any service or local server that speaks OpenAI's Chat Completions API.
struct CompletionsAPIService: AssistantReplying {
    let provider: AssistantProvider
    let address: String
    /// Empty for a server that wants none.
    let key: String

    private var headers: [String: String] { key.isEmpty ? [:] : ["Authorization": "Bearer " + key] }

    private struct ModelList: Decodable {
        struct Model: Decodable {
            let id: String
            let name: String?
        }

        let data: [Model]
    }

    private struct Anything: Decodable {}

    private struct Body: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        let model: String
        let messages: [Message]
        var stream = true
    }

    private struct Event: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                let content: String?
                let reasoning_content: String?
                let reasoning: String?
            }

            let delta: Delta?
            let finish_reason: String?
        }

        let choices: [Choice]
    }

    func models() async throws -> [AssistantModel] {
        // OpenRouter lists its models to anyone, so the key has to be checked apart.
        if provider.id == "openrouter" {
            _ = try await AssistantHTTPService.get(AssistantHTTPService.url(address, "/key"), headers: headers, as: Anything.self)
        }
        let list = try await AssistantHTTPService.get(AssistantHTTPService.url(address, "/models"), headers: headers, as: ModelList.self)
        let found = list.data
            .filter { model in !AssistantProviderConstants.otherUses.contains { model.id.lowercased().contains($0) } }
            .map { AssistantModel(providerID: provider.id, name: $0.id, title: Self.title(of: $0)) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        guard !found.isEmpty else { throw AssistantError.noModels }
        return found
    }

    /// Without the folder that Gemini and llama.cpp put before a name.
    private static func title(of model: ModelList.Model) -> String {
        if let name = model.name, !name.isEmpty { return name }
        let isPath = model.id.hasPrefix("/") || model.id.hasPrefix("models/") || model.id.contains("\\")
        guard isPath, let last = model.id.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last else { return model.id }
        return last.hasSuffix(".gguf") ? String(last.dropLast(5)) : String(last)
    }

    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error> {
        let system = Body.Message(role: "system", content: request.rules + "\n\n" + request.file)
        let body = Body(
            model: model.name, messages: [system] + request.turns.map { .init(role: $0.isUser ? "user" : "assistant", content: $0.text) }
        )
        return AsyncThrowingStream { reply in
            let task = Task {
                do {
                    try await AssistantHTTPService.stream(
                        AssistantHTTPService.url(address, "/chat/completions"), headers: headers, body: body, as: Event.self
                    ) { event in
                        guard let choice = event.choices.first else { return true }
                        if let text = choice.delta?.content, !text.isEmpty { reply.yield(.text(text)) }
                        if (choice.delta?.reasoning_content ?? choice.delta?.reasoning)?.isEmpty == false { reply.yield(.thinking) }
                        switch choice.finish_reason {
                        case "length": reply.yield(.cutShort("The reply reached the model’s length limit."))
                        case "content_filter": reply.yield(.cutShort("The service held back this reply."))
                        default: break
                        }
                        return true
                    }
                    reply.finish()
                } catch {
                    reply.finish(throwing: error)
                }
            }
            reply.onTermination = { _ in task.cancel() }
        }
    }
}
