import Foundation
import Grammars
import SwiftTreeSitter

final class LanguageRegistry: Sendable {
    static let shared = LanguageRegistry()

    func configuration(for language: LanguageID) throws -> LanguageConfiguration {
        throw CocoaError(.featureUnsupported)
    }
}
