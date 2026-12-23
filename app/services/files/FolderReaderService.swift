import Foundation

/// Lists folders. Reads the disk directly because one pass gives names, kinds and identities.
enum FolderReaderService {
    enum Failure: Error {
        case missing, unreadable
    }

    /// Changes whenever something is added to the folder or taken from it, and whenever the folder itself is moved or renamed.
    struct Stamp: Equatable {
        let fileID: UInt64
        private let seconds: Int
        private let nanoseconds: Int

        fileprivate init(_ status: stat) {
            fileID = status.st_ino
            seconds = status.st_ctimespec.tv_sec
            nanoseconds = status.st_ctimespec.tv_nsec
        }
    }

    private static let hidden: Set<String> = [".", "..", ".git", ".DS_Store"]

    /// Folders first, then by name with numbers in order. Runs off the main thread.
    nonisolated static func sortedEntries(at path: String) async -> Result<[FolderEntry], Failure> {
        entries(at: path).map { entries in
            entries.sorted { a, b in
                if a.isFolder != b.isFolder { return a.isFolder }
                let order = a.name.localizedStandardCompare(b.name)
                return order == .orderedSame ? a.name < b.name : order == .orderedAscending
            }
        }
    }

    /// In the disk's order, without .git, .DS_Store, or anything that is not a file, folder or link.
    nonisolated static func entries(at path: String) -> Result<[FolderEntry], Failure> {
        guard let folder = opendir(path) else { return .failure(failure()) }
        defer { closedir(folder) }
        var entries: [FolderEntry] = []
        while true {
            errno = 0
            guard let item = readdir(folder) else { break }
            let name = withUnsafePointer(to: &item.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(item.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            if hidden.contains(name) { continue }
            if let entry = entry(named: name, in: path, type: item.pointee.d_type, fileID: item.pointee.d_ino) {
                entries.append(entry)
            }
        }
        return errno == 0 ? .success(entries) : .failure(failure())
    }

    nonisolated static func stamp(ofFolderAt path: String) -> Stamp? {
        var status = stat()
        return lstat(path, &status) == 0 ? Stamp(status) : nil
    }

    nonisolated static func realPath(of path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private nonisolated static func entry(named name: String, in folder: String, type: UInt8, fileID: UInt64) -> FolderEntry? {
        let path = folder.hasSuffix("/") ? folder + name : folder + "/" + name
        var isLink = Int32(type) == DT_LNK
        var isFolder = Int32(type) == DT_DIR
        if Int32(type) == DT_UNKNOWN {
            var status = stat()
            guard lstat(path, &status) == 0 else { return nil }
            isLink = status.st_mode & S_IFMT == S_IFLNK
            isFolder = status.st_mode & S_IFMT == S_IFDIR
            guard isLink || isFolder || status.st_mode & S_IFMT == S_IFREG else { return nil }
        } else if !isLink, !isFolder, Int32(type) != DT_REG {
            return nil
        }
        if isLink {
            var status = stat()
            if stat(path, &status) == 0 {
                isFolder = status.st_mode & S_IFMT == S_IFDIR
                guard isFolder || status.st_mode & S_IFMT == S_IFREG else { return nil }
            }
        }
        return FolderEntry(
            name: name,
            isFolder: isFolder,
            isReadable: !isFolder || access(path, R_OK | X_OK) == 0,
            fileID: fileID,
            isLink: isLink,
            linkTarget: isLink && isFolder ? realPath(of: path) : nil
        )
    }

    private nonisolated static func failure() -> Failure {
        errno == EACCES || errno == EPERM ? .unreadable : .missing
    }
}
