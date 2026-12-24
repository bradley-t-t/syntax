import SwiftUI

/// Where a message is written.
struct ChatComposer: View {
    @Bindable var conversation: ChatConversation
    let focusCount: Int

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let lines = conversation.selection { SelectionNote(lines: lines) }
            TextField("Ask about this file, or ask for a change", text: $conversation.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...10)
                .focused($isFocused)
                .onKeyPress(.return, phases: .down, action: pressReturn)
            HStack(spacing: 8) {
                ModelPicker()
                Spacer(minLength: 0)
                if conversation.isReplying {
                    button("Stop", symbol: "stop.circle.fill") { conversation.stop() }
                } else {
                    button("Send", symbol: "arrow.up.circle.fill") { conversation.sendDraft() }
                        .disabled(conversation.draft.allSatisfy(\.isWhitespace))
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isFocused ? AnyShapeStyle(.tint.opacity(0.6)) : AnyShapeStyle(.separator)) }
        .onChange(of: focusCount) { isFocused = true }
    }

    private func button(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.title2)
            .foregroundStyle(.tint)
            .help(title)
    }

    /// Return sends. With Shift or Option it starts a new line.
    private func pressReturn(_ press: KeyPress) -> KeyPress.Result {
        // Return also ends a word being composed in Japanese or Chinese.
        if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return .ignored }
        if press.modifiers.isDisjoint(with: [.shift, .option]) {
            conversation.sendDraft()
        } else {
            NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
        }
        return .handled
    }
}
