import Foundation

/// A file or folder in the sidebar. The same object stands for the same item until it leaves the disk.
@MainActor
final class FolderNode {
    enum Contents {
        case unread, read, unreadable, missing
    }

    let url: URL
    let name: String
    let isFolder: Bool
    /// The path the disk reports changes under, with every link resolved.
    let realPath: String
    /// True for a folder that a link has led back to; opening it would repeat a folder above.
    let isLoop: Bool
    let isBehindLink: Bool
    private(set) weak var parent: FolderNode?

    var fileID: UInt64
    var children: [FolderNode] = []
    var contents = Contents.unread
    var reading: Task<Void, Never>?
    var isStale = false

    init(rootURL: URL, realPath: String) {
        url = rootURL
        name = rootURL.lastPathComponent
        isFolder = true
        self.realPath = realPath
        isLoop = false
        isBehindLink = false
        fileID = 0
    }

    init(entry: FolderEntry, parent: FolderNode) {
        url = parent.url.appending(path: entry.name, directoryHint: entry.isFolder ? .isDirectory : .notDirectory)
        name = entry.name
        isFolder = entry.isFolder
        realPath = Self.realPath(of: entry, in: parent)
        isBehindLink = parent.isBehindLink || entry.isLink
        fileID = entry.fileID
        self.parent = parent
        var ancestor: FolderNode? = entry.isFolder ? parent : nil
        while let folder = ancestor, folder.realPath != realPath {
            ancestor = folder.parent
        }
        isLoop = ancestor != nil
        if entry.isFolder, !entry.isReadable {
            contents = .unreadable
        }
    }

    var isExpandable: Bool {
        isFolder && !isLoop && contents != .unreadable && contents != .missing
    }

    func stands(for entry: FolderEntry) -> Bool {
        guard let parent else { return false }
        return name == entry.name && isFolder == entry.isFolder && realPath == Self.realPath(of: entry, in: parent)
    }

    func isInside(_ folder: FolderNode) -> Bool {
        var node: FolderNode? = self
        while let current = node {
            if current === folder { return true }
            node = current.parent
        }
        return false
    }

    func detach() {
        parent = nil
    }

    private static func realPath(of entry: FolderEntry, in parent: FolderNode) -> String {
        entry.linkTarget ?? (parent.realPath == "/" ? "" : parent.realPath) + "/" + entry.name
    }
}
