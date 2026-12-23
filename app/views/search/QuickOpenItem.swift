import AppKit

/// One file listed in quick open.
struct QuickOpenItem {
    let url: URL
    let name: String
    let folder: String
    var nameOffsets: [Int] = []
    var folderOffsets: [Int] = []

    /// What VoiceOver says for the row.
    var label: String { folder.isEmpty ? name : "\(name), in \(folder)" }
}
