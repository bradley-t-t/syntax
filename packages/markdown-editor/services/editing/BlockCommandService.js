import { lift, setBlockType, wrapIn } from 'prosemirror-commands';
import { liftListItem, sinkListItem, wrapInList } from 'prosemirror-schema-list';
import { NodeSelection, TextSelection } from 'prosemirror-state';
import { schema } from '../../models/MarkdownSchema.js';

const { nodes } = schema;

export const isList = node => node.type === nodes.bullet_list || node.type === nodes.ordered_list;

/** The closest block around the selection that `matches`, with its depth. */
export function closest($position, matches) {
  for (let { depth } = $position; depth > 0; depth -= 1) if (matches($position.node(depth))) return { node: $position.node(depth), depth, before: $position.before(depth) };
  return null;
}

/** `bullet`, `ordered` or `task`. Empty outside a list. */
export function listKind(state) {
  const { $from } = state.selection;
  const list = closest($from, isList);
  if (!list) return '';
  if ($from.node(list.depth + 1)?.attrs.checked !== null) return 'task';
  return list.node.type === nodes.bullet_list ? 'bullet' : 'ordered';
}

export const isTask = { bullet: null, ordered: null, task: false };

function changeItems(transaction, from, to, checked) {
  transaction.doc.nodesBetween(from, to, (node, position) => {
    if (node.type !== nodes.list_item || (node.attrs.checked === null) === (checked === null)) return;
    transaction.setNodeAttribute(position, 'checked', checked);
  });
}

function toggleList(kind) {
  return (state, dispatch) => {
    const type = kind === 'ordered' ? nodes.ordered_list : nodes.bullet_list;
    const current = listKind(state);
    if (current === kind) return liftListItem(nodes.list_item)(state, dispatch);
    const { from, to } = state.selection;
    if (!current) {
      return wrapInList(type)(state, dispatch && (transaction => {
        if (kind === 'task') changeItems(transaction, transaction.selection.from, transaction.selection.to, false);
        dispatch(transaction);
      }));
    }
    if (dispatch) {
      const list = closest(state.selection.$from, isList);
      const { tight, indent } = list.node.attrs;
      const transaction = state.tr;
      if (list.node.type !== type) transaction.setNodeMarkup(list.before, type, { tight, indent });
      changeItems(transaction, from, to, isTask[kind]);
      dispatch(transaction.scrollIntoView());
    }
    return true;
  };
}

function toggleQuote(state, dispatch) {
  const quote = closest(state.selection.$from, node => node.type === nodes.blockquote);
  if (!quote) return wrapIn(nodes.blockquote)(state, dispatch);
  const { $from, $to } = state.selection;
  const range = $from.blockRange($to, node => node.type === nodes.blockquote);
  if (!range) return lift(state, dispatch);
  dispatch?.(state.tr.lift(range, quote.depth - 1).scrollIntoView());
  return true;
}

/** Turns the text of the selected blocks into one code block, or a code block into text. */
function toggleCode(state, dispatch) {
  const { $from, $to } = state.selection;
  if ($from.parent.type === nodes.code_block) {
    const lines = $from.parent.textContent.split('\n').map(line => nodes.paragraph.create(null, line ? schema.text(line) : null));
    dispatch?.(state.tr.replaceWith($from.before(), $from.after(), lines).scrollIntoView());
    return true;
  }
  const range = $from.blockRange($to);
  if (!range || !range.parent.canReplaceWith(range.startIndex, range.endIndex, nodes.code_block)) return false;
  if (dispatch) {
    const text = state.doc.textBetween(range.start, range.end, '\n', '\n');
    const transaction = state.tr.replaceWith(range.start, range.end, nodes.code_block.create(null, text ? schema.text(text) : null));
    dispatch(transaction.setSelection(TextSelection.create(transaction.doc, range.start + 1 + text.length)).scrollIntoView());
  }
  return true;
}

/** Puts a block after the one with the cursor, or in the place of an empty one. */
export function insertBlock(block, selectInside = false) {
  return (state, dispatch) => {
    const { $from } = state.selection;
    const table = closest($from, node => node.type === nodes.table);
    const depth = table?.depth ?? Math.max($from.depth, 1);
    const isEmpty = !table && $from.parent.type === nodes.paragraph && !$from.parent.content.size;
    const start = $from.depth === 0 ? $from.pos : isEmpty ? $from.before(depth) : $from.after(depth);
    const end = isEmpty ? $from.after(depth) : start;
    const transaction = state.tr.replaceWith(start, end, block);
    if (selectInside) {
      transaction.setSelection(TextSelection.near(transaction.doc.resolve(start + 1)));
    } else {
      const after = start + block.nodeSize;
      const $after = transaction.doc.resolve(after);
      if (!$after.nodeAfter?.isTextblock) transaction.insert(after, nodes.paragraph.create());
      transaction.setSelection(TextSelection.near(transaction.doc.resolve(after + 1)));
    }
    dispatch?.(transaction.scrollIntoView());
    return true;
  };
}

/** A numbered mark in the text, and its note at the end of the file. */
function insertFootnote(state, dispatch) {
  const { $from, to } = state.selection;
  if (!$from.parent.inlineContent || $from.parent.type.spec.code) return false;
  if (dispatch) {
    const labels = new Set();
    state.doc.descendants(node => void labels.add(node.attrs.label));
    let number = 1;
    while (labels.has(String(number))) number += 1;
    const label = String(number);
    const transaction = state.tr.insert(to, nodes.footnote_reference.create({ label }));
    const end = transaction.doc.content.size;
    transaction.insert(end, nodes.footnote.create({ label }, nodes.paragraph.create()));
    dispatch(transaction.setSelection(TextSelection.create(transaction.doc, end + 2)).scrollIntoView());
  }
  return true;
}

function removeBlock(state, dispatch) {
  const { selection } = state;
  if (selection instanceof NodeSelection) {
    dispatch?.(state.tr.deleteSelection());
    return true;
  }
  return false;
}

const inTextblock = (type, attributes) => (state, dispatch) => {
  // The heading's own command again makes it plain text.
  const { parent } = state.selection.$from;
  const isSame = type === nodes.heading && parent.type === type && parent.attrs.level === attributes.level;
  return setBlockType(isSame ? nodes.paragraph : type, isSame ? null : attributes)(state, dispatch);
};

export const blockCommands = {
  paragraph: () => (state, dispatch) => (state.selection.$from.parent.type === nodes.code_block ? toggleCode(state, dispatch) : setBlockType(nodes.paragraph)(state, dispatch)),
  ...Object.fromEntries([1, 2, 3, 4, 5, 6].map(level => [`heading${level}`, () => inTextblock(nodes.heading, { level })])),
  quote: () => toggleQuote,
  codeBlock: () => toggleCode,
  bulletList: () => toggleList('bullet'),
  orderedList: () => toggleList('ordered'),
  taskList: () => toggleList('task'),
  indent: () => sinkListItem(nodes.list_item),
  outdent: () => liftListItem(nodes.list_item),
  rule: () => insertBlock(nodes.horizontal_rule.create()),
  html: () => insertBlock(nodes.source.create({ kind: 'html' }), true),
  footnote: () => insertFootnote,
  removeBlock: () => removeBlock,
};

