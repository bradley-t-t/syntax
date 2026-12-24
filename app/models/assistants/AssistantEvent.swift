/// One piece of a reply as it arrives.
enum AssistantEvent: Sendable {
    case thinking
    case text(String)
    /// The reply ended before the model was done. Holds the reason to show.
    case cutShort(String)
}
