import SwiftUI

/// The right panel: the chats about the open file.
struct AssistantView: View {
    let panel: AssistantPanel

    private let service = AssistantConnectionService.shared

    var body: some View {
        if service.connections.isEmpty {
            AssistantSetup()
        } else if let chats = panel.chats {
            let conversation = chats.current
            VStack(spacing: 0) {
                ChatHeader(chats: chats)
                Divider()
                messages(conversation).id(conversation.id)
                ChatComposer(conversation: conversation, focusCount: panel.focusCount).padding(12)
            }
            .sheet(item: Bindable(conversation).signIn) { provider in
                SignInSheet(provider: provider) { conversation.retry() }
            }
            .id(ObjectIdentifier(chats))
        } else {
            ContentUnavailableView("No File Open", systemImage: "doc.text", description: Text("Open a file to ask about it."))
        }
    }

    private func messages(_ conversation: ChatConversation) -> some View {
        ScrollView {
            if conversation.messages.isEmpty {
                ChatSuggestions(conversation: conversation).padding(14)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(conversation.messages) { message in
                        ChatMessageRow(message: message, conversation: conversation, isLast: message.id == conversation.messages.last?.id)
                    }
                }
                .padding(14)
            }
        }
        // Stays at the newest words unless the user has scrolled up to read.
        .defaultScrollAnchor(.top, for: .alignment)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .frame(maxHeight: .infinity)
    }
}
