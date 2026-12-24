enum AssistantProviderConstants {
    static let providers = [
        AssistantProvider(
            id: "claude", name: "Claude", kind: .messages, place: .cloud, help: "Claude models from Anthropic.",
            address: "https://api.anthropic.com/v1", company: "Anthropic", keyPage: "https://platform.claude.com/settings/keys"
        ),
        AssistantProvider(
            id: "openai", name: "OpenAI", kind: .completions, place: .cloud, help: "GPT models from OpenAI.",
            address: "https://api.openai.com/v1", keyPage: "https://platform.openai.com/api-keys"
        ),
        AssistantProvider(
            id: "gemini", name: "Google Gemini", kind: .completions, place: .cloud, help: "Gemini models from Google.",
            address: "https://generativelanguage.googleapis.com/v1beta/openai", company: "Google",
            keyPage: "https://aistudio.google.com/apikey"
        ),
        AssistantProvider(
            id: "grok", name: "Grok", kind: .completions, place: .cloud, help: "Grok models from xAI.",
            address: "https://api.x.ai/v1", company: "xAI", keyPage: "https://console.x.ai"
        ),
        AssistantProvider(
            id: "mistral", name: "Mistral", kind: .completions, place: .cloud, help: "Models from Mistral AI.",
            address: "https://api.mistral.ai/v1", keyPage: "https://console.mistral.ai/api-keys"
        ),
        AssistantProvider(
            id: "deepseek", name: "DeepSeek", kind: .completions, place: .cloud, help: "Models from DeepSeek.",
            address: "https://api.deepseek.com/v1", keyPage: "https://platform.deepseek.com/api_keys"
        ),
        AssistantProvider(
            id: "groq", name: "Groq", kind: .completions, place: .cloud, help: "Open models, run by Groq.",
            address: "https://api.groq.com/openai/v1", keyPage: "https://console.groq.com/keys"
        ),
        AssistantProvider(
            id: "openrouter", name: "OpenRouter", kind: .completions, place: .cloud, help: "Models from many companies, with one key.",
            address: "https://openrouter.ai/api/v1", keyPage: "https://openrouter.ai/settings/keys"
        ),
        AssistantProvider(
            id: "claude-code", name: "Claude Code", kind: .claudeCode, place: .app,
            help: "Uses the Claude Code command on this Mac and the account it is signed in to.", address: "claude", company: "Anthropic"
        ),
        AssistantProvider(
            id: "codex", name: "Codex", kind: .codex, place: .app,
            help: "Uses the Codex command on this Mac and the ChatGPT account it is signed in to.", address: "codex", company: "OpenAI"
        ),
        AssistantProvider(
            id: "ollama", name: "Ollama", kind: .completions, place: .local, help: "Models you downloaded with Ollama.",
            address: "http://localhost:11434/v1"
        ),
        AssistantProvider(
            id: "lmstudio", name: "LM Studio", kind: .completions, place: .local,
            help: "Models in LM Studio. Start its server in the Developer tab first.", address: "http://localhost:1234/v1"
        ),
        AssistantProvider(
            id: "llamacpp", name: "llama.cpp", kind: .completions, place: .local, help: "The model that llama-server is running.",
            address: "http://localhost:8080/v1"
        ),
        AssistantProvider(
            id: "custom", name: "Other Server", kind: .completions, place: .local,
            help: "Any server that speaks the OpenAI API, on this Mac or another computer."
        ),
    ]

    static func provider(_ id: String) -> AssistantProvider? {
        providers.first { $0.id == id }
    }

    /// Parts of the names of models that do not chat.
    static let otherUses = [
        "embed", "tts", "whisper", "dall-e", "moderation", "image", "imagen", "veo", "audio", "realtime", "transcribe", "sora",
        "babbage", "davinci", "ocr", "aqa", "guard", "rerank", "lyria",
    ]
}
