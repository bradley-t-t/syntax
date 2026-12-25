import Foundation

/// Asks Claude Code or Codex which models the user's account can choose, and what each lets the user change.
struct CommandModelService {
    let provider: AssistantProvider
    let program: URL
    let environment: [String: String]

    private static let patience: Duration = .seconds(20)

    private struct ClaudeAnswer: Decodable {
        struct Outer: Decodable { let response: Inner }
        struct Inner: Decodable { let models: [Model] }

        struct Model: Decodable {
            let value: String
            let resolvedModel: String?
            let displayName: String
            let supportedEffortLevels: [String]?
            let supportsFastMode: Bool?
            let supportsThinkingOff: Bool?
        }

        let response: Outer
    }

    private struct CodexAnswer: Decodable {
        struct Result: Decodable { let data: [Model] }

        struct Model: Decodable {
            struct Effort: Decodable { let reasoningEffort: String }
            struct Tier: Decodable { let id: String }

            let model: String
            let displayName: String
            let hidden: Bool?
            let supportedReasoningEfforts: [Effort]
            let defaultReasoningEffort: String?
            let serviceTiers: [Tier]?
        }

        let id: Int
        let result: Result
    }

    /// Nil when the program is too old to say.
    func models() async -> [AssistantModel]? {
        provider.kind == .codex ? await codexModels() : await claudeModels()
    }

    private func claudeModels() async -> [AssistantModel]? {
        let arguments = [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--no-session-persistence",
            "--tools", "", "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands",
        ]
        let question = #"{"type":"control_request","request_id":"1","request":{"subtype":"initialize"}}"#
        guard let found = await ask(arguments, [question], as: ClaudeAnswer.self)?.response.response.models, !found.isEmpty else { return nil }
        let usual = found.first { $0.value == "default" }?.resolvedModel
        return found.map { model in
            let isUsual = model.value == "default"
            let name = isUsual ? found.first { $0.value != "default" && $0.resolvedModel == usual }?.displayName : model.displayName
            return AssistantModel(
                providerID: provider.id, name: isUsual ? "" : model.resolvedModel ?? model.value,
                title: isUsual ? name.map { "Default (\($0))" } ?? "Default" : model.displayName,
                options: Self.options(of: model), alias: isUsual ? nil : model.value
            )
        }
    }

    private static func options(of model: ClaudeAnswer.Model) -> ModelOptions {
        var efforts = (model.supportedEffortLevels ?? []).compactMap(ReplyEffort.init)
        if model.supportsThinkingOff == true { efforts = [.none] + (efforts.isEmpty ? [.high] : efforts) }
        return ModelOptions(efforts: efforts, speeds: model.supportsFastMode == true ? [.fast] : [])
    }

    private func codexModels() async -> [AssistantModel]? {
        let questions = [
            #"{"method":"initialize","id":0,"params":{"clientInfo":{"name":"syntax","title":"Syntax","version":"1"}}}"#,
            #"{"method":"initialized","params":{}}"#,
            #"{"method":"model/list","id":1,"params":{"limit":100}}"#,
        ]
        guard let found = await ask(["app-server"], questions, as: CodexAnswer.self)?.result.data, !found.isEmpty else { return nil }
        // The user's own setup decides what this one is, so nothing is known about it.
        let usual = AssistantModel(providerID: provider.id, name: "", title: "Codex Default", options: ModelOptions())
        return [usual] + found.filter { $0.hidden != true }.map { model in
            AssistantModel(
                providerID: provider.id, name: model.model, title: model.displayName,
                options: ModelOptions(
                    efforts: model.supportedReasoningEfforts.compactMap { ReplyEffort(rawValue: $0.reasoningEffort) },
                    usualEffort: model.defaultReasoningEffort.flatMap(ReplyEffort.init),
                    speeds: model.serviceTiers?.contains { $0.id == "priority" } == true ? [.fast] : [], hasLength: true
                )
            )
        }
    }

    /// Returns the first line of the program's output that reads as an answer, and ends the program.
    private func ask<Answer: Decodable & Sendable>(_ arguments: [String], _ questions: [String], as type: Answer.Type) async -> Answer? {
        let process = Process()
        let (input, output) = (Pipe(), Pipe())
        process.executableURL = program
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let limit = Task {
            try await Task.sleep(for: Self.patience)
            process.terminate()
        }
        defer {
            limit.cancel()
            if process.isRunning { process.terminate() }
        }
        return await withTaskCancellationHandler {
            _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? input.fileHandleForWriting.write(contentsOf: Data((questions.joined(separator: "\n") + "\n").utf8))
            // Codex stops answering once its input is closed, so that stays open until the answer is here.
            defer { try? input.fileHandleForWriting.close() }
            do {
                for try await line in output.fileHandleForReading.bytes.lines {
                    if let answer = try? JSONDecoder().decode(type, from: Data(line.utf8)) { return answer }
                }
            } catch {}
            return nil
        } onCancel: {
            process.terminate()
        }
    }
}
