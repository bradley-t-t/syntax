/// One piece of a reply as it arrives.
enum AssistantEvent: Sendable {
    case thinking
    case text(String)
    /// Something to tell the user about a reply that is otherwise fine.
    case note(String)
    /// The reply ended before the model was done. Holds the reason to show.
    case cutShort(String)
}
