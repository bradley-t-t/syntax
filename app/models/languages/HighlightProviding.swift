import Foundation

protocol HighlightProviding: Actor {
    func reset(text: String, language: LanguageID, revision: Int) async
    func apply(_ edit: TextEdit) async
    func highlights(in range: NSRange) async throws -> HighlightResult
}
