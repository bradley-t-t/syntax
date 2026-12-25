import { Slice } from 'prosemirror-model';
import { schema } from '../../models/MarkdownSchema.js';
import { MarkdownFileService } from '../documents/MarkdownFileService.js';
import { readBlocks } from '../documents/MarkdownReaderService.js';

const { nodes } = schema;

/** Pasted text is read as Markdown. */
function readText(text, $context, isPlain) {
  if (isPlain) return undefined;
  const doc = nodes.doc.createAndFill(null, readBlocks(text.replace(/\r\n?/g, '\n')).map(block => block.node));
  return Slice.maxOpen(doc.content);
}

/** Words copied from one paragraph stay plain. Anything longer is copied as Markdown for apps that take only text. */
function writeText(slice) {
  const { content } = slice;
  if (content.childCount === 1 && content.firstChild.isTextblock) return content.firstChild.textBetween(0, content.firstChild.content.size, '\n', '\n');
  const isInline = content.firstChild?.isInline;
  const doc = nodes.doc.createAndFill(null, isInline ? nodes.paragraph.create(null, content) : content);
  return doc ? new MarkdownFileService().write(doc).trim() : content.textBetween(0, content.size, '\n\n');
}

export const clipboard = {
  clipboardTextParser: readText,
  clipboardTextSerializer: writeText,
  handlePaste(view, event) {
    // Code editors also copy how their text looks, which would hide what it says.
    if (!event.clipboardData?.types.includes('vscode-editor-data')) return false;
    view.pasteText(event.clipboardData.getData('text/plain'));
    return true;
  },
};
