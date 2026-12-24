import SwiftUI

struct AppearanceSettingsView: View {
    @Bindable private var service = ThemeService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Appearance", selection: $service.mode) {
                ForEach(AppearanceMode.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                ForEach(ThemeListConstants.themes) { theme in
                    ThemeCard(theme: theme, isSelected: theme.id == service.theme.id) { service.theme = theme }
                }
            }
            Text("Each theme has light and dark colors.").font(.callout).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}
