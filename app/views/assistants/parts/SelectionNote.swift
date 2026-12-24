import SwiftUI

/// Says which lines a message is about.
struct SelectionNote: View {
    let lines: ClosedRange<Int>

    var body: some View {
        Label(lines.count == 1 ? "Line \(lines.lowerBound)" : "Lines \(lines.lowerBound)–\(lines.upperBound)", systemImage: "text.line.first.and.arrowtriangle.forward")
            .font(.caption)
            .foregroundStyle(.quiet)
    }
}
