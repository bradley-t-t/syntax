import Foundation

/// Talks to Claude through Anthropic's Messages API.
struct MessagesAPIService: AssistantReplying {
    let provider: AssistantProvider
    let address: String
    let key: String

    private static let usualReplyLimit = 32_000

    private var headers: [String: String] { ["x-api-key": key, "anthropic-version": "2026-10-21"] }

    private struct ModelList: Decodable {
        struct Model: Decodable {
            let id: String
            let display_name: String
            let max_tokens: Int?
        }

        let data: [Model]
    }

    private struct Body: Encodable {
        struct Block: Encodable {
            struct Cache: Encodable { var type = "ephemeral" }

            var type = "text"
            let text: String
            var cache_control: Cache?
        }

        struct Message: Encodable {
            let role: String
            let content: String
        }

        let model: String
        let max_tokens: Int
        let system: [Block]
        let messages: [Message]
        var stream = true
    }

    private struct Event: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let stop_reason: String?
        }

        let type: String
        let delta: Delta?
    }

    func models() async throws -> [AssistantModel] {
        let list = try await AssistantHTTPService.get(
            AssistantHTTPService.url(address, "/models?limit=1000"), headers: headers, as: ModelList.self
        )
        return list.data.map { AssistantModel(providerID: provider.id, name: $0.id, title: $0.display_name, replyLimit: $0.max_tokens) }
    }

    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error> {
        let limit = model.replyLimit.flatMap { $0 > 0 ? $0 : nil } ?? Self.usualReplyLimit
        // The file is kept ready on the service's side, so the next question about it costs less.
        let body = Body(
            model: model.name, max_tokens: min(limit, Self.usualReplyLimit),
            system: [.init(text: request.rules), .init(text: request.file, cache_control: .init())],
            messages: request.turns.map { .init(role: $0.isUser ? "user" : "assistant", content: $0.text) }
        )
        return AsyncThrowingStream { reply in
            let task = Task {
                do {
                    try await AssistantHTTPService.stream(
                        AssistantHTTPService.url(address, "/messages"), headers: headers, body: body, as: Event.self
                    ) { event in
                        if let text = event.delta?.text { reply.yield(.text(text)) }
                        if event.delta?.type == "thinking_delta" { reply.yield(.thinking) }
                        switch event.delta?.stop_reason {
                        case "max_tokens", "model_context_window_exceeded": reply.yield(.cutShort("The reply reached the model’s length limit."))
                        case "refusal": reply.yield(.cutShort("The model declined to answer this."))
                        default: break
                        }
                        return event.type != "message_stop"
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
