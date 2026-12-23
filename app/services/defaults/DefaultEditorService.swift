@MainActor
final class DefaultEditorService {
    static let shared = DefaultEditorService()

    /// True when every type in the default group opens in Syntax.
    var isDefaultEditor: Bool { false }

    func makeDefaultEditor() async {}
}
