import SwiftUI

/// The model that answers, a list with a search field to choose another, and what can be changed about its replies.
struct ModelPicker: View {
    @State private var isOpen = false
    @State private var search = ""
    @FocusState private var isSearching: Bool

    private let service = AssistantConnectionService.shared

    var body: some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: 4) {
                Text(service.model?.title ?? "Choose a Model").lineLimit(1).truncationMode(.middle)
                if let summary { Text(summary).lineLimit(1).foregroundStyle(Color(nsColor: .linkColor)) }
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .foregroundStyle(.quiet)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(summary.map { "\(service.model?.title ?? ""): \($0)" } ?? "Choose the model that answers, and how it answers")
        .accessibilityLabel("Model: \(service.model?.title ?? "none")\(summary.map { ", " + $0 } ?? "")")
        .popover(isPresented: $isOpen, arrowEdge: .top) { list }
        .task { await service.refreshModels() }
    }

    /// What the user chose for this model, without what is left as usual.
    private var summary: String? {
        let choices = service.modelChoices
        let effort = choices.effort.flatMap { effort in
            service.model?.options.map { $0.isSwitch || effort == .none ? "Thinking " + $0.title(of: effort) : effort.title }
        }
        let temperature = choices.temperature.map { "Temperature " + $0.formatted(.number.precision(.fractionLength(1))) }
        // An effort can be medium too.
        let length = choices.length.map { $0 == .medium ? "Medium Length" : $0.title }
        let parts = [effort, choices.speed?.title, length, temperature].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var list: some View {
        VStack(spacing: 0) {
            TextField("Search Models", text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($isSearching)
                .onSubmit {
                    if !search.isEmpty, let first = service.connections.lazy.flatMap(matches).first { service.model = first }
                }
                .padding(10)
            Divider()
            ScrollViewReader { reader in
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
                .frame(height: 250)
                .overlay {
                    if service.connections.allSatisfy({ matches($0).isEmpty }) { Text("No models found.").foregroundStyle(.quiet) }
                }
                .task {
                    // The list has no rows to scroll to until it has been drawn.
                    try? await Task.sleep(for: .milliseconds(50))
                    if let model = service.model { reader.scrollTo(model.id, anchor: .center) }
                }
            }
            if let model = service.model, let options = model.options, !options.isEmpty {
                Divider()
                ReplySettings(title: model.title, options: options)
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
        .frame(width: 300)
        .onAppear { isSearching = true }
        .onDisappear { search = "" }
        .task { await service.refreshModels() }
    }

    /// The list stays open, so the settings of the chosen model are at hand.
    private func row(_ model: AssistantModel) -> some View {
        Button { service.model = model } label: {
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
}
