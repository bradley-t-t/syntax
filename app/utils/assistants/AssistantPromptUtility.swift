enum AssistantPromptUtility {
    static func describe(_ file: FileExcerpt) -> String {
        var lines = ["The open file is \(file.name), written in \(file.language)."]
        if let part = file.part {
            lines.append("It is long, so only lines \(part.lowerBound) to \(part.upperBound) follow.")
        }
        lines += ["<file>", file.text.replacing("\r\n", with: "\n"), "</file>"]
        if let selection = file.selection {
            lines.append("The user has selected lines \(selection.lowerBound) to \(selection.upperBound) and is asking about those.")
        }
        return lines.joined(separator: "\n")
    }

    /// The whole request as one text, for a program that takes only that.
    static func transcript(_ request: AssistantRequest) -> String {
        guard request.turns.count > 1, let last = request.turns.last else {
            return request.file + "\n\n" + (request.turns.last?.text ?? "")
        }
        let earlier = request.turns.dropLast().map { ($0.isUser ? "User: " : "Assistant: ") + $0.text }
        return ([request.file, "The conversation so far:"] + earlier + ["Answer this message from the user:", last.text]).joined(separator: "\n\n")
    }
}
