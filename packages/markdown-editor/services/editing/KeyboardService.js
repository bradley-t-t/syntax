import { baseKeymap, chainCommands, exitCode, newlineInCode, setBlockType, toggleMark } from 'prosemirror-commands';
import { redo, undo } from 'prosemirror-history';
import { InputRule, inputRules, textblockTypeInputRule, undoInputRule, wrappingInputRule } from 'prosemirror-inputrules';
import { keymap } from 'prosemirror-keymap';
import { liftListItem, sinkListItem, splitListItem } from 'prosemirror-schema-list';
import { TextSelection } from 'prosemirror-state';
import { goToNextCell } from 'prosemirror-tables';
import { schema } from '../../models/MarkdownSchema.js';
import { closest } from './BlockCommandService.js';
import { cellBelow, nextCell } from './TableCommandService.js';
import { insertBreak } from './TextCommandService.js';

const { nodes, marks } = schema;

/** Return in a list makes the next item, with a checkbox when this one has one. */
function newItem(state, dispatch) {
  const item = closest(state.selection.$from, node => node.type === nodes.list_item);
  return splitListItem(nodes.list_item, item && item.node.attrs.checked !== null ? { checked: false } : null)(state, dispatch);
}

/** Backspace at the start of a heading makes it plain text first. */
function plainFirst(state, dispatch) {
  const { $cursor } = state.selection;
  if (!$cursor || $cursor.parentOffset > 0 || $cursor.parent.type !== nodes.heading) return false;
  return setBlockType(nodes.paragraph)(state, dispatch);
}

/** The down arrow leaves code that ends the file. */
function leaveCode(state, dispatch) {
  const { $head, empty } = state.selection;
  if (!empty || !$head.parent.type.spec.code || $head.parent.textContent.slice($head.parentOffset).includes('\n')) return false;
  return $head.after() === state.doc.content.size && exitCode(state, dispatch);
}

function indentCode(state, dispatch) {
  if (!state.selection.$from.parent.type.spec.code) return false;
  dispatch?.(state.tr.insertText('  ').scrollIntoView());
  return true;
}

// Tab stays in the text, as it does in every editor.
const stay = () => true;

const keys = keymap({
  Enter: chainCommands(newlineInCode, cellBelow, newItem),
  'Shift-Enter': chainCommands(newlineInCode, insertBreak, stay),
  'Mod-Enter': exitCode,
  ArrowDown: leaveCode,
  Backspace: chainCommands(undoInputRule, plainFirst),
  Tab: chainCommands(nextCell, sinkListItem(nodes.list_item), indentCode, stay),
  'Shift-Tab': chainCommands(goToNextCell(-1), liftListItem(nodes.list_item), stay),
  // ProseMirror keeps these four from the menus.
  'Mod-b': toggleMark(marks.strong),
  'Mod-i': toggleMark(marks.em),
  'Mod-y': redo,
  'Mod-z': undo,
  'Shift-Mod-z': redo,
});

/** Turns text between two marks, such as `**bold**`, into that style. */
function styleRule(pattern, type) {
  return new InputRule(pattern, (state, match, start, end) => {
    const [all, before, words] = match;
    if (state.doc.rangeHasMark(start, end, marks.code)) return null;
    const from = start + before.length;
    const transaction = state.tr.delete(from, end);
    transaction.insert(from, schema.text(words, type.create().addToSet(state.doc.resolve(from).marks())));
    return all ? transaction.removeStoredMark(type) : null;
  });
}

const rules = inputRules({
  rules: [
    textblockTypeInputRule(/^(#{1,6})\s$/, nodes.heading, match => ({ level: match[1].length })),
    wrappingInputRule(/^\s*>\s$/, nodes.blockquote),
    new InputRule(/^\[([ xX]?)\]\s$/, (state, match, start, end) => {
      const item = closest(state.selection.$from, node => node.type === nodes.list_item);
      if (!item || state.selection.$from.index(item.depth) > 0) return null;
      return state.tr.delete(start, end).setNodeAttribute(item.before, 'checked', /x/i.test(match[1]));
    }),
    wrappingInputRule(/^\s*([-+*])\s$/, nodes.bullet_list, match => ({ marker: match[1] })),
    wrappingInputRule(/^(\d{1,9})([.)])\s$/, nodes.ordered_list, match => ({ start: Number(match[1]), marker: match[2] }),
      (match, list) => list.attrs.start + list.childCount === Number(match[1])),
    textblockTypeInputRule(/^```$/, nodes.code_block),
    new InputRule(/^(---|\*\*\*|___)$/, (state, match, start) => {
      const { $from } = state.selection;
      if ($from.parent.type !== nodes.paragraph || $from.depth !== 1) return null;
      const position = $from.before();
      const transaction = state.tr.replaceWith(position, $from.after(), [nodes.horizontal_rule.create(), nodes.paragraph.create()]);
      return start ? transaction.setSelection(TextSelection.create(transaction.doc, position + 2)) : null;
    }),
    styleRule(/(^|[^*\w])\*\*([^*\s](?:[^*]*[^*\s])?)\*\*$/, marks.strong),
    styleRule(/(^|[^*\w])\*([^*\s](?:[^*]*[^*\s])?)\*$/, marks.em),
    styleRule(/(^|[^_\w])_([^_\s](?:[^_]*[^_\s])?)_$/, marks.em),
    styleRule(/(^|[^~])~~([^~\s](?:[^~]*[^~\s])?)~~$/, marks.strike),
    styleRule(/(^|[^`])`([^`]+)`$/, marks.code),
  ],
});

export const keyboard = [rules, keys, keymap(baseKeymap)];

/** A click under the last block starts a new line there when that block has no room for text of its own. */
export function clickBelow(view, event) {
  const last = view.dom.lastElementChild;
  if (event.target !== view.dom || !last || event.clientY <= last.getBoundingClientRect().bottom) return false;
  const { doc } = view.state;
  if (doc.lastChild.type === nodes.paragraph) return false;
  const transaction = view.state.tr.insert(doc.content.size, nodes.paragraph.create());
  view.dispatch(transaction.setSelection(TextSelection.atEnd(transaction.doc)));
  view.focus();
  event.preventDefault();
  return true;
}
