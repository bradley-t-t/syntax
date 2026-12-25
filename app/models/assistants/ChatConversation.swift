import AppKit
import Observation
import OSLog

/// One chat about an open file. It is saved with each message and each change to it.
@MainActor
@Observable
final class ChatConversation: Identifiable {
    let id: UUID
    private(set) var messages: [ChatMessage]
    private(set) var isReplying = false
    var draft = ""
    /// The lines selected in the editor, which the next message is about.
    var selection: ClosedRange<Int>?
    /// The service to sign in to before the last question can be answered.
    var signIn: AssistantProvider?

    @ObservationIgnored private weak var document: TextDocument?
    @ObservationIgnored private var replying: Task<Void, Never>?

    private static let log = Logger(subsystem: "com.taylorurl.Syntax", category: "Assistant")
    /// Redrawing for every word of a fast reply would hold up typing.
    private static let pauseBetweenUpdates = Duration.milliseconds(60)

    /// With an id and messages, goes on with a saved chat.
    init(document: TextDocument, id: UUID = UUID(), messages: [ChatMessage] = []) {
        self.document = document
        self.id = id
        self.messages = messages.map { message in
            guard !message.isUser else { return message }
            var reply = message
            reply.parts = ReplyPartUtility.parts(of: reply.text)
            return reply
        }
    }

    /// Saves the chat under the document's present file, without counting as news.
    func save() {
        save(isNews: false)
    }

    private func save(isNews: Bool) {
        var saved = messages
        // A reply cut off by quitting comes back marked as stopped.
        if isReplying, let last = saved.indices.last { saved[last].problem = saved[last].problem ?? "Stopped." }
        ChatHistoryService.shared.save(saved, of: id, about: document, isNews: isNews)
        document?.invalidateRestorableState()
    }

    var fileName: String { document?.displayName ?? "" }

    var isProse: Bool { document.map { $0.language == .markdown || $0.language == .plainText } ?? true }

    var isFileEmpty: Bool { document?.textStorage.length ?? 0 == 0 }

    // MARK: Talking

    func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if send(text) { draft = "" }
    }

    /// False when nothing can be sent now.
    @discardableResult
    func send(_ text: String) -> Bool {
        guard !isReplying, document != nil, AssistantConnectionService.shared.model != nil else { return false }
        messages.append(ChatMessage(isUser: true, text: text, selection: selection))
        startReply()
        return true
    }

    /// Asks the last question again.
    func retry() {
        guard !isReplying, let last = messages.lastIndex(where: \.isUser) else { return }
        messages.removeSubrange((last + 1)...)
        startReply()
    }

    func askToSignIn() {
        signIn = AssistantConnectionService.shared.model.flatMap { AssistantProviderConstants.provider($0.providerID) }
    }

    func stop() {
        replying?.cancel()
    }

    /// Never holds what the user wrote or what the service answered.
    private static func record(_ choices: ReplyChoices, of model: AssistantModel) {
        let settings = (try? JSONEncoder().encode(choices)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        log.error("unsupported request: \(model.providerID, privacy: .public) \(model.name, privacy: .public) \(settings, privacy: .public)")
    }

    private func startReply() {
        guard let document, let model = AssistantConnectionService.shared.model else { return }
        // A tab with a conversation is one to keep.
        document.editorWindow?.isPreview = false
        let request = AssistantRequest(
            rules: AssistantPromptConstants.rules, file: AssistantPromptUtility.describe(FileExcerpt(document: document, selection: selection)),
            turns: turns, choices: AssistantConnectionService.shared.modelChoices
        )
        var reply = ChatMessage(isUser: false, text: "")
        let id = reply.id
        messages.append(reply)
        isReplying = true
        save(isNews: true)
        replying = Task {
            var shown = ContinuousClock.now
            do {
                for try await event in AssistantConnectionService.shared.reply(to: request, from: model) {
                    switch event {
                    case .thinking: reply.isThinking = true
                    case .text(let text): reply.text += text
                    case .note(let note): reply.note = note
                    case .cutShort(let reason): reply.problem = reason
                    }
                    guard shown.duration(to: .now) >= Self.pauseBetweenUpdates else { continue }
                    shown = .now
                    reply.parts = ReplyPartUtility.parts(of: reply.text)
                    show(reply)
                }
            } catch {
                if !Task.isCancelled {
                    reply.problem = Self.explain(error)
                    if case .unsupported? = error as? AssistantError { Self.record(request.choices, of: model) }
                    if case .signedOut? = error as? AssistantError {
                        reply.needsSignIn = true
                        askToSignIn()
                    }
                }
            }
            reply.isThinking = false
            reply.parts = ReplyPartUtility.parts(of: reply.text)
            if Task.isCancelled {
                reply.problem = "Stopped."
            } else if reply.parts.isEmpty, reply.problem == nil {
                reply.problem = "The model sent an empty reply."
            }
            show(reply)
            isReplying = false
            save(isNews: true)
            // A reply that was cut short may hold only half of what belongs together.
            guard reply.problem == nil else { return }
            if UserDefaults.standard.bool(forKey: SettingsConstants.appliesEditsKey) { applyAll(in: id) }
            // Apart from the reply, so closing the file does not stop it.
            Task { await ChatNamingService.nameIfDue(self.id, messages: messages, by: model) }
        }
    }

    private func show(_ reply: ChatMessage) {
        guard let index = messages.firstIndex(where: { $0.id == reply.id }) else { return }
        messages[index] = reply
    }

    /// Services want turns that alternate, so a question whose reply failed joins the next one.
    private var turns: [AssistantRequest.Turn] {
        var turns: [AssistantRequest.Turn] = []
        for message in messages where !message.text.isEmpty {
            if let last = turns.last, last.isUser == message.isUser {
                turns[turns.count - 1].text += "\n\n" + message.text
            } else {
                turns.append(AssistantRequest.Turn(isUser: message.isUser, text: message.text))
            }
        }
        return turns
    }

    private static func explain(_ error: any Error) -> String {
        guard let error = error as? URLError else { return error.localizedDescription }
        return switch error.code {
        case .cannotConnectToHost, .cannotFindHost: AssistantError.unreachable(host: error.failingURL?.host() ?? "that address").localizedDescription
        default: error.localizedDescription
        }
    }

    // MARK: Changing the file

    func apply(_ part: Int, in id: ChatMessage.ID) {
        guard let document, let index = messages.firstIndex(where: { $0.id == id }), case .edit(let edit, true) = messages[index].parts[part] else { return }
        switch FileEditUtility.apply(edit, to: document.textStorage.string, lineEnding: document.lineEnding) {
        case .success(let applied):
            replace(applied.old, at: applied.location, with: applied.new, in: document)
            messages[index].edits[part] = .applied(applied)
        case .failure(.missing):
            messages[index].edits[part] = .failed("These lines are not in the file any more.")
        case .failure(.repeated):
            messages[index].edits[part] = .failed("These lines are in the file more than once.")
        }
        save()
    }

    func applyAll(in id: ChatMessage.ID) {
        guard let message = messages.first(where: { $0.id == id }) else { return }
        for part in message.waitingEdits { apply(part, in: id) }
    }

    func discard(_ part: Int, in id: ChatMessage.ID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].edits[part] = .discarded
        save()
    }

    func undo(_ part: Int, in id: ChatMessage.ID) {
        guard let document, let index = messages.firstIndex(where: { $0.id == id }),
              case .applied(let applied) = messages[index].state(ofPart: part) else { return }
        defer { save() }
        guard let location = FileEditUtility.location(of: applied, in: document.textStorage.string) else {
            messages[index].edits[part] = .failed("These lines have changed since, so they were left as they are.")
            return
        }
        replace(applied.new, at: location, with: applied.old, in: document)
        messages[index].edits[part] = .waiting
    }

    private func replace(_ old: String, at location: Int, with new: String, in document: TextDocument) {
        let text = document.textStorage.string as NSString
        let range = NSRange(location: location, length: old.utf16.count)
        DocumentTextService.edit(document, to: text.replacingCharacters(in: range, with: new))
        guard let textView = document.textView else { return }
        let changed = NSRange(location: location, length: new.utf16.count)
        textView.scrollRangeToVisible(changed)
        if changed.length > 0 { textView.showFindIndicator(for: changed) }
    }
}
