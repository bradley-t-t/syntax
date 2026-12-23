import Foundation
import Observation

@MainActor
@Observable
final class FolderModel {
    let rootURL: URL

    init(rootURL: URL) {
        self.rootURL = rootURL
    }
}
