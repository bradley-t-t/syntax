import SwiftUI

struct ChatMessageRow: View {
    let message: ChatMessage
    let conversation: ChatConversation
    let isLast: Bool

    var body: some View {
        if message.isUser { question } else { reply }
    }

    private var question: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if let lines = message.selection { SelectionNote(lines: lines) }
            Text(message.text)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.18), in: .rect(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 32)
    }

    private var reply: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(message.parts.indices, id: \.self) { index in
                switch message.parts[index] {
                case .text(let text):
                    Text(ReplyTextUtility.attributed(text)).textSelection(.enabled).lineSpacing(2)
                case .code(let code): CodeBlock(code: code)
                case .edit(let edit, let isComplete):
                    EditCard(
                        edit: edit, isComplete: isComplete, state: message.state(ofPart: index),
                        apply: { conversation.apply(index, in: message.id) },
                        discard: { conversation.discard(index, in: message.id) },
                        undo: { conversation.undo(index, in: message.id) }
                    )
                }
            }
            if isWorking, message.parts.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(message.isThinking ? "Thinking…" : "Waiting for a reply…").foregroundStyle(.quiet)
                }
            }
            if !isWorking, message.waitingEdits.count > 1 {
                Button("Apply All \(message.waitingEdits.count) Changes") { conversation.applyAll(in: message.id) }
            }
            if let note = message.note { Text(note).font(.callout).foregroundStyle(.quiet).textSelection(.enabled) }
            if let problem = message.problem { note(problem) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isWorking: Bool { isLast && conversation.isReplying }

    private func note(_ problem: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(problem, systemImage: "exclamationmark.circle")
                .foregroundStyle(.quiet)
                .textSelection(.enabled)
            if isLast, !conversation.isReplying {
                HStack {
                    if message.needsSignIn { Button("Sign In…") { conversation.askToSignIn() } }
                    Button("Try Again") { conversation.retry() }
                }
                .controlSize(.small)
            }
        }
    }
}
