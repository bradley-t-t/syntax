import SwiftUI

/// The saved chats, those about the open file first, with a search field.
struct ChatHistoryList: View {
    let chats: FileChats
    let close: () -> Void
    let delete: (ChatSummary) -> Void

    @State private var search = ""
    @State private var renamed: ChatSummary.ID?
    @State private var newTitle = ""
    @FocusState private var isSearching: Bool
    @FocusState private var isRenaming: Bool

    private let history = ChatHistoryService.shared

    var body: some View {
        let found = matches
        let own = found.filter(isOwn)
        let others = found.filter { !isOwn($0) }
        VStack(spacing: 0) {
            TextField("Search Chats", text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($isSearching)
                .onSubmit { if !search.isEmpty, let first = own.first ?? others.first { open(first) } }
                .padding(10)
            Divider()
            List {
                section("This File", own, namesFile: false)
                section("Other Files", others, namesFile: true)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .frame(height: 300)
            .overlay {
                if found.isEmpty { Text(search.isEmpty ? "No saved chats." : "No chats found.").foregroundStyle(.quiet) }
            }
            if let problem = history.problem {
                Divider()
                Label("The last chat could not be saved. \(problem)", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
        .frame(width: 320)
        .onAppear { isSearching = true }
        .task { await history.load() }
    }

    private var matches: [ChatSummary] {
        let words = search.split(separator: " ")
        return history.chats.filter { chat in
            words.allSatisfy { chat.title.localizedStandardContains($0) || chat.fileName.localizedStandardContains($0) }
        }
    }

    /// A chat about a file without a name yet is known only by being open here.
    private func isOwn(_ chat: ChatSummary) -> Bool {
        chats.holds(chat.id) || chat.file != nil && chat.file == chats.file
    }

    @ViewBuilder
    private func section(_ title: String, _ list: [ChatSummary], namesFile: Bool) -> some View {
        if !list.isEmpty {
            Section(title) {
                ForEach(list) { row($0, namesFile: namesFile).listRowSeparator(.hidden) }
            }
        }
    }

    private func row(_ chat: ChatSummary, namesFile: Bool) -> some View {
        HStack(spacing: 8) {
            if renamed == chat.id {
                TextField("Name", text: $newTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($isRenaming)
                    .onSubmit {
                        history.rename(chat.id, to: newTitle)
                        renamed = nil
                    }
                    .onExitCommand { renamed = nil }
                    .onAppear { isRenaming = true }
            } else {
                Button { open(chat) } label: { label(chat, namesFile: namesFile) }
                    .buttonStyle(.plain)
                    .help(chat.file ?? chat.title)
                    .accessibilityValue(chats.isReplying(chat.id) ? "Replying" : "")
                    .accessibilityAddTraits(chat.id == chats.current.id ? .isSelected : [])
                Menu("Actions for \(chat.title)", systemImage: "ellipsis") { actions(chat) }
                    .labelStyle(.iconOnly)
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
            }
        }
        .contextMenu { actions(chat) }
    }

    private func label(_ chat: ChatSummary, namesFile: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.title).lineLimit(1).truncationMode(.tail)
                HStack(spacing: 4) {
                    if namesFile {
                        Text(chat.fileName).truncationMode(.middle)
                        Text("·")
                    }
                    Text(chat.updated, format: .relative(presentation: .named)).layoutPriority(1)
                }
                .lineLimit(1)
                .font(.callout)
                .foregroundStyle(.quiet)
            }
            Spacer(minLength: 0)
            if chats.isReplying(chat.id) {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            } else if chat.id == chats.current.id {
                Image(systemName: "checkmark").foregroundStyle(.tint)
            }
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private func actions(_ chat: ChatSummary) -> some View {
        Button("Rename") {
            newTitle = chat.title
            renamed = chat.id
        }
        Button("Delete…", role: .destructive) { delete(chat) }
    }

    private func open(_ chat: ChatSummary) {
        close()
        OpenChatService.open(chat, from: chats)
    }
}
