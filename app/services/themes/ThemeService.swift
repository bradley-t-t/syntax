import AppKit
import Observation

/// The theme and the appearance in use. Views in SwiftUI follow the properties, and the others the notification.
@MainActor
@Observable
final class ThemeService {
    static let shared = ThemeService()
    static let didChange = Notification.Name("SyntaxThemeDidChange")

    var theme: Theme {
        didSet {
            guard theme.id != oldValue.id else { return }
            UserDefaults.standard.set(theme.id, forKey: SettingsConstants.themeKey)
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }

    var mode: AppearanceMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: SettingsConstants.appearanceKey)
            applyMode()
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let id = defaults.string(forKey: SettingsConstants.themeKey)
        theme = ThemeListConstants.themes.first { $0.id == id } ?? ThemeListConstants.themes[0]
        mode = defaults.string(forKey: SettingsConstants.appearanceKey).flatMap(AppearanceMode.init) ?? .system
    }

    func applyMode() {
        NSApp.appearance = mode.appearance
    }
}
