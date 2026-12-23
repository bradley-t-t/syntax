import Foundation

/// The SF Symbol that stands for a file or folder in a list.
enum FileSymbol {
    static let folder = "folder"
    static let unreadableFolder = "folder.badge.questionmark"

    static func name(forFileNamed name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "swift": "swift"
        case "js", "jsx", "mjs", "cjs", "ts", "tsx", "json", "css", "sql": "curlybraces"
        case "html", "htm", "xml", "plist", "svg": "chevron.left.forwardslash.chevron.right"
        case "py", "sh", "bash", "zsh", "command": "terminal"
        case "md", "markdown", "txt", "rtf": "doc.text"
        case "yml", "yaml", "toml", "ini", "conf", "cfg", "env": "gearshape"
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "tiff", "icns", "ico": "photo"
        case "zip", "gz", "tar", "dmg", "pkg": "doc.zipper"
        default: "doc"
        }
    }
}
