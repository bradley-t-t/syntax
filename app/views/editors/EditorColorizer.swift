import AppKit

/// Colors the text on screen and one screen each side. Colors are temporary attributes, so undo and the saved text never hold them.
@MainActor
final class EditorColorizer {
    private enum Signal {
        case reset
        case edit(TextEdit)
        case viewport
    }

    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled {
                reset()
            } else {
                needsReset = false
                painting?.cancel()
                clear()
            }
        }
    }
    var theme: Theme {
        didSet {
            painted = nil
            viewportDidChange()
        }
    }

    private let highlighter: any HighlightProviding
    private let textView: EditorTextView
    private let layoutManager: NSLayoutManager
    private let signals: AsyncStream<Signal>.Continuation
    private var revision = 0
    private var sentRevision = -1
    private var needsReset = false
    private var viewportSignaled = false
    private var painted: NSRange?
    private var painting: Task<Void, Never>?
    private var needsPaint = false

    init(highlighter: any HighlightProviding, textView: EditorTextView, layoutManager: NSLayoutManager, theme: Theme) {
        self.highlighter = highlighter
        self.textView = textView
        self.layoutManager = layoutManager
        self.theme = theme
        let (stream, continuation) = AsyncStream.makeStream(of: Signal.self)
        signals = continuation
        Task { [weak self] in
            for await signal in stream { await self?.handle(signal) }
        }
    }

    isolated deinit {
        signals.finish()
        painting?.cancel()
    }

    /// Starts over with the whole text, for a new language or once color is back on.
    func reset() {
        painted = nil
        guard isEnabled, !needsReset else { return }
        needsReset = true
        signals.yield(.reset)
    }

    func textDidChange(_ range: NSRange, replacement: String) {
        revision += 1
        painted = nil
        guard isEnabled, !needsReset else { return }
        signals.yield(.edit(TextEdit(range: range, replacement: replacement, revision: revision)))
    }

    func viewportDidChange() {
        guard isEnabled, !viewportSignaled else { return }
        viewportSignaled = true
        signals.yield(.viewport)
    }

    private func clear() {
        painted = nil
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: textView.lineIndex.length))
    }

    private func handle(_ signal: Signal) async {
        switch signal {
        case .reset:
            guard isEnabled, needsReset else { return }
            needsReset = false
            sentRevision = revision
            painting?.cancel()
            await highlighter.reset(text: textView.text as String, language: textView.language, revision: revision)
        case .edit(let edit):
            // A reset already carried the edits made before it was read.
            guard isEnabled, edit.revision > sentRevision else { return }
            sentRevision = edit.revision
            painting?.cancel()
            await highlighter.apply(edit)
        case .viewport:
            viewportSignaled = false
        }
        startPainting()
    }

    // Runs beside the stream, so an edit reaches the highlighter while it is still working on the text before it.
    private func startPainting() {
        guard painting == nil else {
            needsPaint = true
            return
        }
        guard let range = rangeToPaint() else { return }
        painting = Task { [weak self, highlighter] in
            let result = try? await highlighter.highlights(in: range)
            self?.finishPainting(result)
        }
    }

    private func finishPainting(_ result: HighlightResult?) {
        painting = nil
        if let result, result.revision == revision, isEnabled, !needsReset { paint(result) }
        guard needsPaint else { return }
        needsPaint = false
        startPainting()
    }

    private func rangeToPaint() -> NSRange? {
        guard isEnabled, !needsReset, sentRevision == revision else { return nil }
        let visible = textView.visibleRect
        guard visible.height > 0 else { return nil }
        if let painted, painted.union(textView.characterRange(in: visible)) == painted { return nil }
        let lines = textView.lineIndex.lines(in: textView.characterRange(in: visible.insetBy(dx: 0, dy: -visible.height)))
        return textView.lineIndex.range(ofLine: lines.lowerBound).union(textView.lineIndex.range(ofLine: lines.upperBound))
    }

    private func paint(_ result: HighlightResult) {
        let range = result.range.intersection(NSRange(location: 0, length: textView.lineIndex.length)) ?? NSRange(location: 0, length: 0)
        var kinds = [TokenKind?](repeating: nil, count: range.length)
        for span in result.spans {
            guard let part = span.range.intersection(range) else { continue }
            for offset in part.location..<part.upperBound { kinds[offset - range.location] = span.kind }
        }
        var start = 0
        while start < kinds.count {
            let end = kinds[start...].firstIndex { $0 != kinds[start] } ?? kinds.count
            setColor(kinds[start].map(theme.color), in: NSRange(location: range.location + start, length: end - start))
            start = end
        }
        painted = range
    }

    // Setting a color redraws the text, so what already has the right one is left alone.
    private func setColor(_ color: NSColor?, in range: NSRange) {
        var unbroken = NSRange()
        let current = layoutManager.temporaryAttribute(.foregroundColor, atCharacterIndex: range.location, longestEffectiveRange: &unbroken, in: range)
        if unbroken == range, current as? NSColor == color { return }
        if let color {
            layoutManager.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: range)
        } else {
            layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        }
    }
}
