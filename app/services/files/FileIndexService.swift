import Foundation

/// Every file below a folder, for quick open. Links to folders are not followed.
actor FileIndexService {
    static let limit = 50_000

    /// True once there were more files than the limit; the ones nearest the root are kept.
    private(set) var isStopped = false
    private var count = 0

    private struct Folder {
        var stamp: FolderReaderService.Stamp?
        var files: [String: IndexedFile] = [:]
        var subfolders: Set<String> = []
        /// False once the folder has changed since everything below it was read. It may have been moved away and back,
        /// and what changed below it meanwhile was reported under another path.
        var isProven = true
    }

    private static let skipped: Set<String> = [".git", "node_modules", ".build", "DerivedData"]

    private let rootPath: String
    /// By path from the root, which is the empty string.
    private var folders: [String: Folder] = [:]
    private var isBuilt = false
    private var isFillingUp = false
    private var pending: [FolderChange] = []
    private var updating: Task<Void, Never>?

    init(rootPath: String) {
        self.rootPath = rootPath
    }

    /// Reads the whole folder the first time and returns when the index is up to date. Searches made meanwhile see what is there so far.
    /// Files that were over the limit are read here once others are gone, because reading them at every change would never end in a busy folder.
    func build() async {
        if !isBuilt {
            isBuilt = true
            pending.append(FolderChange(path: rootPath, isRecursive: true))
        } else {
            isFillingUp = isStopped
        }
        await catchUp()
    }

    func apply(_ changes: [FolderChange]) async {
        guard isBuilt else { return }
        pending += changes
        await catchUp()
    }

    /// One task makes every change, so two never work on the same folders at once.
    private func catchUp() async {
        let updating = updating ?? Task {
            while !pending.isEmpty || isFillingUp {
                // A folder being filled reports itself thousands of times; one read covers them all.
                let changes = Dictionary(pending.map { ($0.path, $0.isRecursive) }, uniquingKeysWith: { $0 || $1 })
                pending = []
                for (path, isRecursive) in changes {
                    guard let path = indexedPath(of: FolderChange(path: path, isRecursive: isRecursive)) else { continue }
                    await read(path, isRecursive: isRecursive)
                    await Task.yield()
                }
                guard pending.isEmpty, isFillingUp else { continue }
                isFillingUp = false
                if count < Self.limit {
                    isStopped = false
                    await read("", isRecursive: true)
                }
            }
            updating = nil
        }
        self.updating = updating
        await updating.value
    }

    /// The best matches first. An empty pattern matches nothing.
    func search(_ pattern: String, limit: Int) -> [FileMatch] {
        var matcher = FuzzyMatchUtility(pattern: pattern)
        var best: [(score: Int32, file: IndexedFile)] = []
        for folder in folders.values {
            if Task.isCancelled { return [] }
            for file in folder.files.values {
                guard let score = matcher.score(file) else { continue }
                if best.count == limit, !Self.isBetter((score, file), than: best[limit - 1]) { continue }
                var low = 0, high = best.count
                while low < high {
                    let middle = (low + high) / 2
                    if Self.isBetter((score, file), than: best[middle]) { high = middle } else { low = middle + 1 }
                }
                best.insert((score, file), at: low)
                if best.count > limit { best.removeLast() }
            }
        }
        return best.map { FileMatch(file: $0.file, offsets: matcher.offsets(in: $0.file)) }
    }

    private static func isBetter(_ a: (score: Int32, file: IndexedFile), than b: (score: Int32, file: IndexedFile)) -> Bool {
        if a.score != b.score { return a.score > b.score }
        let aName = a.file.units.count - a.file.nameStart, bName = b.file.units.count - b.file.nameStart
        if aName != bName { return aName < bName }
        if a.file.units.count != b.file.units.count { return a.file.units.count < b.file.units.count }
        return a.file.path < b.file.path
    }

    /// Reads a folder, every unread one below it, and every one that may have been moved, nearest first. A recursive read
    /// repeats them all.
    private func read(_ path: String, isRecursive: Bool) async {
        var queue = [(path: path, isRecursive: isRecursive)]
        var next = 0
        while next < queue.count {
            let (path, isRecursive) = queue[next]
            next += 1
            let isSameFolder = read(path, provesBelow: isRecursive)
            for name in folders[path]?.subfolders ?? [] {
                let subfolder = Self.join(path, name)
                if let known = folders[subfolder] {
                    guard isRecursive || !isSameFolder || !known.isProven || known.stamp != stamp(of: subfolder) else { continue }
                } else if isStopped {
                    continue
                }
                queue.append((subfolder, true))
            }
            // Lets a search in between folders.
            if next % 32 == 0 { await Task.yield() }
        }
    }

    /// Returns whether it is still the folder that was read here before.
    private func read(_ path: String, provesBelow: Bool) -> Bool {
        // Taken first, so a folder that changes while it is read no longer matches.
        let stamp = stamp(of: path)
        guard case .success(let entries) = FolderReaderService.entries(at: fullPath(of: path)) else {
            remove(path)
            return false
        }
        let old = folders[path] ?? Folder()
        let isSameFolder = old.stamp?.fileID == stamp?.fileID
        count -= old.files.count
        var folder = Folder(stamp: stamp)
        folder.isProven = provesBelow || !isSameFolder || (old.isProven && old.stamp == stamp)
        for entry in entries {
            if entry.isFolder {
                if !entry.isLink, !Self.skipped.contains(entry.name) { folder.subfolders.insert(entry.name) }
            } else if count + folder.files.count < Self.limit {
                folder.files[entry.name] = old.files[entry.name] ?? IndexedFile(path: Self.join(path, entry.name))
            } else {
                isStopped = true
            }
        }
        count += folder.files.count
        folders[path] = folder
        for name in old.subfolders.subtracting(folder.subfolders) {
            remove(Self.join(path, name))
        }
        return isSameFolder
    }

    private func stamp(of path: String) -> FolderReaderService.Stamp? {
        FolderReaderService.stamp(ofFolderAt: fullPath(of: path))
    }

    private func fullPath(of path: String) -> String {
        path.isEmpty ? rootPath : Self.join(rootPath, path)
    }

    private func remove(_ path: String) {
        guard let folder = folders.removeValue(forKey: path) else { return }
        count -= folder.files.count
        for name in folder.subfolders {
            remove(Self.join(path, name))
        }
    }

    /// The folder to read for a change, from the root, or nil when the index leaves it out.
    private func indexedPath(of change: FolderChange) -> String? {
        if change.path == rootPath { return "" }
        if change.isRecursive, change.path == "/" || rootPath.hasPrefix(change.path + "/") { return "" }
        let prefix = rootPath == "/" ? "/" : rootPath + "/"
        guard change.path.hasPrefix(prefix) else { return nil }
        let path = String(change.path.dropFirst(prefix.count))
        if folders[path] != nil { return path }
        // A folder that could not be read has no entry, but its parent lists it.
        let slash = path.lastIndex(of: "/")
        let parent = slash.map { String(path[..<$0]) } ?? ""
        let name = slash.map { String(path[path.index(after: $0)...]) } ?? path
        return folders[parent]?.subfolders.contains(name) == true ? path : nil
    }

    private static func join(_ folder: String, _ name: String) -> String {
        folder.isEmpty ? name : folder == "/" ? "/" + name : folder + "/" + name
    }
}
