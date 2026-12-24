import AppKit
import WebKit

/// Prints in the light theme, with the file name in the header, whatever the screen shows.
@MainActor
enum PrintService {
    private static let textSize: CGFloat = 10

    static func operation(text: String, spans: [TokenSpan], fileName: String, printInfo: NSPrintInfo) -> NSPrintOperation {
        let info = pageLayout(printInfo)
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        textView.appearance = NSAppearance(named: .aqua)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textStorage?.setAttributedString(attributed(text, spans))
        if let container = textView.textContainer { textView.layoutManager?.ensureLayout(for: container) }
        textView.sizeToFit()

        let operation = NSPrintOperation(view: textView, printInfo: info)
        operation.jobTitle = fileName
        return operation
    }

    static func operation(page: WKWebView, fileName: String, printInfo: NSPrintInfo) -> NSPrintOperation {
        let info = pageLayout(printInfo)
        let operation = page.printOperation(with: info)
        // WebKit gives its printing view no size, and prints nothing without one.
        operation.view?.frame = NSRect(origin: .zero, size: info.paperSize)
        operation.jobTitle = fileName
        return operation
    }

    private static func pageLayout(_ printInfo: NSPrintInfo) -> NSPrintInfo {
        let info = printInfo.copy() as? NSPrintInfo ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.dictionary()[NSPrintInfo.AttributeKey.headerAndFooter] = true
        return info
    }

    private static func attributed(_ text: String, _ spans: [TokenSpan]) -> NSAttributedString {
        let theme = ThemeService.shared.theme
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: theme.font(size: textSize), .foregroundColor: theme.text
        ])
        let whole = NSRange(location: 0, length: result.length)
        for span in spans {
            result.addAttribute(.foregroundColor, value: theme.color(for: span.kind), range: NSIntersectionRange(span.range, whole))
        }
        return result
    }
}
