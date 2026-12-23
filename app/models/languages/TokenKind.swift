enum TokenKind: String, CaseIterable, Sendable {
    case keyword, type, function, variable, property, string, number, constant
    case comment, tag, attribute, heading, emphasis, link, code, punctuation
}
