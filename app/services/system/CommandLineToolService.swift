import Foundation

/// Links the `syntax` command in the app into a folder on the shell's path.
enum CommandLineToolService {
    enum State {
        case notInstalled
        case installed
        /// The name belongs to something other than Syntax, which is never replaced.
        case nameTaken
        case folderMissing
    }

    static let linkURL = URL(filePath: "/opt/homebrew/bin/syntax")

    private static var commandURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers/syntax")
    }

    static var state: State {
        let files = FileManager.default
        var isFolder: ObjCBool = false
        guard files.fileExists(atPath: linkURL.deletingLastPathComponent().path, isDirectory: &isFolder), isFolder.boolValue else {
            return .folderMissing
        }
        // Reads the link itself, because one that leads nowhere counts as absent to fileExists.
        guard (try? files.attributesOfItem(atPath: linkURL.path)) != nil else { return .notInstalled }
        guard let target = try? files.destinationOfSymbolicLink(atPath: linkURL.path) else { return .nameTaken }
        // A relative target starts from the link's own folder.
        let path = target.hasPrefix("/") ? target : linkURL.deletingLastPathComponent().path + "/" + target
        if let found = realPath(path), found == realPath(commandURL.path) { return .installed }
        return isReplaceable(path) ? .notInstalled : .nameTaken
    }

    static func install() throws {
        switch state {
        case .installed: return
        case .nameTaken: throw CocoaError(.fileWriteFileExists)
        case .folderMissing: throw CocoaError(.fileNoSuchFile)
        case .notInstalled: break
        }
        // What is left here is a link to another copy of Syntax, or to one that is gone.
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: linkURL.path)) != nil {
            try FileManager.default.removeItem(at: linkURL)
        }
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: commandURL)
    }

    static func remove() throws {
        guard state == .installed else { return }
        try FileManager.default.removeItem(at: linkURL)
    }

    private static func isReplaceable(_ path: String) -> Bool {
        let inside = "/Contents/Helpers/syntax"
        guard path.hasSuffix("/Syntax.app" + inside) else { return false }
        guard let app = realPath(String(path.dropLast(inside.count))) else {
            // An app that cannot be read may still be there, so only one that is gone counts.
            return errno == ENOENT || errno == ENOTDIR
        }
        return Bundle(path: app)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    /// Follows every link the way the shell would. Nil, with errno set, when nothing is there.
    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
