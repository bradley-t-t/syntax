import { toggleMark } from 'prosemirror-commands';
import { NodeSelection, TextSelection } from 'prosemirror-state';
import { schema } from '../../models/MarkdownSchema.js';

const { nodes, marks } = schema;

/** The link the cursor is in, or the one that starts the selection, with where it starts and ends. */
export function linkAround(state) {
  const { $from, empty } = state.selection;
  const { parent } = $from;
  if (!parent.inlineContent) return null;
  const start = $from.start();
  let found = null;
  parent.forEach((node, offset) => {
    const mark = marks.link.isInSet(node.marks);
    const from = start + offset;
    const to = from + node.nodeSize;
    if (found?.isOpen && mark?.eq(found.mark)) found.to = to;
    else if (found?.isOpen) found.isOpen = false;
    const touches = from <= $from.pos && (empty ? to >= $from.pos : to > $from.pos);
    if (mark && touches && !found) {
      found = { mark, from, to, isOpen: true };
      // Words before this one with another style belong to the same link.
      for (let index = $from.parent.childCount, position = from; index > 0; index -= 1) {
        const before = state.doc.resolve(position).nodeBefore;
        if (!before || !mark.isInSet(before.marks)) break;
        position -= before.nodeSize;
        found.from = position;
      }
    }
  });
  return found;
}

/** A bare domain gets a scheme. Anything else is taken as it is: an address, or a file beside this one. */
function completed(address) {
  const text = address.trim();
  if (/^[\w.+-]+@[\w-]+\.[\w.]+$/.test(text)) return `mailto:${text}`;
  return /^(www\.|[\w-]+(\.[\w-]+)*\.(com|org|net|io|dev|app|co|edu|gov)(?=[/:?#]|$))/i.test(text) ? `https://${text}` : text;
}

const setLink = ({ href, text }) => (state, dispatch) => {
  const link = linkAround(state);
  const { from, to, empty } = state.selection;
  const address = completed(href);
  if (!address || !state.selection.$from.parent.inlineContent) return false;
  if (dispatch) {
    const mark = marks.link.create({ href: address, title: link?.mark.attrs.title ?? '', written: !text && !link && empty ? address : null });
    const transaction = state.tr;
    const range = link ?? { from, to };
    const current = transaction.doc.textBetween(range.from, range.to);
    if ((!link && empty) || (text && text !== current)) {
      const words = schema.text(text || address, state.storedMarks ?? state.selection.$from.marks());
      transaction.replaceWith(range.from, range.to, words.mark(mark.addToSet(words.marks)));
      transaction.setSelection(TextSelection.create(transaction.doc, range.from + words.nodeSize));
    } else {
      transaction.removeMark(range.from, range.to, marks.link).addMark(range.from, range.to, mark);
    }
    dispatch(transaction.removeStoredMark(marks.link).scrollIntoView());
  }
  return true;
};

function removeLink(state, dispatch) {
  const link = linkAround(state);
  if (!link) return false;
  dispatch?.(state.tr.removeMark(link.from, link.to, marks.link));
  return true;
}

export const selectedImage = state => (state.selection instanceof NodeSelection && state.selection.node.type === nodes.image ? state.selection.node : null);

const setImage = ({ src, alt }) => (state, dispatch) => {
  const image = selectedImage(state);
  if (!image && (!state.selection.$from.parent.inlineContent || state.selection.$from.parent.type.spec.code)) return false;
  dispatch?.(state.tr.replaceSelectionWith(nodes.image.create({ src: src.trim(), alt, title: image?.attrs.title ?? '' }), false).scrollIntoView());
  return true;
};

function clearFormatting(state, dispatch) {
  const { from, to, empty } = state.selection;
  if (empty) return false;
  const transaction = state.tr;
  for (const type of [marks.strong, marks.em, marks.strike, marks.code, marks.link]) transaction.removeMark(from, to, type);
  dispatch?.(transaction);
  return true;
}

export function insertBreak(state, dispatch) {
  const { parent } = state.selection.$from;
  if (!parent.inlineContent || parent.type.spec.code || parent.type === nodes.heading) return false;
  dispatch?.(state.tr.replaceSelectionWith(nodes.hard_break.create()).scrollIntoView());
  return true;
}

export const textCommands = {
  bold: () => toggleMark(marks.strong),
  italic: () => toggleMark(marks.em),
  strike: () => toggleMark(marks.strike),
  code: () => toggleMark(marks.code),
  link: setLink,
  removeLink: () => removeLink,
  image: setImage,
  lineBreak: () => insertBreak,
  clearFormatting: () => clearFormatting,
};
