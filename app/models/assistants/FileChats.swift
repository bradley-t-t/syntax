import Foundation
import Observation

/// The chats about one open file: the one on show, and those opened before it, which go on replying.
@MainActor
@Observable
final class FileChats {
    private(set) var current: ChatConversation

    @ObservationIgnored private weak var document: TextDocument?
    @ObservationIgnored private var opened: [ChatConversation.ID: ChatConversation] = [:]
    /// Counts what the user asked to see, so a chat that was slow to load does not replace a later choice.
    @ObservationIgnored private var choices = 0

    init(document: TextDocument) {
        self.document = document
        current = ChatConversation(document: document)
        opened[current.id] = current
        Task { [weak self] in await self?.resumeNewest() }
    }

    var file: String? { document?.chatFile.map(ChatSummary.path) }

    func holds(_ id: ChatConversation.ID) -> Bool { opened[id] != nil }

    func isReplying(_ id: ChatConversation.ID) -> Bool { opened[id]?.isReplying ?? false }

    var isReplying: Bool { opened.values.contains(where: \.isReplying) }

    /// Drafts are not saved.
    var hasDraft: Bool { opened.values.contains { !$0.draft.isEmpty } }

    // MARK: Choosing

    func startNew() {
        choices += 1
        guard let document, !current.messages.isEmpty else { return }
        show(ChatConversation(document: document))
    }

    func show(_ id: ChatConversation.ID) async {
        choices += 1
        let choice = choices
        if let conversation = opened[id] { return show(conversation) }
        guard let messages = await ChatHistoryService.shared.messages(of: id), choice == choices, let document else { return }
        show(ChatConversation(document: document, id: id, messages: messages))
    }

    /// Goes on with the last chat about the file, unless the user has begun something else meanwhile.
    private func resumeNewest() async {
        let history = ChatHistoryService.shared
        await history.load()
        guard canResume, let file,
              let newest = history.chats.first(where: { $0.file == file && OpenChatService.document(holding: $0.id) == nil }),
              let messages = await history.messages(of: newest.id), canResume, let document
        else { return }
        show(ChatConversation(document: document, id: newest.id, messages: messages))
    }

    private var canResume: Bool { choices == 0 && current.messages.isEmpty && current.draft.isEmpty }

    private func show(_ conversation: ChatConversation) {
        guard conversation !== current else { return }
        conversation.selection = current.selection
        if current.messages.isEmpty {
            // What was typed for a chat that never began goes along.
            if conversation.draft.isEmpty { conversation.draft = current.draft }
            opened[current.id] = nil
        }
        opened[conversation.id] = conversation
        current = conversation
        document?.invalidateRestorableState()
    }

    func save() {
        for conversation in opened.values { conversation.save() }
    }

    // MARK: Following the file

    /// Chats of a renamed file go along. After Save As the old file is still there, and keeps those that are not open.
    func fileDidMove(from oldURL: URL?) {
        guard let url = document?.chatFile else { return }
        save()
        guard let oldURL, !FileManager.default.fileExists(atPath: oldURL.path) else { return }
        Task { await ChatHistoryService.shared.moveChats(from: oldURL, to: url) }
    }

    /// For a chat that was deleted.
    func forget(_ id: ChatConversation.ID) {
        guard let conversation = opened[id] else { return }
        conversation.stop()
        if conversation === current { startNew() }
        opened[id] = nil
    }

    func stop() {
        for conversation in opened.values { conversation.stop() }
    }
}
