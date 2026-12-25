import Foundation

/// Asks Claude Code or Codex, which answer with the account they are signed in to. Neither may use its tools or change files.
struct CommandAssistantService: AssistantReplying {
    let provider: AssistantProvider

    private struct Event: Decodable {
        struct Inner: Decodable {
            struct Delta: Decodable {
                let type: String?
                let text: String?
            }

            let delta: Delta?
        }

        struct Item: Decodable {
            let type: String?
            let text: String?
        }

        struct Usage: Decodable {
            let speed: String?
        }

        struct Problem: Decodable {
            let message: String?
        }

        let type: String
        let event: Inner?
        let is_error: Bool?
        let api_error_status: Int?
        let result: String?
        let usage: Usage?
        let item: Item?
        let message: Message?
        let error: Problem?

        /// Claude Code sends an object under this name, and Codex a text.
        enum Message: Decodable {
            case text(String), other

            init(from decoder: any Decoder) throws {
                self = (try? decoder.singleValueContainer().decode(String.self)).map(Message.text) ?? .other
            }
        }
    }

    func models() async throws -> [AssistantModel] {
        let program = try await program()
        try await checkSignIn(program)
        let list = CommandModelService(provider: provider, program: program, environment: Self.environment(for: program))
        if let models = await list.models() { return models }
        let names = provider.kind == .claudeCode
            ? [("", "Claude Code"), ("opus", "Claude Opus"), ("sonnet", "Claude Sonnet"), ("haiku", "Claude Haiku"), ("fable", "Claude Fable")]
            : [("", "Codex")]
        return names.map { AssistantModel(providerID: provider.id, name: $0.0, title: $0.1) }
    }

    private var signedOut: AssistantError { .signedOut("You are signed out of \(provider.name).") }

    /// Both programs report failure when nobody is signed in.
    private func checkSignIn(_ program: URL) async throws {
        let status = try await run(program, provider.kind == .codex ? ["login", "status"] : ["auth", "status"])
        guard status == 0 else { throw signedOut }
    }

    /// Opens the browser, and returns once the user has signed in there.
    func signIn() async throws {
        let status = try await run(program(), provider.kind == .codex ? ["login"] : ["auth", "login"])
        try Task.checkCancellation()
        guard status == 0 else { throw AssistantError.refused("The sign-in did not finish. Try again.") }
    }

    /// Runs the program to its end and returns its status. Cancelling ends it early.
    private func run(_ program: URL, _ arguments: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        process.environment = Self.environment(for: program)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { ended in
                process.terminationHandler = { ended.resume(returning: $0.terminationStatus) }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    ended.resume(throwing: error)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    /// An app opened from Finder has a short path, and either program may need node from its own folder.
    private static func environment(for program: URL) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = [program.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"].joined(separator: ":")
        return environment
    }

    /// Looks where installers put it, then asks the user's shell.
    func program() async throws -> URL {
        let home = NSHomeDirectory()
        let folders = [
            home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.claude/local", home + "/.npm-global/bin",
            home + "/.bun/bin", home + "/.volta/bin",
        ]
        let paths = folders.map { $0 + "/" + provider.address }
        if let path = paths.first(where: FileManager.default.isExecutableFile) { return URL(filePath: path) }
        guard let path = await Self.askShell(for: provider.address) else { throw AssistantError.missingProgram(provider.address) }
        return URL(filePath: path)
    }

    private static func askShell(for name: String) async -> String? {
        let answer = await output(of: URL(filePath: "/bin/zsh"), ["-lc", "command -v " + name])
        let path = answer.split(separator: "\n").last.map(String.init)
        return path.flatMap { FileManager.default.isExecutableFile(atPath: $0) ? $0 : nil }
    }

    /// Empty when the program does not run.
    @concurrent
    private static func output(of program: URL, _ arguments: [String], environment: [String: String]? = nil) async -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = program
        process.arguments = arguments
        if let environment { process.environment = environment }
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private func arguments(_ request: AssistantRequest, _ model: AssistantModel, _ program: URL) async -> [String] {
        let choices = request.choices
        let choice = model.name.isEmpty ? [] : ["--model", model.name]
        switch provider.kind {
        case .codex:
            return await ["exec", "--json", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only"] + choice + codexSettings(choices, program) + ["-"]
        default:
            return [
                "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages", "--no-session-persistence",
                "--tools", "", "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands", "--system-prompt", request.rules,
            ] + choice + Self.claudeSettings(choices, model)
        }
    }

    private static func claudeSettings(_ choices: ReplyChoices, _ model: AssistantModel) -> [String] {
        var arguments: [String] = []
        var settings: [String: Bool] = [:]
        if choices.effort == ReplyEffort.none {
            settings["alwaysThinkingEnabled"] = false
        } else if let effort = choices.effort, model.options?.isSwitch == false {
            arguments += ["--effort", effort.rawValue]
        }
        if choices.speed == .fast { settings["fastMode"] = true }
        if !settings.isEmpty, let data = try? JSONEncoder().encode(settings) { arguments += ["--settings", String(decoding: data, as: UTF8.self)] }
        return arguments
    }

    private func codexSettings(_ choices: ReplyChoices, _ program: URL) async -> [String] {
        let settings = [
            ("--effort", "model_reasoning_effort", choices.effort?.rawValue),
            ("--service-tier", "service_tier", choices.speed == .fast ? "fast" : nil),
            ("--verbosity", "model_verbosity", choices.length?.rawValue),
        ].compactMap { flag, key, value in value.map { (flag: flag, key: key, value: $0) } }
        guard !settings.isEmpty else { return [] }
        // Newer versions have a flag for each, and older ones only the general one.
        let help = await Self.output(of: program, ["exec", "--help"], environment: Self.environment(for: program))
        return settings.flatMap { help.contains($0.flag) ? [$0.flag, $0.value] : ["-c", "\($0.key)=\"\($0.value)\""] }
    }

    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error> {
        AsyncThrowingStream { reply in
            let task = Task {
                do {
                    try await run(request, model, reply)
                    reply.finish()
                } catch let error as AssistantError {
                    // Each program words this in its own way, so it is asked. A sign-in that ran out still counts as one there.
                    let isSignedOut = await isSignedOut
                    reply.finish(throwing: isSignedOut || error.localizedDescription.contains("/login") ? signedOut : error)
                } catch {
                    reply.finish(throwing: error)
                }
            }
            reply.onTermination = { _ in task.cancel() }
        }
    }

    private var isSignedOut: Bool {
        get async {
            guard let program = try? await program() else { return false }
            do { try await checkSignIn(program) } catch AssistantError.signedOut { return true } catch {}
            return false
        }
    }

    private func run(
        _ request: AssistantRequest, _ model: AssistantModel, _ reply: AsyncThrowingStream<AssistantEvent, any Error>.Continuation
    ) async throws {
        let program = try await program()
        // An empty folder, so neither program picks up the instructions or files of a project.
        let folder = FileManager.default.temporaryDirectory.appending(path: "SyntaxAssistant-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let process = Process()
        let (input, output, errors) = (Pipe(), Pipe(), Pipe())
        process.executableURL = program
        process.arguments = await arguments(request, model, program)
        process.currentDirectoryURL = folder
        process.environment = Self.environment(for: program)
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()

        let transcript = AssistantPromptUtility.transcript(request)
        let prompt = provider.kind == .codex ? request.rules + "\n\n" + transcript : transcript
        try await withTaskCancellationHandler {
            // Written and read at the same time, because a full pipe stops the program.
            async let writing: Void = Self.write(prompt, to: input.fileHandleForWriting)
            async let complaint = Self.readAll(errors.fileHandleForReading)
            var hasText = false
            let decoder = JSONDecoder()
            for try await line in output.fileHandleForReading.bytes.lines {
                guard let event = try? decoder.decode(Event.self, from: Data(line.utf8)) else { continue }
                if let text = event.event?.delta?.text {
                    hasText = true
                    reply.yield(.text(text))
                } else if event.event?.delta?.type == "thinking_delta" || event.item?.type == "reasoning" {
                    reply.yield(.thinking)
                } else if event.type == "item.completed", event.item?.type == "agent_message", let text = event.item?.text {
                    reply.yield(.text(hasText ? "\n\n" + text : text))
                    hasText = true
                } else if event.type == "result", event.is_error == true {
                    let problem = event.result ?? "\(provider.name) reported an error."
                    throw AssistantHTTPService.unsupportedStatuses.contains(event.api_error_status ?? 0) ? AssistantError.unsupported(problem) : .refused(problem)
                } else if event.type == "result", request.choices.speed == .fast, event.usage?.speed == "standard" {
                    reply.yield(.note(AssistantPromptConstants.usualSpeedNote))
                } else if event.type == "turn.failed" || event.type == "error" {
                    if case .text(let text) = event.message { throw AssistantError.refused(text) }
                    throw AssistantError.refused(event.error?.message ?? "\(provider.name) reported an error.")
                }
            }
            await writing
            let note = await complaint
            if !hasText, !Task.isCancelled {
                let last = note.split(separator: "\n").last.map(String.init)
                throw AssistantError.unsupported(last ?? "\(provider.name) ended without an answer. Open it in Terminal and check that it is signed in.")
            }
        } onCancel: {
            process.terminate()
        }
    }

    @concurrent
    private static func write(_ text: String, to handle: FileHandle) async {
        // The program may end before it has read everything.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        try? handle.write(contentsOf: Data(text.utf8))
        try? handle.close()
    }

    @concurrent
    private static func readAll(_ handle: FileHandle) async -> String {
        String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    }
}
