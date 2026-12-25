import Foundation

/// Talks to Claude through Anthropic's Messages API.
struct MessagesAPIService: AssistantReplying {
    let provider: AssistantProvider
    let address: String
    let key: String

    private static let usualReplyLimit = 32_000
    private static let thinkingBudget = 10_000

    private var headers: [String: String] { ["x-api-key": key, "anthropic-version": "2026-10-21"] }

    private struct ModelList: Decodable {
        struct Model: Decodable {
            let id: String
            let display_name: String
            let max_tokens: Int?
            let capabilities: Capabilities?
        }

        struct Capabilities: Decodable {
            struct Support: Decodable { let supported: Bool }

            struct Effort: Decodable {
                let supported: Bool
                let low, medium, high, xhigh, max: Support?
            }

            struct Thinking: Decodable {
                struct Types: Decodable { let adaptive, enabled, disabled, between_tools: Support? }

                let supported: Bool
                let types: Types?
            }

            let effort: Effort?
            let thinking: Thinking?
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

        struct Output: Encodable { let effort: ReplyEffort }

        struct Thinking: Encodable {
            let type: String
            var budget_tokens: Int?
        }

        let model: String
        let max_tokens: Int
        let system: [Block]
        let messages: [Message]
        let output_config: Output?
        let thinking: Thinking?
        let speed: String?
        var stream = true
    }

    private struct Event: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let stop_reason: String?
        }

        struct Block: Decodable { let type: String }

        struct Message: Decodable {
            struct Usage: Decodable { let speed: String? }

            let usage: Usage?
        }

        let type: String
        let delta: Delta?
        let content_block: Block?
        let message: Message?
    }

    func models() async throws -> [AssistantModel] {
        let list = try await AssistantHTTPService.get(
            AssistantHTTPService.url(address, "/models?limit=1000"), headers: headers, as: ModelList.self
        )
        return list.data.map {
            AssistantModel(providerID: provider.id, name: $0.id, title: $0.display_name, replyLimit: $0.max_tokens, options: Self.options(of: $0))
        }
    }

    private static func options(of model: ModelList.Model) -> ModelOptions {
        var options = ModelOptions(speeds: ModelOptionsConstants.isFastClaudeModel(model.id) ? [.fast] : [])
        let types = model.capabilities?.thinking?.types
        options.hasAdaptiveThinking = types?.adaptive?.supported == true
        options.thinkingOff = types?.disabled?.supported == true ? .disabled : types?.between_tools?.supported == true ? .between_tools : nil
        guard let effort = model.capabilities?.effort, effort.supported else {
            if types?.enabled?.supported == true, options.thinkingOff != nil { options.efforts = [.none, .high] }
            return options
        }
        let levels: [(ReplyEffort, ModelList.Capabilities.Support?)] = [
            (.low, effort.low), (.medium, effort.medium), (.high, effort.high), (.xhigh, effort.xhigh), (.max, effort.max),
        ]
        options.efforts = levels.filter { $0.1?.supported == true }.map(\.0)
        if options.thinkingOff != nil { options.efforts.insert(.none, at: 0) }
        return options
    }

    /// Some models think only when asked to, so choosing an effort asks for it.
    private static func thinking(_ effort: ReplyEffort?, _ model: AssistantModel) -> Body.Thinking? {
        switch effort {
        case nil: nil
        case ReplyEffort.none?: model.options?.thinkingOff.map { .init(type: $0.rawValue) }
        default:
            if model.options?.isSwitch == true {
                .init(type: "enabled", budget_tokens: thinkingBudget)
            } else if model.options?.hasAdaptiveThinking == true {
                .init(type: "adaptive")
            } else {
                nil
            }
        }
    }

    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error> {
        let limit = model.replyLimit.flatMap { $0 > 0 ? $0 : nil } ?? Self.usualReplyLimit
        let effort = request.choices.effort
        // Thinking counts toward the limit.
        let isDeep = effort == .high || effort == .xhigh || effort == .max
        // The file is kept ready on the service's side, so the next question about it costs less.
        let body = Body(
            model: model.name, max_tokens: isDeep ? limit : min(limit, Self.usualReplyLimit),
            system: [.init(text: request.rules), .init(text: request.file, cache_control: .init())],
            messages: request.turns.map { .init(role: $0.isUser ? "user" : "assistant", content: $0.text) },
            output_config: effort.flatMap { $0 == .none || model.options?.isSwitch == true ? nil : .init(effort: $0) }, thinking: Self.thinking(effort, model),
            speed: request.choices.speed?.rawValue
        )
        return AsyncThrowingStream { reply in
            let task = Task {
                do {
                    try await AssistantHTTPService.stream(
                        AssistantHTTPService.url(address, "/messages"), headers: headers, body: body, as: Event.self
                    ) { event in
                        if let text = event.delta?.text { reply.yield(.text(text)) }
                        if event.delta?.type == "thinking_delta" || event.content_block?.type == "thinking" { reply.yield(.thinking) }
                        if request.choices.speed == .fast, event.message?.usage?.speed == "standard" {
                            reply.yield(.note(AssistantPromptConstants.usualSpeedNote))
                        }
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
