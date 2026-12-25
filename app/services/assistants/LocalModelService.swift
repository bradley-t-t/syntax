import Foundation

/// Asks a server on the user's own computer which levels of thinking its models know.
struct LocalModelService {
    let provider: AssistantProvider
    let address: String
    let headers: [String: String]

    private struct OllamaQuestion: Encodable { let model: String }

    private struct OllamaModel: Decodable {
        struct Thinking: Decodable {
            enum Value: Decodable {
                case isOn(Bool), level(String)

                init(from decoder: any Decoder) throws {
                    let container = try decoder.singleValueContainer()
                    self = try (try? container.decode(Bool.self)).map(Value.isOn) ?? .level(container.decode(String.self))
                }

                var effort: ReplyEffort? {
                    switch self {
                    case .isOn(let isOn): isOn ? .high : ReplyEffort.none
                    case .level(let level): ReplyEffort(rawValue: level)
                    }
                }
            }

            let values: [Value]
            let `default`: Value?
        }

        let capabilities: [String]?
        let thinking: Thinking?
    }

    private struct LlamaServer: Decodable {
        struct Template: Decodable { let reasoning_effort_levels: [String]? }

        let chat_template: String?
        let chat_template_caps: Template?
    }

    /// Both servers answer this beside the API that the address names.
    private var root: String {
        let address = address.trimmingCharacters(in: .whitespaces)
        for ending in ["/v1/", "/v1", "/"] where address.hasSuffix(ending) { return String(address.dropLast(ending.count)) }
        return address
    }

    /// A model the server says nothing about keeps what it has.
    func complete(_ models: [AssistantModel]) async -> [AssistantModel] {
        switch provider.id {
        case "ollama": await completeOllama(models)
        case "llamacpp", "custom": await completeLlama(models)
        default: models
        }
    }

    private func completeOllama(_ models: [AssistantModel]) async -> [AssistantModel] {
        await withTaskGroup(of: (Int, OllamaModel?).self) { group in
            for (index, model) in models.enumerated() {
                group.addTask {
                    let answer = try? await AssistantHTTPService.get(
                        AssistantHTTPService.url(root, "/api/show"), headers: headers, body: OllamaQuestion(model: model.name), as: OllamaModel.self
                    )
                    return (index, answer)
                }
            }
            var models = models
            for await (index, answer) in group {
                guard let answer else { continue }
                if let thinking = answer.thinking {
                    let efforts = Set(thinking.values.compactMap(\.effort))
                    guard efforts != [.none] else { continue }
                    models[index].options?.efforts = ReplyEffort.allCases.filter(efforts.contains)
                    models[index].options?.usualEffort = thinking.default?.effort
                } else if answer.capabilities?.contains("thinking") == true {
                    let hasLevels = models[index].name.contains("gpt-oss")
                    models[index].options?.efforts = hasLevels ? [.low, .medium, .high] : [.none, .high]
                }
            }
            return models
        }
    }

    private func completeLlama(_ models: [AssistantModel]) async -> [AssistantModel] {
        // The answer is about the one model that is loaded.
        guard models.count == 1, let server = try? await AssistantHTTPService.get(
            AssistantHTTPService.url(root, "/props"), headers: headers, as: LlamaServer.self
        ) else { return models }
        let levels = server.chat_template_caps?.reasoning_effort_levels ?? []
        let canSwitchOff = server.chat_template?.contains("enable_thinking") == true
        var efforts = Set(levels.compactMap(ReplyEffort.init))
        if canSwitchOff { efforts.formUnion(efforts.isEmpty ? [.none, .high] : [.none]) }
        var models = models
        let known = ReplyEffort.allCases.filter(efforts.contains)
        models[0].options?.efforts = known
        return models
    }
}
