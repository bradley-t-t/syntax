import Foundation

/// The changes a page can make to itself. The raw values are the names the page knows them by.
enum PageCommand: String, CaseIterable {
    case undo, redo
    case bold, italic, strike, code, clearFormatting
    case link, removeLink, image
    case paragraph, heading1, heading2, heading3, heading4, heading5, heading6, quote, codeBlock
    case bulletList, orderedList, taskList, indent, outdent
    case table, rowAbove, rowBelow, columnBefore, columnAfter, deleteRow, deleteColumn, deleteTable
    case alignDefault, alignLeft, alignCenter, alignRight
    case rule, footnote, lineBreak, html

    static let blocks: [PageCommand] = [.paragraph, .heading1, .heading2, .heading3, .heading4, .heading5, .heading6]
    static let styles: [PageCommand] = [.bold, .italic, .strike, .code]
    static let lists: [PageCommand] = [.bulletList, .orderedList, .taskList]
    static let inserts: [PageCommand] = [.rule, .footnote, .lineBreak, .html]
    static let rows: [PageCommand] = [.rowAbove, .rowBelow, .deleteRow]
    static let columns: [PageCommand] = [.columnBefore, .columnAfter, .deleteColumn]
    static let aligns: [PageCommand] = [.alignDefault, .alignLeft, .alignCenter, .alignRight]

    var title: String {
        switch self {
        case .undo: "Undo"
        case .redo: "Redo"
        case .bold: "Bold"
        case .italic: "Italic"
        case .strike: "Strikethrough"
        case .code: "Inline Code"
        case .clearFormatting: "Clear Formatting"
        case .link: "Link…"
        case .removeLink: "Remove Link"
        case .image: "Image…"
        case .paragraph: "Text"
        case .heading1: "Heading 1"
        case .heading2: "Heading 2"
        case .heading3: "Heading 3"
        case .heading4: "Heading 4"
        case .heading5: "Heading 5"
        case .heading6: "Heading 6"
        case .quote: "Quote"
        case .codeBlock: "Code Block"
        case .bulletList: "Bulleted List"
        case .orderedList: "Numbered List"
        case .taskList: "Checklist"
        case .indent: "Indent"
        case .outdent: "Outdent"
        case .table: "Table"
        case .rowAbove: "Add Row Above"
        case .rowBelow: "Add Row Below"
        case .columnBefore: "Add Column Before"
        case .columnAfter: "Add Column After"
        case .deleteRow: "Delete Row"
        case .deleteColumn: "Delete Column"
        case .deleteTable: "Delete Table"
        case .alignDefault: "Default Alignment"
        case .alignLeft: "Align Left"
        case .alignCenter: "Align Center"
        case .alignRight: "Align Right"
        case .rule: "Divider"
        case .footnote: "Footnote"
        case .lineBreak: "Line Break"
        case .html: "HTML"
        }
    }

    var symbol: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .strike: "strikethrough"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .link: "link"
        case .image: "photo"
        case .bulletList: "list.bullet"
        case .orderedList: "list.number"
        case .taskList: "checklist"
        case .table: "tablecells"
        default: ""
        }
    }
}
