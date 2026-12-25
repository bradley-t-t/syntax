import Foundation

struct ChatMessage: Identifiable, Sendable {
    let id = UUID()
    let isUser: Bool
    var text: String
    /// The lines that were selected when the user sent this.
    var selection: ClosedRange<Int>?
    /// What a reply is made of.
    var parts: [ReplyPart] = []
    /// By place in `parts`. An edit without a state is waiting.
    var edits: [Int: FileEdit.State] = [:]
    var isThinking = false
    var problem: String?
    var note: String?
    /// True when signing in would solve the problem.
    var needsSignIn = false

    func state(ofPart index: Int) -> FileEdit.State {
        edits[index] ?? .waiting
    }

    var waitingEdits: [Int] {
        parts.indices.filter { index in
            guard case .edit(_, isComplete: true) = parts[index], case .waiting = state(ofPart: index) else { return false }
            return true
        }
    }
}
