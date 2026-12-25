/// How long a model thinks before it answers. The raw values are the words services use.
enum ReplyEffort: String, CaseIterable, Codable, Sendable {
    case none, minimal, low, medium, high, xhigh, max

    var title: String {
        switch self {
        case .none: "Off"
        case .minimal: "Minimal"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Extra High"
        case .max: "Max"
        }
    }
}
