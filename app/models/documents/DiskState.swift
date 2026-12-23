import Foundation

/// What a document's file looks like now, next to what the document last read or wrote.
enum DiskState: Sendable {
    case unchanged(modified: Date)
    case missing
    case contents(FileContents, digest: ContentDigest, modified: Date)
    case unreadable(any Error)

    /// The file is read unless it still has the date in `knownDate`.
    init(of url: URL, unlessModifiedAt knownDate: Date?, known: ContentDigest?) {
        do {
            // Before the text, so a change between the two shows as a newer date later.
            let date = try Self.modificationDate(of: url)
            if date == knownDate {
                self = .unchanged(modified: date)
                return
            }
            let data = try Data(contentsOf: url)
            let digest = ContentDigest(of: data)
            self = digest == known ? .unchanged(modified: date) : .contents(try FileContents(data: data), digest: digest, modified: date)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            self = .missing
        } catch {
            self = .unreadable(error)
        }
    }

    static func modificationDate(of url: URL) throws -> Date {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path)
        guard let date = attributes[.modificationDate] as? Date else { throw CocoaError(.fileReadUnknown) }
        return date
    }
}
