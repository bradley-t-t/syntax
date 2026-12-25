import SwiftUI

/// What the user can change about the replies of the model in use. Shows only what that model offers.
struct ReplySettings: View {
    let title: String
    let options: ModelOptions

    @Bindable private var service = AssistantConnectionService.shared

    private static let pickerWidth: CGFloat = 150
    private static let temperatures = [0, 0.2, 0.4, 0.6, 0.8, 1]

    init(title: String, options: ModelOptions) {
        self.title = title
        self.options = options
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings for \(title)").font(.subheadline.weight(.semibold)).foregroundStyle(.quiet).lineLimit(1).truncationMode(.middle)
            if !options.efforts.isEmpty {
                row(options.isSwitch ? "Thinking" : "Effort", $service.modelChoices.effort, usual: usualEffort, options.efforts) { options.title(of: $0) }
                    .help("The more a model thinks, the longer a reply takes and the more of your plan or credit it uses.")
            }
            if !options.speeds.isEmpty {
                row("Speed", $service.modelChoices.speed, usual: "Standard", options.speeds, title: \.title)
                if let speed = service.modelChoices.speed {
                    Text(speed.help).font(.caption).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
            if options.hasLength {
                row("Reply Length", $service.modelChoices.length, usual: "Default", ReplyLength.allCases, title: \.title)
            }
            if options.hasTemperature {
                row("Temperature", $service.modelChoices.temperature, usual: "Default", Self.temperatures) {
                    $0.formatted(.number.precision(.fractionLength(1)))
                }
                .help("Lower is more predictable. Higher is more varied.")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var usualEffort: String {
        options.usualEffort.map { "Default (\(options.title(of: $0)))" } ?? "Default"
    }

    private func row<Value: Hashable>(
        _ label: String, _ choice: Binding<Value?>, usual: String, _ values: [Value], title: @escaping (Value) -> String
    ) -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: choice) {
                Text(usual).tag(Value?.none)
                Divider()
                ForEach(values, id: \.self) { Text(title($0)).tag(Value?.some($0)) }
            }
            .labelsHidden()
            .frame(width: Self.pickerWidth, alignment: .trailing)
        }
    }
}
