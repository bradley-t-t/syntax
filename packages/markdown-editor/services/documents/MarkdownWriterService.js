import { schema } from '../../models/MarkdownSchema.js';
import { writeInline } from './InlineWriterService.js';
import { spacing, writtenText } from './MarkdownReaderService.js';

const { nodes } = schema;

const isList = node => node.type === nodes.bullet_list || node.type === nodes.ordered_list;
const indent = (text, width) => text.replace(/\n(?=[^\n])/g, `\n${' '.repeat(width)}`);

/** A block with nothing in it leaves no trace in a file. */
export const isBlank = node => node.type === nodes.paragraph && !node.content.size && !writtenText.get(node);

function writeCodeBlock(node) {
  const text = node.textContent;
  const language = node.attrs.language.replace(/\n/g, ' ').trim();
  const character = language.includes('`') ? '~' : '`';
  const longest = Math.max(2, ...(text.match(new RegExp(`${character}{3,}`, 'g')) ?? []).map(run => run.length));
  const fence = character.repeat(longest + 1);
  return `${fence}${language}\n${text}${text ? '\n' : ''}${fence}`;
}

function writeTable(table, environment) {
  const rows = [];
  const written = [];
  table.forEach(row => {
    written.push(writtenText.get(row));
    const cells = [];
    row.forEach(cell => cells.push(writeText(cell, 'cell', environment).replace(/(?<!\\)\|/g, '\\|').replaceAll('\n', ' ')));
    rows.push(cells);
  });
  const aligns = [];
  table.firstChild.forEach(cell => aligns.push(cell.attrs.align));
  const segments = table.attrs.rule.replace(/^\s*\||\|\s*$/g, '').split('|');
  const keepsRule = segments.length === aligns.length && segments.every((segment, column) => {
    const [, left, right] = /^\s*(:?)-+(:?)\s*$/.exec(segment) ?? [];
    return aligns[column] === (left && right ? 'center' : left ? 'left' : right ? 'right' : null);
  });
  const widths = keepsRule ? segments.map(segment => segment.trim().length) : aligns.map((align, column) => Math.max(3, ...rows.map(row => [...(row[column] ?? '')].length)));
  // One long cell would push every other row far to the right.
  const width = column => (widths[column] > 40 && !keepsRule ? 3 : widths[column]);
  const rules = aligns.map((align, column) => {
    const dashes = '-'.repeat(width(column) - (align === 'center' ? 2 : align ? 1 : 0));
    return `${align === 'left' || align === 'center' ? ':' : ''}${dashes}${align === 'right' || align === 'center' ? ':' : ''}`;
  });
  const line = cells => `| ${aligns.map((align, column) => (cells[column] ?? '').padEnd(width(column))).join(' | ')} |`;
  const lines = rows.map((cells, index) => (keepsRule && written[index]) || line(cells));
  return [lines[0], keepsRule ? table.attrs.rule : line(rules), ...lines.slice(1)].join('\n');
}

/** Whether an empty line goes between two blocks: as in the file, where either is still as it was there. */
const isApart = (first, second, otherwise) => spacing.get(second)?.before ?? spacing.get(first)?.after ?? otherwise;

function writeList(list, environment, marker) {
  let result = '';
  list.forEach((item, offset, index) => {
    const bullet = list.type === nodes.bullet_list ? marker : `${list.attrs.start + index}${marker}`;
    const box = item.attrs.checked === null ? '' : item.attrs.checked ? '[x] ' : '[ ] ';
    const content = writeBlocks(item, environment, { tight: list.attrs.tight, inItem: item.attrs.checked === null });
    // Code or HTML on the line of a checkbox would be read as text.
    const { indent: before, padding } = list.attrs;
    const start = ' '.repeat(before) + bullet + ' '.repeat(padding);
    if (index) result += isApart(list.child(index - 1), item, !list.attrs.tight) ? '\n\n' : '\n';
    result += `${start}${box}${indent(content, start.length)}`.replace(/ +$/, box ? ' ' : '');
  });
  return result;
}

function writeText(node, place, environment) {
  return writtenText.get(node) ?? writeInline(node, place, environment);
}

/** Lists side by side are one list in a file unless their markers differ. */
export function markerAfter(previous, list, previousMarker) {
  const { marker } = list.attrs;
  if (previous?.type !== list.type || previousMarker !== marker) return marker;
  if (list.type === nodes.ordered_list) return marker === '.' ? ')' : '.';
  return marker === '-' ? '*' : '-';
}

export function writeBlock(node, environment, { inItem = false, marker = node.attrs.marker } = {}) {
  switch (node.type) {
    case nodes.paragraph: return writeText(node, inItem ? 'item' : 'block', environment);
    case nodes.heading: return `${'#'.repeat(node.attrs.level)} ${writeText(node, 'line', environment).replaceAll('\n', ' ').replace(/(^|\s)(#+)$/, '$1\\$2')}`.trimEnd();
    case nodes.blockquote: return writeBlocks(node, environment).split('\n').map(line => `> ${line}`.trimEnd()).join('\n');
    case nodes.bullet_list:
    case nodes.ordered_list: return writeList(node, environment, marker);
    case nodes.code_block: return writeCodeBlock(node);
    case nodes.source: return node.textContent;
    case nodes.properties: return node.attrs.text.trim() ? `---\n${node.attrs.text}\n---` : '';
    case nodes.footnote: return `[^${node.attrs.label}]: ${indent(writeBlocks(node, environment), 4)}`.trimEnd();
    case nodes.horizontal_rule: return node.attrs.marker;
    default: return writeTable(node, environment);
  }
}

/** Whether two blocks stay apart with no empty line between them. */
export function needsNoGap(first, second) {
  if (first.type === nodes.heading || first.type === nodes.horizontal_rule) return !isList(second) || first.type === nodes.heading;
  if (second.type === nodes.heading || (second.type === nodes.code_block && first.type !== nodes.source)) return true;
  if (first.type === nodes.code_block) return true;
  if (first.type !== nodes.paragraph || !isList(second)) return false;
  // Only a list that starts at 1 and with text can follow a paragraph's last line.
  const text = second.firstChild.firstChild;
  return (second.type === nodes.bullet_list || second.attrs.start === 1) && text.type === nodes.paragraph && text.content.size > 0;
}

function writeBlocks(parent, environment, { tight = false, inItem = false } = {}) {
  let result = '';
  let previous = null;
  let previousMarker = null;
  parent.forEach((node, offset, index) => {
    if (isBlank(node) && index > 0) return;
    const marker = isList(node) ? markerAfter(previous, node, previousMarker) : undefined;
    const text = writeBlock(node, environment, { inItem: inItem && index === 0, marker });
    if (previous) result += !isApart(previous, node, !tight) && needsNoGap(previous, node) ? '\n' : isBlank(previous) ? '\n' : '\n\n';
    result += text;
    previous = node;
    previousMarker = marker;
  });
  return result;
}
