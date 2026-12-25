/// UserDefaults keys.
enum SettingsConstants {
    /// Double, in points. 13 when unset.
    static let textSizeKey = "textSize"
    /// Bool. When unset, only Markdown and plain text wrap.
    static let wrapLinesKey = "wrapLines"
    /// Bool. True when unset.
    static let showSidebarKey = "showSidebarInNewWindows"
    /// Bool. True when unset.
    static let showAssistantKey = "showAssistantInNewWindows"
    /// Bool. True when unset.
    static let updatesKey = "installsUpdates"
    /// String, the id of a theme.
    static let themeKey = "theme"
    /// String, a raw value of `AppearanceMode`. Follows the system when unset.
    static let appearanceKey = "appearance"
    /// Bool. False when unset, so every change waits to be applied.
    static let appliesEditsKey = "assistantAppliesEdits"
    /// Data, the connected AI services as JSON. Their keys are in the keychain.
    static let connectionsKey = "assistantConnections"
    /// Data, the model in use as JSON.
    static let modelKey = "assistantModel"
    /// Data, what the user chose for each model's replies as JSON.
    static let choicesKey = "assistantChoices"
}
