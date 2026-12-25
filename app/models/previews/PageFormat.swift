import Foundation

/// What the cursor is in while a page is edited, as the page reports it.
struct PageFormat: Decodable, Equatable {
    struct Link: Decodable, Equatable {
        var href: String
        var text: String
    }

    struct Image: Decodable, Equatable {
        var src: String
        var alt: String
    }

    /// A command's name, or for text shown as the file has it `html` or `definition`. It is `properties` in the fields at the top.
    var block = "paragraph"
    var styles: [String] = []
    /// `bullet`, `ordered` or `task`. Empty outside a list.
    var list = ""
    var isQuote = false
    var inTable = false
    var inHeader = false
    var align = ""
    var selectedText = ""
    var link: Link?
    var image: Image?
    var canUndo = false
    var canRedo = false

    func isOn(_ command: PageCommand) -> Bool {
        switch command {
        case .bold, .italic, .strike, .code: styles.contains(command.rawValue)
        case .bulletList: list == "bullet"
        case .orderedList: list == "ordered"
        case .taskList: list == "task"
        case .quote: isQuote
        case .link: link != nil
        case .alignLeft: align == "left"
        case .alignCenter: align == "center"
        case .alignRight: align == "right"
        case .alignDefault: align.isEmpty
        default: block == command.rawValue
        }
    }

    func allows(_ command: PageCommand) -> Bool {
        if block == "properties", command != .undo, command != .redo { return false }
        let isCode = ["codeBlock", "html", "definition"].contains(block)
        return switch command {
        case .undo: canUndo
        case .redo: canRedo
        case .rowAbove: inTable && !inHeader
        case .rowBelow, .columnBefore, .columnAfter, .deleteRow, .deleteColumn, .deleteTable: inTable
        case .alignDefault, .alignLeft, .alignCenter, .alignRight: inTable
        case .indent, .outdent: !list.isEmpty
        case .bold, .italic, .strike, .code, .link, .image, .footnote, .lineBreak: !isCode
        case .clearFormatting: !selectedText.isEmpty && !isCode
        case .table: !inTable
        case .paragraph, .codeBlock: !inTable
        default: !inTable && !isCode
        }
    }
}
