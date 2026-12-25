import { dropCursor } from 'prosemirror-dropcursor';
import { gapCursor } from 'prosemirror-gapcursor';
import { history, redo, redoDepth, undo, undoDepth } from 'prosemirror-history';
import { EditorState, Plugin, TextSelection } from 'prosemirror-state';
import { isInTable, selectedRect, tableEditing } from 'prosemirror-tables';
import { Decoration, DecorationSet, EditorView } from 'prosemirror-view';
import { schema } from './models/MarkdownSchema.js';
import { MarkdownFileService } from './services/documents/MarkdownFileService.js';
import { blockCommands, closest, listKind } from './services/editing/BlockCommandService.js';
import { clipboard } from './services/editing/ClipboardService.js';
import { clickBelow, keyboard } from './services/editing/KeyboardService.js';
import { tableCommands, tidyTables } from './services/editing/TableCommandService.js';
import { linkAround, selectedImage, textCommands } from './services/editing/TextCommandService.js';
import { blockViews } from './views/BlockViews.js';

const { nodes, marks } = schema;
const commands = { ...textCommands, ...blockCommands, ...tableCommands, undo: () => undo, redo: () => redo };

const placeholder = new Plugin({
  props: {
    decorations({ doc }) {
      if (doc.childCount > 1 || doc.firstChild.type !== nodes.paragraph || doc.firstChild.content.size) return null;
      return DecorationSet.create(doc, [Decoration.node(0, doc.firstChild.nodeSize, { class: 'empty', 'data-hint': 'Write here' })]);
    },
  },
});

/** Properties count only on the first line of a file, so nothing goes above them. */
const propertiesFirst = new Plugin({
  filterTransaction({ doc, docChanged }) {
    let isFirst = true;
    if (docChanged) doc.forEach((node, offset) => { if (offset && node.type === nodes.properties) isFirst = false; });
    return isFirst;
  },
});

/** What the cursor is in, for the format bar and the menus. */
function describe(state) {
  const { $from, from, to, empty } = state.selection;
  const { parent } = $from;
  const has = type => (empty ? type.isInSet(state.storedMarks ?? $from.marks()) : state.doc.rangeHasMark(from, to, type));
  const link = linkAround(state);
  const image = selectedImage(state);
  const inTable = isInTable(state);
  const styles = { bold: marks.strong, italic: marks.em, strike: marks.strike, code: marks.code };
  return {
    block: { heading: `heading${parent.attrs.level}`, code_block: 'codeBlock', source: parent.attrs.kind }[parent.type.name] ?? 'paragraph',
    styles: Object.keys(styles).filter(name => has(styles[name])),
    list: listKind(state),
    isQuote: Boolean(closest($from, node => node.type === nodes.blockquote)),
    inTable,
    inHeader: inTable && selectedRect(state).top === 0,
    align: inTable ? closest($from, node => node.type.spec.tableRole?.endsWith('cell'))?.node.attrs.align ?? '' : '',
    selectedText: empty || image ? '' : state.doc.textBetween(from, to, ' '),
    link: link ? { href: link.mark.attrs.href, text: state.doc.textBetween(link.from, link.to) } : null,
    image: image ? { src: image.attrs.src, alt: image.attrs.alt } : null,
    canUndo: undoDepth(state) > 0,
    canRedo: redoDepth(state) > 0,
  };
}

/** The page of a Markdown file, open for editing in `element`. */
class MarkdownEditor {
  #file = new MarkdownFileService();
  #view;
  #options;
  #described = '';

  constructor(element, text, settingsLines, options) {
    this.#options = options;
    const state = EditorState.create({
      doc: this.#file.read(text, settingsLines),
      plugins: [history(), ...keyboard, tableEditing(), tidyTables, gapCursor(), dropCursor(), placeholder, propertiesFirst],
    });
    this.#view = new EditorView({ mount: element }, {
      state,
      attributes: { spellcheck: 'true', role: 'textbox', 'aria-multiline': 'true', 'aria-label': 'Page' },
      nodeViews: blockViews(options.placeImage),
      ...clipboard,
      handleDOMEvents: { mousedown: clickBelow, click: (view, event) => this.#click(event), focusin: () => this.#tellState(), focusout: () => setTimeout(() => this.#tellState()) },
      dispatchTransaction: transaction => this.#apply(transaction),
    });
    this.#tellState();
  }

  #apply(transaction) {
    this.#view.updateState(this.#view.state.apply(transaction));
    if (transaction.docChanged && !transaction.getMeta('fromFile')) this.#options.onChange(this.#file.write(this.#view.state.doc));
    this.#tellState();
  }

  #tellState() {
    if (!this.#view || this.#view.isDestroyed) return;
    const state = describe(this.#view.state);
    if (document.activeElement?.closest('.properties')) Object.assign(state, { block: 'properties', styles: [], list: '', isQuote: false, inTable: false, link: null, image: null });
    const described = JSON.stringify(state);
    if (described === this.#described) return;
    this.#described = described;
    this.#options.onState(state);
  }

  #click(event) {
    const box = event.target.closest('input[type=checkbox]');
    if (box) {
      const item = closest(this.#view.state.doc.resolve(this.#view.posAtDOM(box.closest('li'), 0)), node => node.type === nodes.list_item);
      this.#view.dispatch(this.#view.state.tr.setNodeAttribute(item.before, 'checked', !item.node.attrs.checked));
      return true;
    }
    return false;
  }

  /** Takes in a file changed elsewhere. Only the blocks that differ are replaced, and it can be undone. */
  setText(text, settingsLines) {
    const { doc } = this.#view.state;
    const fresh = this.#file.read(text, settingsLines);
    const shorter = Math.min(doc.childCount, fresh.childCount);
    let head = 0;
    let tail = 0;
    let start = 0;
    let end = doc.content.size;
    while (head < shorter && doc.child(head).eq(fresh.child(head))) {
      start += doc.child(head).nodeSize;
      head += 1;
    }
    while (tail < shorter - head && doc.child(doc.childCount - 1 - tail).eq(fresh.child(fresh.childCount - 1 - tail))) {
      end -= doc.child(doc.childCount - 1 - tail).nodeSize;
      tail += 1;
    }
    const blocks = [];
    for (let index = head; index < fresh.childCount - tail; index += 1) blocks.push(fresh.child(index));
    if (start !== end || blocks.length) this.#view.dispatch(this.#view.state.tr.replaceWith(start, end, blocks).setMeta('fromFile', true));
    this.#file.adopt(this.#view.state.doc, fresh);
  }

  get text() {
    return this.#file.write(this.#view.state.doc);
  }

  run(name, value) {
    commands[name]?.(value)(this.#view.state, this.#view.dispatch, this.#view);
    this.#view.focus();
  }

  /** The blocks on the page, with the lines of the file they come from. */
  get blocks() {
    const { starts } = this.#file;
    return [...this.#view.dom.children].flatMap((element, index) =>
      starts[index] ? [{ element, start: starts[index], end: Math.max(starts[index], (starts[index + 1] ?? starts[index] + 2) - 2) }] : []);
  }

  /** Puts the cursor at the start of the first text that begins at or after `line`. */
  focus(line) {
    if (line) {
      const { doc } = this.#view.state;
      const index = Math.max(0, this.#file.starts.findIndex((start, block) => start >= line && ![nodes.source, nodes.properties].includes(doc.child(block).type)));
      let position = 0;
      for (let before = 0; before < index; before += 1) position += doc.child(before).nodeSize;
      this.#view.dispatch(this.#view.state.tr.setSelection(TextSelection.near(doc.resolve(position))));
    }
    this.#view.focus();
  }

  close() {
    const element = this.#view.dom;
    this.#view.destroy();
    for (const name of element.getAttributeNames()) element.removeAttribute(name);
    element.replaceChildren();
  }
}

export const open = (...values) => new MarkdownEditor(...values);
