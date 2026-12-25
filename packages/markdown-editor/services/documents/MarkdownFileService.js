import { schema } from '../../models/MarkdownSchema.js';
import { readBlocks, readDefinitions } from './MarkdownReaderService.js';
import { isBlank, markerAfter, needsNoGap, writeBlock } from './MarkdownWriterService.js';

const { nodes } = schema;
const isList = node => node.type === nodes.bullet_list || node.type === nodes.ordered_list;

/** Keeps a file and its page the same. A block nobody edits keeps the text it has in the file, to the letter. */
export class MarkdownFileService {
  /** The text of each block, and the lines around it. */
  #written = new WeakMap();
  /** The blocks first read, by what they say, so that undoing an edit brings their text back. */
  #originals = new Map();
  #head = '';
  #tail = '\n';
  /** The line each block starts on, counted from 1. */
  starts = [];

  /** `settingsLines` is how many lines at the top belong to the front matter. */
  read(text, settingsLines) {
    const lines = text.split('\n');
    const settings = lines.slice(1, settingsLines - 1).join('\n');
    const blocks = readBlocks('\n'.repeat(settingsLines) + lines.slice(settingsLines).join('\n'));
    if (settingsLines) blocks.unshift({ node: nodes.properties.create({ text: settings }), start: 0, end: settingsLines });
    this.#originals.clear();
    this.starts = [];
    let end = 0;
    let previous = null;
    for (const block of blocks) {
      let last = Math.min(block.end, lines.length);
      while (last > block.start + 1 && !lines[last - 1].trim()) last -= 1;
      const gap = lines.slice(end, block.start).map(line => `${line}\n`).join('');
      const entry = { text: lines.slice(block.start, last).join('\n'), previous, before: previous ? `\n${gap}` : '', after: null, marker: block.node.attrs.marker };
      if (previous) this.#written.get(previous).after = entry.before; else this.#head = gap;
      this.#written.set(block.node, entry);
      const key = block.node.textContent;
      this.#originals.set(key, [...(this.#originals.get(key) ?? []), block.node]);
      this.starts.push(block.start + 1);
      previous = block.node;
      end = last;
    }
    this.#tail = previous ? lines.slice(end).map(line => `\n${line}`).join('') : '\n';
    if (!previous) this.#head = '';
    const page = blocks.map(block => block.node);
    // The properties have no place for the cursor.
    if (blocks.length <= (settingsLines ? 1 : 0)) page.push(nodes.paragraph.create());
    return nodes.doc.create(null, page);
  }

  write(doc) {
    const environment = this.#environment(doc);
    let result = this.#head;
    let line = 1 + result.split('\n').length - 1;
    let previous = null;
    let previousMarker = null;
    this.starts = [];
    doc.forEach(node => {
      if (isBlank(node) && !this.#written.get(node)?.text) {
        this.starts.push(line);
        return;
      }
      let entry = this.#entry(node);
      const marker = isList(node) ? markerAfter(previous, node, previousMarker) : undefined;
      // Code told by its indent alone would join a list above it.
      const joinsList = previous && isList(previous) && entry?.previous !== previous && /^\s/.test(entry?.text ?? '');
      if (!entry || (marker && marker !== entry.marker) || joinsList) entry = { ...entry, text: writeBlock(node, environment, { marker }), marker };
      const gap = previous ? this.#gap(previous, node, entry) : '';
      if (previous) this.#written.get(previous).after = gap;
      this.#written.set(node, { ...entry, previous, before: gap });
      line += gap.split('\n').length - 1;
      this.starts.push(line);
      line += entry.text.split('\n').length - 1;
      result += gap + entry.text;
      previous = node;
      previousMarker = marker;
    });
    return previous ? result + this.#tail : '';
  }

  /** Gives the blocks on the page the text of the equal ones just read, which may be laid out in another way. */
  adopt(doc, fresh) {
    if (doc.childCount !== fresh.childCount) return;
    doc.forEach((node, offset, index) => {
      const entry = this.#written.get(fresh.child(index));
      if (entry) this.#written.set(node, { ...entry, previous: index ? doc.child(index - 1) : null });
    });
  }

  #entry(node) {
    const entry = this.#written.get(node);
    if (entry) return entry;
    const original = this.#originals.get(node.textContent)?.find(other => other.eq(node));
    return original && this.#written.get(original);
  }

  #gap(previous, node, entry) {
    const before = this.#written.get(previous);
    if (entry.before && entry.previous === previous) return entry.before;
    const gap = entry.before || before.after || '\n\n';
    if (gap.split('\n').length > 2) return gap;
    // A heading underlined in the file would take the line above it along.
    const isSafe = needsNoGap(previous, node) && !(node.type === nodes.heading && entry.text.includes('\n')) && !/^\s/.test(entry.text);
    return isSafe ? gap : '\n\n';
  }

  #environment(doc) {
    const footnotes = new Set();
    const definitions = [];
    doc.descendants(node => {
      if (node.type === nodes.footnote) footnotes.add(node.attrs.label);
      if (node.type === nodes.source && node.attrs.kind === 'definition') definitions.push(node.textContent);
      return !node.isTextblock;
    });
    return { footnotes, references: definitions.length ? readDefinitions(definitions) : {} };
  }
}
