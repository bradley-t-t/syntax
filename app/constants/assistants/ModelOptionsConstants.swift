/// What the models of services that do not say so themselves let a user change, from each service's documentation.
enum ModelOptionsConstants {
    private struct Rule {
        /// How the names of the models begin.
        let names: [String]
        let options: ModelOptions

        init(_ names: String..., efforts: [ReplyEffort] = [], usual: ReplyEffort? = nil, speeds: [ReplySpeed] = [], length: Bool = false, temperature: Bool = false) {
            self.names = names
            options = ModelOptions(efforts: efforts, usualEffort: usual, speeds: speeds, hasLength: length, hasTemperature: temperature)
        }
    }

    private static let rules: [String: [Rule]] = [
        "openai": [
            Rule("gpt-6.3", "gpt-6.2", efforts: [.low, .medium, .high, .xhigh], speeds: [.fast], length: true),
            Rule("gpt-6.1-sol", efforts: [.low, .medium, .high, .xhigh], usual: .medium, speeds: [.fast, .flex], length: true),
            Rule("gpt-6", efforts: [.low, .medium, .high, .xhigh], speeds: [.fast, .flex], length: true),
            Rule("gpt-6-sol", "gpt-6-luna", "gpt-5.6", "gpt-5.5", efforts: [.none, .low, .medium, .high, .xhigh], usual: .medium, speeds: [.fast, .flex], length: true),
            Rule("gpt-6.1-terra", "gpt-5.4", "gpt-5.2", efforts: [.none, .low, .medium, .high, .xhigh], speeds: [.fast, .flex], length: true),
            Rule("gpt-5.1", efforts: [.none, .low, .medium, .high], speeds: [.fast, .flex], length: true),
            Rule("gpt-5", efforts: [.minimal, .low, .medium, .high], speeds: [.fast, .flex], length: true),
            Rule("gpt-5.4-nano-2026-03-17", efforts: [.none, .low, .medium, .high, .xhigh], speeds: [.flex], length: true),
            Rule("gpt-5-nano-2025-08-07", efforts: [.minimal, .low, .medium, .high], speeds: [.flex], length: true),
            Rule("o3", "o4-mini", efforts: [.low, .medium, .high], usual: .medium, speeds: [.fast, .flex]),
            Rule("o1", efforts: [.low, .medium, .high], usual: .medium),
            Rule("gpt-4.1", "gpt-4o", speeds: [.fast], temperature: true),
            Rule("gpt-3.5", "gpt-4", temperature: true),
        ],
        "gemini": [
            Rule("gemini-helium", efforts: [.minimal, .low, .medium, .high, .xhigh], speeds: [.fast, .flex]),
            Rule("gemini-4-neon", "gemini-4-hydrogen", efforts: [.low, .medium, .high, .xhigh], speeds: [.fast, .flex]),
            Rule("gemini-4", efforts: [.low, .medium, .high], speeds: [.fast, .flex]),
            Rule("gemini-3-flash", "gemini-3.1-flash-lite", "gemini-3.6-flash", efforts: [.minimal, .low, .medium, .high], speeds: [.fast, .flex]),
            Rule("gemini-3.5-flash-lite", efforts: [.minimal, .low, .medium, .high], usual: .minimal, speeds: [.fast, .flex]),
            Rule("gemini-3", efforts: [.low, .medium, .high], speeds: [.fast, .flex]),
            Rule("gemini-2.5-flash-lite", efforts: [.none, .minimal, .low, .medium, .high]),
            Rule("gemini-2.5-flash", efforts: [.none, .low, .medium, .high]),
            Rule("gemini-2.5-pro", efforts: [.low, .medium, .high]),
        ],
        "grok": [
            Rule("grok-4.7", "grok-4.6", efforts: [.low, .medium, .high, .xhigh], usual: .high),
            Rule("grok-4.5", efforts: [.low, .medium, .high], usual: .high),
            Rule("grok-4.3", efforts: [.none, .low, .medium], usual: .low),
        ],
        "mistral": [
            Rule("mistral-large-4", efforts: [.low, .medium, .high], usual: .high, temperature: true),
            Rule("mistral-small-2603", "mistral-small-4", "mistral-medium-3-5", efforts: [.none, .high], temperature: true),
            Rule("zai-glm-5-3", efforts: [.low, .high, .max]),
            Rule("", temperature: true),
        ],
        "deepseek": [Rule("deepseek", efforts: [.none, .low, .high, .max], usual: .high)],
        "groq": [
            Rule("openai/gpt-oss", efforts: [.low, .medium, .high], speeds: [.flex], temperature: true),
            Rule("qwen/qwen3.8", efforts: [.none, .low, .medium, .high], speeds: [.flex], temperature: true),
            Rule("meta-models/muse-spark", efforts: [.low, .medium, .high, .xhigh], usual: .xhigh, speeds: [.flex], temperature: true),
            Rule("", speeds: [.flex], temperature: true),
        ],
        "lmstudio": [Rule("", temperature: true)],
        "llamacpp": [Rule("", temperature: true)],
        "ollama": [Rule("", temperature: true)],
        "custom": [Rule("", temperature: true)],
    ]

    /// Parts of the names of OpenAI's models that have fixed settings.
    private static let fixed = ["chat-latest", "-pro", "codex", "search"]

    /// Anthropic's models that can answer faster at a higher price.
    private static let fastClaudeModels = ["claude-fable-5-2", "claude-mythos-5-2", "claude-opus-5-5"]

    static func isFastClaudeModel(_ name: String) -> Bool {
        fastClaudeModels.contains { name.hasPrefix($0) }
    }

    static func options(of name: String, from provider: String) -> ModelOptions {
        let name = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
        if provider == "openai", fixed.contains(where: name.contains) { return ModelOptions() }
        let matches = (rules[provider] ?? []).flatMap { rule in rule.names.filter(name.hasPrefix).map { (length: $0.count, options: rule.options) } }
        return matches.max { $0.length < $1.length }?.options ?? ModelOptions()
    }
}
