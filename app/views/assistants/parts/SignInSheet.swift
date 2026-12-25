import SwiftUI

/// Signs in to a service that is set up but turned the user away, or takes a new key for it.
struct SignInSheet: View {
    let provider: AssistantProvider
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var problem: String?
    @State private var signingIn: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 12) {
            ServiceLogo(provider: provider, size: 36)
            Text(isProgram ? "Sign In to \(provider.name)" : "New Key for \(provider.name)").font(.title3.weight(.semibold))
            Text(explanation).fixedSize(horizontal: false, vertical: true)
            if !isProgram {
                SecureField("API key", text: $key).textFieldStyle(.roundedBorder).onSubmit(signIn)
                if let page = provider.keyPage.flatMap(URL.init(string:)) { Link("Get a Key", destination: page) }
            }
            if signingIn != nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(isProgram ? "Waiting for your browser…" : "Connecting…")
                }
            } else if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isProgram ? "Sign In" : "Connect", action: signIn)
                    .keyboardShortcut(.defaultAction)
                    .disabled(signingIn != nil || !isReady)
            }
            .controlSize(.large)
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 340)
        .onDisappear { signingIn?.cancel() }
    }

    private var isProgram: Bool { provider.place == .app }

    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isReady: Bool { isProgram || !trimmedKey.isEmpty }

    private var explanation: String {
        isProgram
            ? "Your browser opens so you can sign in to your \(provider.company ?? provider.name) account."
            : "\(provider.name) did not accept the key it was given. Paste a new one."
    }

    private func signIn() {
        guard signingIn == nil, isReady else { return }
        problem = nil
        signingIn = Task {
            do {
                try await AssistantConnectionService.shared.signIn(to: provider, key: trimmedKey)
                guard !Task.isCancelled else { return }
                NSApp.activate()
                dismiss()
                onDone()
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
            signingIn = nil
        }
    }
}
