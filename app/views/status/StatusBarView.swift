import AppKit

final class StatusBarView: NSView {
    private let model: StatusBarModel

    init(model: StatusBarModel) {
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
