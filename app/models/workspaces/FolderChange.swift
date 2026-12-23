import Foundation

struct FolderChange: Sendable {
    /// The folder whose contents changed, with every link resolved.
    let path: String
    /// True when anything below the folder may have changed too.
    let isRecursive: Bool
}
