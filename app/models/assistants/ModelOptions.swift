/// What a user can change about one model's replies. Empty for a model that has nothing to change.
struct ModelOptions: Codable, Hashable, Sendable {
    /// How a Claude model is told not to think.
    enum ThinkingOff: String, Codable, Sendable {
        case disabled, between_tools
    }

    /// From the least to the most.
    var efforts: [ReplyEffort] = []
    /// The effort the model uses when none is chosen, where that is known.
    var usualEffort: ReplyEffort?
    var speeds: [ReplySpeed] = []
    var hasLength = false
    var hasTemperature = false
    var thinkingOff: ThinkingOff?
    /// Whether a Claude model decides by itself how much to think.
    var hasAdaptiveThinking = false

    var isEmpty: Bool { efforts.isEmpty && speeds.isEmpty && !hasLength && !hasTemperature }

    /// True for a model that only thinks or does not think, without levels.
    var isSwitch: Bool { efforts.count == 2 && efforts.contains(.none) }

    func title(of effort: ReplyEffort) -> String {
        isSwitch && effort != .none ? "On" : effort.title
    }
}
