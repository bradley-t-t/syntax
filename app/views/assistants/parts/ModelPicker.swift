import SwiftUI

/// The model that answers, and a list with a search field to choose another.
struct ModelPicker: View {
    @State private var isOpen = false
    @State private var search = ""
    @FocusState private var isSearching: Bool

    private let service = AssistantConnectionService.shared

    var body: some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: 4) {
                Text(service.model?.title ?? "Choose a Model").lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .foregroundStyle(.quiet)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Choose the model that answers")
        .accessibilityLabel("Model: \(service.model?.title ?? "none")")
        .popover(isPresented: $isOpen, arrowEdge: .top) { list }
    }

    private var list: some View {
        VStack(spacing: 0) {
            TextField("Search Models", text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($isSearching)
                .onSubmit { if let first = service.connections.lazy.flatMap(matches).first { choose(first) } }
                .padding(10)
            Divider()
            List {
                ForEach(service.connections) { connection in
                    let models = matches(connection)
                    if !models.isEmpty {
                        Section(AssistantProviderConstants.provider(connection.id)?.name ?? connection.id) {
                            ForEach(models) { row($0).listRowSeparator(.hidden) }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if service.connections.allSatisfy({ matches($0).isEmpty }) { Text("No models found.").foregroundStyle(.quiet) }
            }
            Divider()
            Button("Set Up Services…") {
                isOpen = false
                SettingsWindowController.shared.show(.assistant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .buttonStyle(.link)
            .padding(10)
        }
        .frame(width: 300, height: 340)
        .onAppear { isSearching = true }
        .onDisappear { search = "" }
        .task { await service.refreshModels() }
    }

    private func row(_ model: AssistantModel) -> some View {
        Button { choose(model) } label: {
            HStack {
                Text(model.title).lineLimit(1).truncationMode(.middle)
                Spacer()
                if model.id == service.model?.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(model.name.isEmpty ? model.title : model.name)
        .accessibilityAddTraits(model.id == service.model?.id ? .isSelected : [])
    }

    private func matches(_ connection: AssistantConnection) -> [AssistantModel] {
        let words = search.split(separator: " ")
        return connection.models.filter { model in
            words.allSatisfy { model.title.localizedStandardContains($0) || model.name.localizedStandardContains($0) }
        }
    }

    private func choose(_ model: AssistantModel) {
        service.model = model
        isOpen = false
    }
}
