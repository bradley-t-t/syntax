import Observation

/// What the assistant beside one window shows.
@MainActor
@Observable
final class AssistantPanel {
    /// Nil while no file is open.
    var conversation: ChatConversation?
    /// Raised to put the keyboard in the message field.
    var focusCount = 0
}
