import Foundation

struct FileMatch: Sendable {
    let file: IndexedFile
    /// Where the typed letters are in `file.text`, in UTF-16 units.
    let offsets: [Int]
}
