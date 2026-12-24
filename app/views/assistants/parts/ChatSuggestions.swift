import SwiftUI

/// Ready-made questions for a conversation that has not started.
struct ChatSuggestions: View {
    let conversation: ChatConversation

    private struct Suggestion: Identifiable {
        let title: String
        let symbol: String
        /// Goes before "this file" or "the selected lines".
        let request: String

        var id: String { title }
    }

    private static let forCode = [
        Suggestion(title: "Explain", symbol: "text.bubble", request: "Explain"),
        Suggestion(title: "Find Problems", symbol: "ladybug", request: "Look for mistakes and suggest fixes in"),
        Suggestion(title: "Simplify", symbol: "wand.and.sparkles", request: "Without changing what it does, simplify"),
    ]

    private static let forProse = [
        Suggestion(title: "Summarize", symbol: "text.bubble", request: "Summarize"),
        Suggestion(title: "Fix Spelling and Grammar", symbol: "textformat.abc.dottedunderline", request: "Fix the spelling and grammar in"),
        Suggestion(title: "Make It Shorter", symbol: "arrow.down.right.and.arrow.up.left", request: "Without losing anything important, shorten"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(conversation.fileName).font(.headline).lineLimit(1).truncationMode(.middle)
            Text(conversation.isFileEmpty ? "Say what to write, and it goes into the file." : "Ask a question, or describe a change.")
                .foregroundStyle(.quiet)
            if !conversation.isFileEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(conversation.isProse ? Self.forProse : Self.forCode) { suggestion in
                        Button {
                            conversation.send("\(suggestion.request) \(conversation.selection == nil ? "this file" : "the selected lines").")
                        } label: {
                            Label { Text(suggestion.title) } icon: { Image(systemName: suggestion.symbol).frame(width: 18) }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
