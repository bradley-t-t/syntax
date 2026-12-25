import Foundation
import Observation
import OSLog

/// Every saved chat, one file each in Application Support. Only the main thread writes them.
@MainActor
@Observable
final class ChatHistoryService {
    static let shared = ChatHistoryService()

    /// Newest first.
    private(set) var chats: [ChatSummary] = []
    /// Why the last chat could not be saved.
    private(set) var problem: String?

    @ObservationIgnored private var loading: Task<Void, Never>?
    /// A reply that ends after its chat was deleted must not bring it back.
    @ObservationIgnored private var deleted: Set<ChatSummary.ID> = []

    /// The oldest chats beyond this many are removed.
    private static let limit = 1000
    private static let log = Logger(subsystem: "com.taylorurl.Syntax", category: "Chats")
    private nonisolated static let folder = URL.applicationSupportDirectory
        .appending(path: Bundle.main.bundleIdentifier ?? "Syntax").appending(path: "Chats")

    private struct Heading: Decodable {
        let summary: ChatSummary
    }

    private init() {}

    // MARK: Reading

    /// Reads the list once. Later calls wait for that.
    func load() async {
        let task = loading ?? Task {
            let saved = await Self.summaries()
            // What was saved or deleted meanwhile is newer.
            let known = deleted.union(chats.map(\.id))
            chats = (chats + saved.filter { !known.contains($0.id) }).sorted { $0.updated > $1.updated }
            removeOldest()
        }
        loading = task
        await task.value
    }

    func summary(of id: ChatSummary.ID) -> ChatSummary? {
        chats.first { $0.id == id }
    }

    /// Nil when the chat is gone or cannot be read.
    func messages(of id: ChatSummary.ID) async -> [ChatMessage]? {
        guard !deleted.contains(id) else { return nil }
        return await Self.chat(at: Self.url(of: id))?.messages
    }

    @concurrent
    private nonisolated static func summaries() async -> [ChatSummary] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file in
            (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Heading.self, from: $0) }?.summary
        }
    }

    @concurrent
    private nonisolated static func chat(at url: URL) async -> SavedChat? {
        read(url)
    }

    private nonisolated static func read(_ url: URL) -> SavedChat? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SavedChat.self, from: $0) }
    }

    private nonisolated static func url(of id: ChatSummary.ID) -> URL {
        folder.appending(path: id.uuidString + ".json")
    }

    // MARK: Writing

    /// `document` is nil once it is closed, and the chat then stays with the file it was about. `isNews` moves the chat to
    /// the top of the list.
    func save(_ messages: [ChatMessage], of id: ChatSummary.ID, about document: TextDocument?, isNews: Bool) {
        guard !deleted.contains(id), let question = messages.first(where: \.isUser)?.text else { return }
        var summary = summary(of: id)
            ?? ChatSummary(id: id, title: ChatSummary.title(from: question), file: nil, fileName: "Untitled", updated: .now)
        if let document {
            summary.file = document.chatFile.map(ChatSummary.path)
            summary.fileName = document.displayName
        }
        if isNews { summary.updated = .now }
        write(SavedChat(summary: summary, messages: messages))
    }

    func rename(_ id: ChatSummary.ID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        change(id) {
            $0.title = title
            $0.isNamedByUser = true
        }
    }

    /// Takes a name from a model, unless the user has typed one while the model was thinking.
    func setName(_ name: String, of id: ChatSummary.ID, firstQuestion: String, questionCount: Int) {
        change(id) {
            guard $0.isNamedAutomatically(firstQuestion: firstQuestion) else { return }
            $0.title = name
            $0.namedAfter = questionCount
        }
    }

    func moveChats(from oldURL: URL, to url: URL) async {
        await load()
        let oldPath = ChatSummary.path(of: oldURL)
        for chat in chats where chat.file == oldPath {
            change(chat.id) {
                $0.file = ChatSummary.path(of: url)
                $0.fileName = url.lastPathComponent
            }
        }
    }

    func delete(_ id: ChatSummary.ID) {
        deleted.insert(id)
        remove(id)
    }

    /// Read and written in one go, so nothing saved in between is lost.
    private func change(_ id: ChatSummary.ID, _ change: (inout ChatSummary) -> Void) {
        guard var chat = Self.read(Self.url(of: id)) else { return }
        change(&chat.summary)
        write(chat)
    }

    private func write(_ chat: SavedChat) {
        chats.removeAll { $0.id == chat.summary.id }
        chats.insert(chat.summary, at: chats.firstIndex { $0.updated <= chat.summary.updated } ?? chats.endIndex)
        do {
            // Chats quote the files they are about, so only the user may read them.
            try FileManager.default.createDirectory(
                at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
            try JSONEncoder().encode(chat).write(to: Self.url(of: chat.summary.id), options: .atomic)
            problem = nil
        } catch {
            problem = error.localizedDescription
            Self.log.error("chat not saved: \(error.localizedDescription, privacy: .public)")
        }
        removeOldest()
    }

    private func removeOldest() {
        for chat in chats.dropFirst(Self.limit) { remove(chat.id) }
    }

    private func remove(_ id: ChatSummary.ID) {
        chats.removeAll { $0.id == id }
        do {
            try FileManager.default.removeItem(at: Self.url(of: id))
        } catch CocoaError.fileNoSuchFile {
        } catch {
            Self.log.error("chat not deleted: \(error.localizedDescription, privacy: .public)")
        }
    }
}
