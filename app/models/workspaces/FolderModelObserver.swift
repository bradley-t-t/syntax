import Foundation

@MainActor
protocol FolderModelObserver: AnyObject {
    /// `removed` counts in the old children, `inserted` in the new ones, which are already in place.
    func folder(_ node: FolderNode, didRemove removed: IndexSet, insert inserted: IndexSet)
    /// The folder became readable, unreadable or missing, or was read for the first time.
    func folderDidChangeContents(_ node: FolderNode)
}
