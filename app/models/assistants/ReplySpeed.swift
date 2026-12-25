/// A way to have a reply run at another speed and price than usual.
enum ReplySpeed: String, CaseIterable, Codable, Sendable {
    case fast, flex

    var title: String {
        switch self {
        case .fast: "Fast"
        case .flex: "Flex"
        }
    }

    var help: String {
        switch self {
        case .fast: "Replies arrive sooner and use more of your plan or credit."
        case .flex: "Replies cost less and may take longer, or fail when the service is busy."
        }
    }
}
