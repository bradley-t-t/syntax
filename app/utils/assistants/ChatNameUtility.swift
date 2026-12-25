import Foundation

enum ChatNameUtility {
    private static let wordLimit = 4
    private static let lengthLimit = 60
    /// The newest messages say what a chat is about now, and the start of each is enough for that.
    private static let messageLimit = 6
    private static let excerptLimit = 800

    /// What a model is asked, with the name the chat has when a model gave it.
    static func question(about messages: [ChatMessage], named name: String?) -> String {
        let excerpts = messages.filter { !$0.text.isEmpty }.suffix(messageLimit).map {
            ($0.isUser ? "User: " : "Assistant: ") + $0.text.prefix(excerptLimit)
        }
        var lines = ["<conversation>", excerpts.joined(separator: "\n\n"), "</conversation>"]
        if let name { lines.append("The conversation is named “\(name)”. Answer with that same name if it still fits.") }
        lines.append("Name the conversation.")
        return lines.joined(separator: "\n")
    }

    /// The name in a model's answer. Nil when the answer is something else, such as a sentence.
    static func name(from answer: String) -> String? {
        // Some local models write their thoughts into the answer.
        let answer = answer.components(separatedBy: "</think>").last ?? answer
        let lines = answer.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count == 1 else { return nil }
        var name = lines[0].trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’`* "))
        if name.hasSuffix(".") { name.removeLast() }
        let words = name.split(separator: " ").filter { $0.contains { $0.isLetter || $0.isNumber } }
        guard !words.isEmpty, words.count <= wordLimit, name.count <= lengthLimit else { return nil }
        return name
    }
}
