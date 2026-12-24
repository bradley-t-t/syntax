import Foundation

enum UpdateError: LocalizedError {
    case noAnswer
    case damaged
    case wrongSignature
    case needsNewerSystem(String)
    case cannotReplace

    var errorDescription: String? {
        switch self {
        case .noAnswer: "The newest version could not be reached. Check the internet connection."
        case .damaged: "The update did not arrive in one piece, so it was not installed."
        case .wrongSignature: "The update was not signed by the maker of this copy, so it was not installed."
        case .needsNewerSystem(let version): "The newest version of Syntax needs macOS \(version)."
        case .cannotReplace: "Syntax cannot replace itself where it is. Move it to the Applications folder."
        }
    }
}
