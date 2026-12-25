import SwiftUI

/// The name of the chat on show, the list of saved ones, and a button for a new one.
struct ChatHeader: View {
    let chats: FileChats

    @State private var showsHistory = false
    @State private var isDeleting = false
    @State private var chatToDelete: ChatSummary?

    private let history = ChatHistoryService.shared

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.headline).lineLimit(1).truncationMode(.tail).help(title)
            Spacer(minLength: 0)
            Button("Chat History", systemImage: "clock.arrow.circlepath") { showsHistory.toggle() }
                .help("Chat History")
                .popover(isPresented: $showsHistory, arrowEdge: .bottom) {
                    ChatHistoryList(chats: chats, close: { showsHistory = false }, delete: askToDelete)
                }
            Button("New Chat", systemImage: "square.and.pencil") { chats.startNew() }
                .help("New Chat")
                .disabled(chats.current.messages.isEmpty)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .confirmationDialog("Delete “\(chatToDelete?.title ?? "")”?", isPresented: $isDeleting, presenting: chatToDelete) { chat in
            Button("Delete", role: .destructive) { OpenChatService.delete(chat.id) }
        } message: { _ in
            Text("You can’t undo this. Changes it made to the file stay.")
        }
    }

    private var title: String { history.summary(of: chats.current.id)?.title ?? "New Chat" }

    private func askToDelete(_ chat: ChatSummary) {
        showsHistory = false
        chatToDelete = chat
        isDeleting = true
    }
}
