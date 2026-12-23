import Observation

@MainActor
@Observable
final class StatusBarModel {
    var position = CursorPosition(line: 1, column: 1)
    var language: LanguageID = .plainText
    var lineEnding: LineEnding = .lf
    var hasBOM = false

    /// Called when the user picks a value in the status bar.
    @ObservationIgnored var onSelectLanguage: ((LanguageID) -> Void)?
    @ObservationIgnored var onSelectLineEnding: ((LineEnding) -> Void)?
}
