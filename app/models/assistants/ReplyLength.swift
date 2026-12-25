/// How much a model writes. The raw values are the words services use.
enum ReplyLength: String, CaseIterable, Codable, Sendable {
    case low, medium, high

    var title: String {
        switch self {
        case .low: "Short"
        case .medium: "Medium"
        case .high: "Long"
        }
    }
}
