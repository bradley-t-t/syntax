import Foundation

actor TreeSitterHighlighter: HighlightProviding {
    private var revision = 0

    func reset(text: String, language: LanguageID, revision: Int) async {
        self.revision = revision
    }

    func apply(_ edit: TextEdit) async {
        revision = edit.revision
    }

    func highlights(in range: NSRange) async throws -> HighlightResult {
        HighlightResult(spans: [], range: range, revision: revision)
    }
}
