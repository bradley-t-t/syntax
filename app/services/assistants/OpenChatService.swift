import AppKit

/// Shows and deletes saved chats across every open file.
@MainActor
enum OpenChatService {
    /// A chat is open in one place only, so two of them never write the same one.
    static func document(holding id: ChatSummary.ID) -> TextDocument? {
        documents.first { $0.openChats?.holds(id) == true }
    }

    /// Shows a chat beside the file it is about. One whose file is gone goes on about the file that is open.
    static func open(_ chat: ChatSummary, from chats: FileChats) {
        if let document = document(holding: chat.id) {
            if document.openChats !== chats { document.showWindows() }
            show(chat.id, in: document.chats)
        } else if let file = chat.file, file != chats.file, FileManager.default.fileExists(atPath: file) {
            SyntaxDocumentController.current?.openFile(at: URL(filePath: file), showing: chat.id)
        } else {
            show(chat.id, in: chats)
        }
    }

    static func delete(_ id: ChatSummary.ID) {
        ChatHistoryService.shared.delete(id)
        for document in documents { document.openChats?.forget(id) }
    }

    static func deleteAll() async {
        await ChatHistoryService.shared.load()
        for chat in ChatHistoryService.shared.chats { delete(chat.id) }
    }

    static func saveAll() {
        for document in documents { document.openChats?.save() }
    }

    private static func show(_ id: ChatSummary.ID, in chats: FileChats) {
        Task { await chats.show(id) }
    }

    private static var documents: [TextDocument] {
        SyntaxDocumentController.current?.documents.compactMap { $0 as? TextDocument } ?? []
    }
}
