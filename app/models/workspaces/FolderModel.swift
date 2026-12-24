import Foundation

/// One open folder, shared by every window that shows it.
@MainActor
final class FolderModel {
    let rootURL: URL
    let root: FolderNode
    let index: FileIndexService

    private let observers = NSHashTable<AnyObject>.weakObjects()

    init(rootURL: URL) {
        self.rootURL = rootURL
        let realPath = FolderReaderService.realPath(of: rootURL.path) ?? rootURL.path
        root = FolderNode(rootURL: rootURL, realPath: realPath)
        index = FileIndexService(rootPath: realPath)
        // Watching starts before the first read, so nothing falls between the two.
        let watcher = FolderWatcherService(path: realPath)
        watching = Task { [weak self] in
            for await changes in watcher.changes {
                self?.apply(changes)
            }
        }
    }

    private var watching: Task<Void, Never>?

    deinit {
        watching?.cancel()
    }

    func addObserver(_ observer: any FolderModelObserver) {
        observers.add(observer)
    }

    /// Reads a folder the first time it is opened. A folder behind a link is read each time,
    /// because the watcher does not see past links.
    func open(_ node: FolderNode) async {
        guard node.isExpandable, node.contents != .read || node.isBehindLink else { return }
        if let reading = node.reading {
            await reading.value
        } else {
            await read(node)
        }
    }

    /// The node for a file, reading the folders on the way. Nil when the folder does not show the file.
    func node(for url: URL) async -> FolderNode? {
        guard let names = names(leadingTo: url) else { return nil }
        var node = root
        for name in names {
            await open(node)
            guard let child = node.children.first(where: { $0.name == name }) else { return nil }
            node = child
        }
        return node
    }

    /// The path of a file from the root, or nil when it is outside the folder.
    func relativePath(of url: URL) -> String? {
        names(leadingTo: url)?.joined(separator: "/")
    }

    private func names(leadingTo url: URL) -> [String]? {
        let path = url.standardizedFileURL.path
        if let names = Self.names(from: rootURL.standardizedFileURL.path, to: path) { return names }
        guard let realPath = FolderReaderService.realPath(of: path) else { return nil }
        return Self.names(from: root.realPath, to: realPath)
    }

    private static func names(from folder: String, to path: String) -> [String]? {
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        guard path.hasPrefix(prefix), path.count > prefix.count else { return nil }
        return path.dropFirst(prefix.count).split(separator: "/").map(String.init)
    }

    private func apply(_ changes: [FolderChange]) {
        Task { await index.apply(changes) }

        var known: [String: [FolderNode]] = [:]
        var folders = [root]
        while let folder = folders.popLast() {
            known[folder.realPath, default: []].append(folder)
            folders += folder.children.filter(\.isFolder)
        }
        var changed: [ObjectIdentifier: FolderNode] = [:]
        for change in changes {
            var nodes = known[change.path] ?? []
            if change.isRecursive {
                let prefix = change.path == "/" ? "/" : change.path + "/"
                nodes += known.filter { $0.key.hasPrefix(prefix) }.flatMap(\.value)
            }
            for node in nodes {
                // An unread folder has nothing to update, but its parent shows whether it can be read.
                guard let target = node.contents == .unread ? node.parent : node else { continue }
                changed[ObjectIdentifier(target)] = target
            }
        }
        for node in changed.values {
            Task { await read(node) }
        }
    }

    private func read(_ node: FolderNode) async {
        if let reading = node.reading {
            node.isStale = true
            await reading.value
            return
        }
        let reading = Task {
            repeat {
                node.isStale = false
                let result = await FolderReaderService.sortedEntries(at: node.url.path)
                update(node, with: result)
            } while node.isStale
            node.reading = nil
        }
        node.reading = reading
        await reading.value
    }

    private func update(_ node: FolderNode, with result: Result<[FolderEntry], FolderReaderService.Failure>) {
        guard node.isInside(root) else { return }
        switch result {
        case .success(let entries):
            let isNews = node.contents != .read
            node.contents = .read
            replaceChildren(of: node, with: entries)
            if isNews { tell { $0.folderDidChangeContents(node) } }
        case .failure(let failure):
            let contents: FolderNode.Contents = failure == .missing ? .missing : .unreadable
            guard node.contents != contents else { return }
            node.contents = contents
            replaceChildren(of: node, with: [])
            tell { $0.folderDidChangeContents(node) }
        }
    }

    private func replaceChildren(of node: FolderNode, with entries: [FolderEntry]) {
        let old = node.children
        var kept = Dictionary(old.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var keptIDs: Set<ObjectIdentifier> = []
        var inserted = IndexSet()
        var changed: [FolderNode] = []

        node.children = entries.enumerated().map { position, entry in
            guard let child = kept.removeValue(forKey: entry.name), child.stands(for: entry) else {
                inserted.insert(position)
                return FolderNode(entry: entry, parent: node)
            }
            keptIDs.insert(ObjectIdentifier(child))
            if child.isFolder {
                let wasReplaced = child.fileID != entry.fileID
                child.fileID = entry.fileID
                let wasReadable = child.contents != .unreadable
                if wasReadable != entry.isReadable || (wasReplaced && child.contents != .unread) {
                    changed.append(child)
                }
            }
            return child
        }

        var removed = IndexSet()
        for (position, child) in old.enumerated() where !keptIDs.contains(ObjectIdentifier(child)) {
            removed.insert(position)
            child.detach()
        }
        if !removed.isEmpty || !inserted.isEmpty {
            tell { $0.folder(node, didRemove: removed, insert: inserted) }
        }
        for child in changed {
            Task { await read(child) }
        }
    }

    private func tell(_ message: (any FolderModelObserver) -> Void) {
        for case let observer as any FolderModelObserver in observers.allObjects {
            message(observer)
        }
    }
}
