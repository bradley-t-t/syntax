import SwiftUI

/// Sets up one AI service.
struct ServiceSettings: View {
    let provider: AssistantProvider

    @State private var address = ""
    @State private var key = ""
    @State private var problem: String?
    @State private var isConnecting = false
    @State private var isSigningIn = false

    private let service = AssistantConnectionService.shared

    var body: some View {
        let connection = service.connection(to: provider)
        Form {
            Section {
                if let connection {
                    LabeledContent("Status") {
                        if isSignedOut {
                            Label("Signed Out", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
                        } else {
                            Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                    LabeledContent("Models", value: connection.models.count.formatted())
                    if provider.place == .local { LabeledContent("Address", value: connection.address) }
                } else {
                    if provider.place == .local {
                        TextField("Address", text: $address, prompt: Text("http://localhost:8080/v1"))
                    }
                    if asksForKey {
                        SecureField(provider.place == .cloud ? "API key" : "API key (optional)", text: $key)
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        ServiceLogo(provider: provider)
                        Text(provider.name).font(.title3.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    Text(provider.help).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.bottom, 4)
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(note)
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).textSelection(.enabled)
                    }
                    buttons(isConnected: connection != nil)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $isSigningIn) { SignInSheet(provider: provider) { problem = nil } }
        .task { await service.refreshModels(of: provider) }
        .onAppear { address = provider.place == .local ? provider.address : "" }
    }

    private var isSignedOut: Bool { service.signedOut.contains(provider.id) }

    private var asksForKey: Bool { provider.place == .cloud || provider.id == "custom" }

    private var isReady: Bool {
        provider.place == .cloud ? !trimmedKey.isEmpty : provider.place == .app || !address.isEmpty
    }

    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var note: String {
        guard provider.place == .local else {
            return "When you send a message, the open file goes to \(provider.company ?? provider.name)."
                + (provider.place == .cloud ? " Your key is kept in your Mac’s keychain." : "")
        }
        guard let url = URL(string: service.connection(to: provider)?.address ?? address), let host = url.host(), !host.isEmpty else {
            return "When you send a message, the open file goes to this address."
        }
        if ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host) { return "The open file stays on this Mac." }
        return "When you send a message, the open file goes to \(host)." + (url.scheme == "http" ? " This address is not encrypted." : "")
    }

    private func buttons(isConnected: Bool) -> some View {
        HStack {
            if isConnected {
                if isSignedOut { Button("Sign In…") { isSigningIn = true }.buttonStyle(.borderedProminent) }
                Button("Disconnect", role: .destructive, action: disconnect)
            } else {
                Button("Connect", action: connect)
                    .buttonStyle(.borderedProminent)
                    .disabled(!isReady || isConnecting)
                if isConnecting { ProgressView().controlSize(.small) }
                if let page = provider.keyPage.flatMap(URL.init(string:)) {
                    Spacer()
                    Link("Get a Key", destination: page)
                }
            }
        }
    }

    private func connect() {
        isConnecting = true
        problem = nil
        Task {
            do {
                let address = provider.place == .local ? address.trimmingCharacters(in: .whitespaces) : provider.address
                try await service.connect(to: provider, address: address, key: trimmedKey)
                key = ""
            } catch AssistantError.signedOut where provider.place == .app {
                isSigningIn = true
            } catch let error as URLError where [.cannotConnectToHost, .cannotFindHost].contains(error.code) {
                problem = AssistantError.unreachable(host: error.failingURL?.host() ?? provider.name).localizedDescription
            } catch {
                problem = error.localizedDescription
            }
            isConnecting = false
        }
    }

    private func disconnect() {
        do {
            try service.disconnect(from: provider)
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
