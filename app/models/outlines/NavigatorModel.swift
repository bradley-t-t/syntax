import Foundation
import Observation

/// What the left panel of one window shows.
@MainActor
@Observable
final class NavigatorModel {
    enum Mode: Int {
        case files, outline
    }

    struct OpenFile: Identifiable {
        let id: ObjectIdentifier
        let name: String
        let isCurrent: Bool
    }

    var outline: [OutlineItem] = []
    var cursorLine = 1
    var openFiles: [OpenFile] = []
    /// The folder the open file is in, offered while no folder is open.
    var enclosingFolder: URL?
    var hasFile = false

    /// The part of the file the cursor is in.
    var currentItem: OutlineItem.ID? {
        outline.last { $0.line <= cursorLine }?.id
    }
}
