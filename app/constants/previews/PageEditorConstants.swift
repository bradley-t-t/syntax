import Foundation

/// What a page needs on top of its reading look while it is edited.
enum PageEditorConstants {
    /// A longer page would answer each key too slowly.
    static let byteLimit = 1_000_000

    /// The editor, built from `packages/markdown-editor`.
    static func program() throws -> String {
        guard let url = Bundle.main.url(forResource: "markdown-editor", withExtension: "js") else { throw CocoaError(.fileNoSuchFile) }
        return try String(contentsOf: url, encoding: .utf8)
    }

    static let style = """
    .editing main { min-height: 100vh; outline: none; white-space: pre-wrap; white-space: break-spaces; overflow-wrap: break-word;
      -webkit-user-modify: read-write; font-variant-ligatures: none; cursor: text; }
    .editing li { position: relative; }
    .editing .tight > li > p, .editing .tight > li > div > p { margin: 0; }
    .editing li > :last-child, .editing li > div > :last-child, .editing .footnote > :last-child { margin-bottom: 0; }
    .editing li.task { list-style: none; }
    .editing .box { position: absolute; left: -16px; user-select: none; }
    .editing li.task > div { padding-left: 8px; }
    .editing li.task > div > :is(ul, ol) { margin-left: -8px; }
    .editing .box input { margin: 0; cursor: default; }
    .editing a[href] { cursor: text; }
    .editing .empty::before { content: attr(data-hint); float: left; height: 0; color: var(--quiet); pointer-events: none; }
    .editing .image { display: inline-block; max-width: 100%; }
    .editing .ProseMirror-selectednode { outline: 2px solid var(--link); outline-offset: 3px; border-radius: 3px; }
    .editing hr { padding: 0; }
    .editing .code { position: relative; }
    .code input { position: absolute; top: 7px; right: 8px; width: 110px; padding: 2px 6px; border: 0; border-radius: 5px; outline: none;
      background: transparent; color: var(--quiet); font: 12px -apple-system, sans-serif; text-align: right; }
    .code input::placeholder { color: var(--quiet); opacity: 0; }
    .code:is(:hover, :focus-within) input::placeholder { opacity: 1; }
    .code input:focus { box-shadow: 0 0 0 2px var(--link); }
    .editing .source { color: var(--quiet); font: 13px/1.5 ui-monospace, monospace; white-space: pre-wrap; }
    .properties { margin: 0 0 14px; font: 13px -apple-system, sans-serif; white-space: normal; cursor: default; user-select: none; }
    .properties + * { margin-top: 0; }
    .properties button { margin-left: -5px; padding: 3px 6px 3px 5px; border: 0; border-radius: 5px; background: none; color: var(--quiet); font: 500 13px -apple-system, sans-serif; cursor: default; }
    .properties button:hover { color: var(--text); }
    .fold::before { content: ""; display: inline-block; width: 5px; height: 5px; margin: 0 9px 1px 2px; border: solid; border-width: 1.5px 1.5px 0 0; transform: rotate(45deg); }
    .open .fold::before { transform: rotate(135deg); margin-bottom: 3px; }
    .properties:not(.open) .rows { display: none; }
    .rows { margin: 6px 0 20px; padding: 6px 12px; border-radius: 10px; background: var(--fill); }
    .row { display: flex; align-items: center; gap: 10px; min-height: 30px; }
    .row .name { flex: 0 0 110px; width: 110px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--quiet); }
    .row :is(input:not([type=checkbox]), textarea) { box-sizing: border-box; padding: 4px 7px; border: 0; border-radius: 5px; outline: none; background: transparent; color: var(--text); font: 13px -apple-system, sans-serif; }
    .row .field:not([type=checkbox]) { flex: 1; min-width: 0; }
    .row input.name { margin-left: -7px; margin-right: 7px; }
    .row input.taken { color: var(--quiet); text-decoration: line-through; }
    .row textarea { resize: none; font: 12px/1.5 ui-monospace, monospace; }
    .row :is(input, textarea)::placeholder { color: var(--quiet); }
    .row :is(input:not([type=checkbox]), textarea):hover { box-shadow: inset 0 0 0 1px var(--line); }
    .row :is(input:not([type=checkbox]), textarea):focus { box-shadow: 0 0 0 2px var(--link); }
    .row .field[type=checkbox] { margin: 0 auto 0 7px; }
    .properties .remove { width: 20px; height: 20px; padding: 0; opacity: 0; }
    .remove::before { content: "\u{00D7}"; font-size: 16px; line-height: 18px; }
    .row:is(:hover, :focus-within) .remove { opacity: 1; }
    .properties .add { padding: 6px 5px; }
    .editing .tag { color: var(--quiet); font: .88em ui-monospace, monospace; }
    .editing .footnote { position: relative; padding-left: 2em; font-size: 14px; }
    .editing .footnote::before { content: attr(data-label) "."; position: absolute; left: 0; color: var(--quiet); }
    .editing :is(td, th) { min-width: 2em; position: relative; }
    .editing .selectedCell { background: var(--selection); }
    .ProseMirror-gapcursor { display: none; position: absolute; pointer-events: none; }
    .ProseMirror-gapcursor::after { content: ""; position: absolute; top: -2px; display: block; width: 20px; border-top: 1px solid var(--text); }
    .ProseMirror-focused .ProseMirror-gapcursor { display: block; }
    @media print { .code input, .editing .empty::before { display: none; } }
    """
}
