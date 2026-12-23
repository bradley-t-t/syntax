import Foundation

enum OpenTarget {
    case item(URL)
    case position(URL, line: Int, column: Int)
}
