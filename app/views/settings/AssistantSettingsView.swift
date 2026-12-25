import SwiftUI

struct AssistantSettingsView: View {
    @AppStorage(SettingsConstants.appliesEditsKey) private var appliesEdits = false
    @State private var selected: String? = AssistantConnectionService.shared.connections.first?.id ?? AssistantProviderConstants.providers.first?.id

    @State private var isDeletingChats = false

    private let service = AssistantConnectionService.shared
    private let history = ChatHistoryService.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                list.frame(width: 210)
                Divider()
                if let provider = selected.flatMap(AssistantProviderConstants.provider) {
                    ServiceSettings(provider: provider).id(provider.id)
                }
            }
            Divider()
            HStack {
                Picker("Changes to the file", selection: $appliesEdits) {
                    Text("Wait for Apply").tag(false)
                    Text("Apply Right Away").tag(true)
                }
                .fixedSize()
                Spacer()
                Button("Delete All Chats…") { isDeletingChats = true }
                    .disabled(history.chats.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 680, height: 540)
        .task { await history.load() }
        .confirmationDialog("Delete every saved chat?", isPresented: $isDeletingChats) {
            Button("Delete All", role: .destructive) { Task { await OpenChatService.deleteAll() } }
        } message: {
            Text("You can’t undo this. Changes they made to your files stay.")
        }
    }

    private var list: some View {
        List(selection: $selected) {
            ForEach(AssistantProvider.Place.allCases, id: \.self) { place in
                Section {
                    ForEach(AssistantProviderConstants.providers.filter { $0.place == place }) { provider in
                        HStack(spacing: 8) {
                            ServiceLogo(provider: provider)
                            Text(provider.name)
                            Spacer()
                            if service.signedOut.contains(provider.id) {
                                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).accessibilityLabel("Signed Out")
                            } else if service.connection(to: provider) != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Connected")
                            }
                        }
                    }
                } header: {
                    Text(place.title).foregroundStyle(.primary.opacity(0.8))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .listStyle(.sidebar)
        .environment(\.sidebarRowSize, .small)
    }
}
