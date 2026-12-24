/// One line of a change as a card shows it.
struct ChangedLine: Identifiable, Sendable {
    enum Kind: Sendable {
        case same, removed, added

        var mark: String {
            switch self {
            case .same: " "
            case .removed: "−"
            case .added: "+"
            }
        }
    }

    let id: Int
    let kind: Kind
    let text: String
}
