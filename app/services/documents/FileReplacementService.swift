import AppKit
import Darwin

/// Puts new bytes in the place of a file in one step, without losing what another app writes there at that moment.
enum FileReplacementService {
    struct Replacement {
        let modified: Date
        /// Open on the file that was replaced. An app that had it open can still write to it.
        let replacedFile: FileHandle
        let replacedDigest: ContentDigest
        /// When that file had last been written to as it was read here.
        let replacedFileDate: Date?
    }

    /// Says which file a copy is for, so a crash cannot leave the copy unknown.
    private struct CopyRecord: Codable {
        let copy: URL
        let file: URL
        /// The file as it was, and the copy that takes its place. A file with neither number is another one.
        let fileNumbers: [UInt64]
    }

    /// The file no longer held what was expected. It is left as the other app wrote it.
    struct ChangedMeanwhile: Error {}

    /// Keeps the file's group, permissions, attributes and creation date, and on request what it held as a version. Nil, with nothing changed, where the volume cannot swap files.
    static func replace(
        _ url: URL, with data: Data, expecting known: ContentDigest, keepingVersion: Bool = false
    ) throws(ChangedMeanwhile) -> Replacement? {
        let manager = FileManager.default
        let file = url.resolvingSymlinksInPath()
        var status = stat()
        guard stat(file.path, &status) == 0, !isLocked(file) else { return nil }
        guard let folder = try? manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: file, create: true)
        else { return nil }
        let record = copiesInUse.appending(path: UUID().uuidString)
        defer {
            try? manager.removeItem(at: folder)
            try? manager.removeItem(at: record)
        }
        let copy = folder.appending(path: "copy")
        guard copyfile(file.path, copy.path, nil, copyfile_flags_t(COPYFILE_CLONE)) == 0,
              regularFileNumber(of: copy) != nil,
              (try? overwrite(copy, with: data)) != nil,
              // A clone comes without its access list, and with the user's own group. Only a member can give it the file's.
              chown(copy.path, uid_t.max, status.st_gid) == 0 || errno == EPERM,
              copyfile(file.path, copy.path, nil, copyfile_flags_t(COPYFILE_ACL)) == 0,
              let modified = try? DiskState.modificationDate(of: copy),
              let copyNumber = regularFileNumber(of: copy),
              (try? note(CopyRecord(copy: copy, file: file, fileNumbers: [status.st_ino, copyNumber]), at: record)) != nil,
              swap(copy, file)
        else {
            // Another app that replaces the file during these steps makes one of them fail, as a volume without swapping does.
            guard manager.fileExists(atPath: file.path) else { return nil }
            guard let handle = try? FileHandle(forReadingFrom: file), ContentDigest(of: handle) == known else { throw ChangedMeanwhile() }
            return nil
        }

        // The copy's path now leads to the file that was replaced.
        let written = ContentDigest(of: data)
        let replacedFile = try? FileHandle(forReadingFrom: copy)
        let replacedFileDate = replacedFile?.modificationDate
        guard let replacedFile, let replaced = ContentDigest(of: replacedFile) else {
            _ = swap(copy, file)
            throw ChangedMeanwhile()
        }
        if replaced == known || replaced == written {
            guard regularFileNumber(of: file) != nil, let saved = try? FileHandle(forReadingFrom: file), ContentDigest(of: saved) == written
            else { throw ChangedMeanwhile() }
            // Not every volume can keep versions.
            if keepingVersion { _ = try? NSFileVersion.addOfItem(at: file, withContentsOf: copy) }
            return Replacement(
                modified: modified, replacedFile: replacedFile, replacedDigest: replaced, replacedFileDate: replacedFileDate
            )
        }
        putBack(copy, over: file, holding: written, instead: replaced)
        throw ChangedMeanwhile()
    }

    /// Swaps until what comes out is what was last put in, so the newest text of another app stays.
    private static func putBack(_ copy: URL, over file: URL, holding placed: ContentDigest, instead held: ContentDigest) {
        var placed = placed
        var held = held
        while swap(copy, file), let handle = try? FileHandle(forReadingFrom: copy), let out = ContentDigest(of: handle), out != placed {
            placed = held
            held = out
        }
    }

    /// Writes the file elsewhere on its volume under a short name and moves it into place. False, with nothing changed, where that fails.
    static func move(
        _ data: Data, to url: URL, expecting known: ContentDigest?, keepingVersion: Bool = false
    ) throws(ChangedMeanwhile) -> Bool {
        let manager = FileManager.default
        let file = url.resolvingSymlinksInPath()
        guard !isLocked(file) else { return false }
        guard let folder = try? manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: file, create: true)
        else { return false }
        defer { try? manager.removeItem(at: folder) }
        let copy = folder.appending(path: "copy")
        let replaces = manager.fileExists(atPath: file.path)
        // Its attributes go along.
        guard !replaces || copyfile(file.path, copy.path, nil, copyfile_flags_t(COPYFILE_ALL)) == 0,
              replaces || manager.createFile(atPath: copy.path, contents: nil),
              (try? overwrite(copy, with: data)) != nil
        else { return false }
        if replaces {
            guard let born = try? manager.attributesOfItem(atPath: file.path)[.creationDate] as? Date,
                  (try? manager.setAttributes([.creationDate: born], ofItemAtPath: copy.path)) != nil
            else { return false }
        }
        // Not every volume can keep versions.
        let version = replaces && keepingVersion ? try? NSFileVersion.addOfItem(at: file, withContentsOf: file) : nil
        var isMoved = false
        defer { if !isMoved { try? version?.remove() } }
        // Last, because writing the copy can take long and another computer may save the file meanwhile.
        if let known {
            guard replaces ? holds(file, known) : !manager.fileExists(atPath: file.path) else { throw ChangedMeanwhile() }
        }
        isMoved = rename(copy.path, file.path) == 0
        return isMoved
    }

    /// Throws when a file is there and holds something other than `known`.
    static func check(_ url: URL, expecting known: ContentDigest) throws(ChangedMeanwhile) {
        let file = url.resolvingSymlinksInPath()
        guard holds(file, known) || !FileManager.default.fileExists(atPath: file.path) else { throw ChangedMeanwhile() }
    }

    /// Reading a file on a network share takes a while, so one that was changed or replaced during it does not count.
    private static func holds(_ file: URL, _ known: ContentDigest) -> Bool {
        var before = stat()
        var after = stat()
        guard stat(file.path, &before) == 0, let handle = try? FileHandle(forReadingFrom: file), ContentDigest(of: handle) == known,
              stat(file.path, &after) == 0
        else { return false }
        return before.st_ino == after.st_ino && before.st_size == after.st_size
            && before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec && before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec
    }

    /// The copy of a locked file is locked too, and could not be removed.
    private static func isLocked(_ file: URL) -> Bool {
        var status = stat()
        return stat(file.path, &status) == 0 && status.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0
    }

    /// Keeps `copy` as a version of `file`, or beside it where the volume has no versions.
    static func keep(_ copy: URL, for file: URL) throws {
        do {
            try NSFileVersion.addOfItem(at: file, withContentsOf: copy, options: .byMoving)
        } catch {
            try keep(copy, beside: file)
        }
    }

    private static func keep(_ copy: URL, beside file: URL) throws {
        var number = 1
        var place: URL
        repeat {
            var name = file.deletingPathExtension().lastPathComponent
            var ending = number == 1 ? " (other version)" : " (other version \(number))"
            if !file.pathExtension.isEmpty { ending += "." + file.pathExtension }
            // The longest name a volume takes.
            while !name.isEmpty, (name + ending).decomposedStringWithCanonicalMapping.utf8.count > 255 { name.removeLast() }
            place = file.deletingLastPathComponent().appending(path: name + ending)
            number += 1
        } while FileManager.default.fileExists(atPath: place.path)
        try FileManager.default.moveItem(at: copy, to: place)
    }

    private static let copiesInUse = URL.applicationSupportDirectory
        .appending(path: Bundle.main.bundleIdentifier ?? "Syntax").appending(path: "Copies")

    /// Written once the copy is complete, so a copy with a record is never a part of a file.
    private static func note(_ record: CopyRecord, at url: URL) throws {
        try FileManager.default.createDirectory(at: copiesInUse, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: url)
    }

    /// Records of the copies that a crash left behind, when asked before the first save.
    static func abandonedCopies() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: copiesInUse, includingPropertiesForKeys: nil)) ?? []
    }

    /// A copy may be all there is of what another app wrote.
    @concurrent
    static func keepAbandoned(_ records: [URL]) async {
        let manager = FileManager.default
        for url in records {
            if let data = try? Data(contentsOf: url), let record = try? JSONDecoder().decode(CopyRecord.self, from: data) {
                let folder = record.copy.deletingLastPathComponent()
                // The disk is out. The record waits for it.
                guard manager.fileExists(atPath: folder.deletingLastPathComponent().path) else { continue }
                let size = (try? manager.attributesOfItem(atPath: record.copy.path))?[.size] as? Int ?? 0
                if size > 0, !manager.contentsEqual(atPath: record.copy.path, andPath: record.file.path) {
                    let isSameFile = regularFileNumber(of: record.file).map(record.fileNumbers.contains) ?? false
                    let isKept: Void? = isSameFile ? try? keep(record.copy, for: record.file) : try? keep(record.copy, beside: record.file)
                    if isKept == nil { continue }
                }
                try? manager.removeItem(at: folder)
            }
            try? manager.removeItem(at: url)
        }
    }

    /// The number the volume gives a file. Nil for a link, a folder or nothing.
    private static func regularFileNumber(of url: URL) -> UInt64? {
        var status = stat()
        guard lstat(url.path, &status) == 0, status.st_mode & S_IFMT == S_IFREG else { return nil }
        return status.st_ino
    }

    private static func overwrite(_ url: URL, with data: Data) throws {
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try handle.close()
    }

    private static func swap(_ first: URL, _ second: URL) -> Bool {
        renamex_np(first.path, second.path, UInt32(RENAME_SWAP)) == 0
    }
}

extension FileHandle {
    var modificationDate: Date? {
        var status = stat()
        guard fstat(fileDescriptor, &status) == 0 else { return nil }
        let time = status.st_mtimespec
        return Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000)
    }
}
