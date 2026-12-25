import SwiftUI

struct AssistantSettingsView: View {
    @AppStorage(SettingsConstants.appliesEditsKey) private var appliesEdits = false
    @State private var selected: String? = AssistantConnectionService.shared.connections.first?.id ?? AssistantProviderConstants.providers.first?.id

    private let service = AssistantConnectionService.shared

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
            Picker("Changes to the file", selection: $appliesEdits) {
                Text("Wait for Apply").tag(false)
                Text("Apply Right Away").tag(true)
            }
            .fixedSize()
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 680, height: 540)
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
