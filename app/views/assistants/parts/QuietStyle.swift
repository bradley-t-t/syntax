import SwiftUI

extension ShapeStyle where Self == Color {
    /// For text of less weight. The system's gray is too faint on the lighter themes, so this is the theme's own.
    @MainActor
    static var quiet: Color { Color(nsColor: ThemeService.shared.theme.gutterText) }
}
