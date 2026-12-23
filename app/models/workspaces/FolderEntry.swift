import Foundation

/// One item in a folder, as the disk lists it.
struct FolderEntry: Sendable {
    let name: String
    let isFolder: Bool
    let isReadable: Bool
    /// Changes when a folder is replaced by another of the same name.
    let fileID: UInt64
    let isLink: Bool
    /// Where a link to a folder leads, with every link resolved.
    let linkTarget: String?
}
