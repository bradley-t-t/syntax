import SwiftUI

/// Shown until a service is connected. What already runs on this Mac needs one click.
struct AssistantSetup: View {
    @State private var ready: [AssistantProvider] = []
    @State private var problem: String?
    @State private var signIn: AssistantProvider?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(.tint)
            Text("Connect an AI").font(.title3.weight(.semibold))
            Text("Ask about the open file and have it edited for you. Use a service you already have, or a model on your own computer.")
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                ForEach(ready) { provider in
                    Button { connect(provider) } label: {
                        HStack(spacing: 8) {
                            ServiceLogo(provider: provider)
                            Text("Use \(provider.name)")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .help(provider.help)
                }
                Button { SettingsWindowController.shared.show(.assistant) } label: {
                    Text(ready.isEmpty ? "Choose a Service…" : "Choose Another Service…").frame(maxWidth: .infinity)
                }
            }
            .controlSize(.large)
            .frame(maxWidth: 240)
            .padding(.top, 4)
            if let problem { Text(problem).font(.callout).foregroundStyle(.quiet) }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $signIn) { SignInSheet(provider: $0) {} }
        .task { ready = await AssistantConnectionService.shared.ready() }
    }

    private func connect(_ provider: AssistantProvider) {
        Task {
            do {
                try await AssistantConnectionService.shared.connect(to: provider, address: provider.address, key: "")
            } catch AssistantError.signedOut where provider.place == .app {
                signIn = provider
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
