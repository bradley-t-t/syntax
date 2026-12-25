import Foundation
import Observation

/// The AI services that are set up, and the model that answers. Shared by every window.
@MainActor
@Observable
final class AssistantConnectionService {
    static let shared = AssistantConnectionService()

    private(set) var connections: [AssistantConnection] {
        didSet { Self.save(connections, SettingsConstants.connectionsKey) }
    }

    /// The services that turned the user away the last time they were asked.
    private(set) var signedOut: Set<String> = []

    var model: AssistantModel? {
        didSet { Self.save(model, SettingsConstants.modelKey) }
    }

    /// By the id of a model, so each keeps its own.
    private var choices: [AssistantModel.ID: ReplyChoices] {
        didSet { Self.save(choices, SettingsConstants.choicesKey) }
    }

    /// What the user chose for the model in use.
    var modelChoices: ReplyChoices {
        get { model.flatMap { choices[$0.id]?.allowed(by: $0.options) } ?? ReplyChoices() }
        set { if let model { choices[model.id] = newValue == ReplyChoices() ? nil : newValue } }
    }

    private init() {
        choices = Self.load(SettingsConstants.choicesKey) ?? [:]
        connections = Self.load(SettingsConstants.connectionsKey) ?? []
        model = Self.load(SettingsConstants.modelKey)
    }

    func connection(to provider: AssistantProvider) -> AssistantConnection? {
        connections.first { $0.id == provider.id }
    }

    /// Checks the service by asking for its models, and keeps nothing when that fails.
    func connect(to provider: AssistantProvider, address: String, key: String) async throws {
        let models = try await Self.service(provider, address: address, key: key).models()
        try AssistantKeychainService.store(key, for: provider.id)
        disconnectKeepingKey(provider)
        connections.append(AssistantConnection(id: provider.id, address: address, models: models))
        signedOut.remove(provider.id)
        connections.sort { Self.rank($0) < Self.rank($1) }
        if model == nil || model?.providerID == provider.id && !models.contains(where: { $0.id == model?.id }) { model = models.first }
        if let current = models.first(where: { $0.id == model?.id }) { model = current }
    }

    /// A program signs in through the browser. Anything else is given a new key.
    func signIn(to provider: AssistantProvider, key: String) async throws {
        if provider.place == .app { try await CommandAssistantService(provider: provider).signIn() }
        try await connect(to: provider, address: connection(to: provider)?.address ?? provider.address, key: key)
    }

    func disconnect(from provider: AssistantProvider) throws {
        try AssistantKeychainService.store("", for: provider.id)
        disconnectKeepingKey(provider)
        if model?.providerID == provider.id { model = connections.first?.models.first }
    }

    private func disconnectKeepingKey(_ provider: AssistantProvider) {
        connections.removeAll { $0.id == provider.id }
    }

    /// Programs and servers on this Mac that would answer right away, or once the user signs in. Only their lists of models are asked for.
    func ready() async -> [AssistantProvider] {
        let candidates = AssistantProviderConstants.providers.filter { $0.place != .cloud && !$0.address.isEmpty }
        return await withTaskGroup(of: String?.self) { group in
            for provider in candidates {
                let service = Self.service(provider, address: provider.address, key: "")
                group.addTask {
                    do {
                        _ = try await service.models()
                    } catch AssistantError.signedOut {
                    } catch {
                        return nil
                    }
                    return provider.id
                }
            }
            var found: Set<String> = []
            for await id in group { if let id { found.insert(id) } }
            return candidates.filter { found.contains($0.id) }
        }
    }

    /// Takes in models that a service added or dropped. One that does not answer keeps its list.
    func refreshModels() async {
        for connection in connections {
            if let provider = AssistantProviderConstants.provider(connection.id) { await refreshModels(of: provider) }
        }
    }

    /// Also notices when the user is no longer signed in to the service, or is again.
    func refreshModels(of provider: AssistantProvider) async {
        guard let connection = connection(to: provider) else { return }
        let key = AssistantKeychainService.key(for: provider.id) ?? ""
        do {
            let models = try await Self.service(provider, address: connection.address, key: key).models()
            signedOut.remove(provider.id)
            guard let index = connections.firstIndex(where: { $0.id == connection.id && $0.address == connection.address }) else { return }
            if connections[index].models != models { connections[index].models = models }
            // A saved model may carry the short name that stands for it.
            let current = models.first { $0.id == model?.id }
                ?? models.first { $0.providerID == model?.providerID && $0.alias != nil && $0.alias == model?.name }
            if let current, current != model { model = current }
        } catch AssistantError.signedOut {
            signedOut.insert(provider.id)
        } catch {}
    }

    func reply(to request: AssistantRequest, from model: AssistantModel) -> AsyncThrowingStream<AssistantEvent, any Error> {
        guard let provider = AssistantProviderConstants.provider(model.providerID), let connection = connection(to: provider) else {
            return AsyncThrowingStream { $0.finish(throwing: AssistantError.noModels) }
        }
        let key = AssistantKeychainService.key(for: provider.id) ?? ""
        if provider.place == .cloud, key.isEmpty {
            return AsyncThrowingStream { $0.finish(throwing: AssistantError.signedOut("The key for \(provider.name) is missing.")) }
        }
        return Self.service(provider, address: connection.address, key: key).reply(to: request, from: model)
    }

    private static func service(_ provider: AssistantProvider, address: String, key: String) -> any AssistantReplying {
        switch provider.kind {
        case .messages: MessagesAPIService(provider: provider, address: address, key: key)
        case .completions: CompletionsAPIService(provider: provider, address: address, key: key)
        case .claudeCode, .codex: CommandAssistantService(provider: provider)
        }
    }

    private static func rank(_ connection: AssistantConnection) -> Int {
        AssistantProviderConstants.providers.firstIndex { $0.id == connection.id } ?? .max
    }

    private static func load<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func save(_ value: some Encodable, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
