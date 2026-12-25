import { schema } from '../../models/MarkdownSchema.js';
import { readBlocks, readLine } from './MarkdownReaderService.js';

const { nodes, marks } = schema;
const emphasis = [marks.strong, marks.em, marks.strike];

/** Escaped, none of these start anything. */
const special = /[\\`*_[\]<>~&]|:(?=\/\/)|@(?=\w)|!(?=\[)/g;
const blockStart = /^(\s*)([#>+\-=|]|\d{1,9}(?=[.)]))/;

const isBare = (mark, text) => mark.attrs.written === text || (mark.attrs.written !== null && /^https?:\/\/\S+$/.test(text));

/** The text and pictures of a block, one part for each change of style. Emphasis never starts or ends with a space. */
function parts(block) {
  const all = [];
  block.forEach(node => {
    const find = type => node.marks.find(mark => mark.type === type);
    const base = { code: Boolean(find(marks.code)), wrap: Boolean(find(marks.wrap)), marks: node.marks.filter(mark => mark.type !== marks.code && mark.type !== marks.wrap) };
    if (!node.isText) {
      all.push({ ...base, node, text: '' });
    } else if (base.wrap) {
      all.push({ ...base, code: false, text: node.text });
    } else {
      for (const text of base.code ? [node.text] : node.text.split(/([ \t\n]+|\s)/)) if (text) all.push({ ...base, text });
    }
  });
  const isSpace = part => part && !part.node && !part.code && !part.text.trim();
  const isPlainSpace = part => part && !part.node && !part.code && /^[ \t\n]*$/.test(part.text);
  const edge = part => !part || isSpace(part) || part.node?.type === nodes.hard_break;
  const end = part => isPlainSpace(part) || part?.node?.type === nodes.hard_break;
  for (const type of emphasis) {
    const has = part => part?.marks.some(mark => mark.type === type);
    for (const step of [1, -1]) {
      for (let index = step === 1 ? 0 : all.length - 1; all[index]; index += step) {
        const part = all[index];
        if (has(part) && edge(part) && !has(all[index - step])) part.marks = part.marks.filter(mark => mark.type !== type);
      }
    }
  }
  while (end(all[0])) all.shift();
  while (end(all.at(-1))) all.pop();
  // No line starts or ends with a space.
  return all.filter((part, index) => {
    const besides = [all[index - 1], all[index + 1]];
    if (besides.some(other => other?.node?.type === nodes.hard_break)) return !part.wrap && !isPlainSpace(part);
    return !isPlainSpace(part) || part.wrap || !besides.some(other => other?.wrap);
  });
}

const linkText = (list, mark) => list.filter(part => part.marks.some(other => other.eq(mark))).map(part => part.text).join('');
const isAddress = (list, mark) => mark.type === marks.link && (isBare(mark, linkText(list, mark)) || mark.attrs.href === linkText(list, mark));

/** The links that show their own address. */
const addresses = list => list.flatMap(part => part.marks.filter(mark => isAddress(list, mark)).map(mark => linkText(list, mark)));

/** Equal for two blocks that look the same. An address counts as plain text, as a file links it by itself. */
function meaning(list) {
  const result = [];
  for (const part of list) {
    const style = part.marks
      .filter(mark => (mark.type === marks.link ? !isAddress(list, mark) : !part.wrap))
      .map(mark => (mark.type === marks.link ? `link ${mark.attrs.href} ${mark.attrs.title}` : mark.type.name));
    const key = JSON.stringify([style.sort(), part.code]);
    const text = part.wrap ? '\n' : part.text;
    if (part.node) result.push([key, `${part.node.type.name} ${JSON.stringify(part.node.attrs)}`]);
    else if (result.at(-1)?.[0] === key && result.at(-1)[2]) result.at(-1)[1] += text;
    else result.push([key, text, true]);
  }
  return JSON.stringify(result);
}

function writeCode(text) {
  const longest = Math.max(0, ...(text.match(/`+/g) ?? []).map(run => run.length));
  let fence = '`';
  if (longest) while (text.match(new RegExp(`(?<!\`)${fence}(?!\`)`))) fence += '`';
  const padding = /^`|`$/.test(text) || (/^ .* $/s.test(text) && text.trim()) ? ' ' : '';
  return fence + padding + text + padding + fence;
}

const address = href => (/^[^\s<>()]+$/.test(href) ? href : `<${href.replace(/[<>\n]/g, character => encodeURIComponent(character))}>`);
const quoted = title => (title ? ` "${title.replace(/["\\]/g, '\\$&')}"` : '');

function writeNode(node, inCell) {
  switch (node.type) {
    case nodes.hard_break: return inCell ? '<br>' : '\\\n';
    case nodes.image: return `![${node.attrs.alt.replace(/[[\]\\]/g, '\\$&')}](${address(node.attrs.src)}${quoted(node.attrs.title)})`;
    case nodes.footnote_reference: return `[^${node.attrs.label}]`;
    default: return node.attrs.source;
  }
}

/** Every way to write the same words, the plainest first. */
const manners = [
  {}, { brackets: true }, { swaps: true }, { escapes: true }, { escapes: true, swaps: true }, { escapes: true, guards: true }, { escapes: true, guards: true, swaps: true },
  { escapes: true, guards: true, brackets: true },
];

const code = character => `&#${character.codePointAt(0)};`;
const isWord = character => /[\p{L}\p{N}]/u.test(character ?? '');

/**
 * Markdown sees no style where a marker has a space on its inner side, or punctuation there and a word on the outer side. Such a
 * space or letter is written as a code, which counts as punctuation.
 */
function guardMarkers(pieces) {
  // A style that starts or ends at the end of a line does so on the other side of it.
  const trade = index => { [pieces[index], pieces[index + 1]] = [pieces[index + 1], pieces[index]]; };
  for (let index = pieces.length - 2; index >= 0; index -= 1) if (pieces[index].side === 1 && pieces[index + 1].isWrap) trade(index);
  for (let index = 0; index < pieces.length - 1; index += 1) if (pieces[index].isWrap && pieces[index + 1].side === -1) trade(index);
  const isMarker = piece => piece?.side !== undefined;
  const swap = (piece, at) => {
    const characters = [...piece.text];
    piece[at === 0 ? 'lead' : 'last'] = code(characters.at(at));
    characters.splice(at, 1);
    piece.text = characters.join('');
  };
  const markers = pieces.flatMap((piece, index) => (isMarker(piece) ? [[index, piece.side]] : []));
  const facing = (index, step) => {
    let next = index + step;
    while (isMarker(pieces[next])) next += step;
    return { piece: pieces[next], at: step === 1 ? 0 : -1, isNear: next === index + step };
  };
  const characterOf = ({ piece, at }) => (!piece?.isText || (at === 0 ? piece.lead : piece.last) ? '' : [...piece.text].at(at));
  for (const [index, side] of markers) {
    const inner = facing(index, side);
    if (/^\s$/.test(characterOf(inner))) swap(inner.piece, inner.at);
  }
  for (const [index, side] of markers) {
    const inner = facing(index, side);
    const outer = facing(index, -side);
    if (outer.isNear && isWord(characterOf(outer)) && !(inner.isNear && isWord(characterOf(inner)))) swap(outer.piece, outer.at);
  }
}

/** An address takes in a backslash that follows it. */
const endsInAddress = piece => /(:\/\/|www\.|@)\S*$/.test(piece?.text ?? '');

function write(list, { escapes, swaps, guards, brackets }, place) {
  const pieces = [];
  const isInCell = place !== 'block' && place !== 'item';
  let open = [];
  let isLineStart = true;
  const add = text => pieces.push({ text });
  const marker = mark => (mark.type === marks.em || mark.type === marks.strong
    ? (swaps ? { '*': '_', _: '*' }[mark.attrs.marker] : mark.attrs.marker).repeat(mark.type === marks.strong ? 2 : 1)
    : '~~');
  const linkText = (mark, from) => {
    let text = '';
    for (let index = from; list[index]?.marks.some(other => other.eq(mark)); index += 1) text += list[index].node ? '\n' : list[index].text;
    return text;
  };
  // An address cannot change its style halfway and still be found.
  const isAlike = (from, to) => list.slice(from, to).every(part => !part.code && part.marks.length === list[from].marks.length && part.marks.every(mark => mark.isInSet(list[from].marks)));
  const close = ({ mark, bare }) => {
    if (mark.type !== marks.link) pieces.push({ text: marker(mark), side: -1 });
    else if (!bare) add(`](${address(mark.attrs.href)}${quoted(mark.attrs.title)})`);
    else if (mark.attrs.isAngled) add('>');
  };
  list.forEach((part, index) => {
    let kept = 0;
    while (kept < open.length && part.marks.some(mark => mark.eq(open[kept].mark))) kept += 1;
    open.slice(kept).reverse().forEach(close);
    open = open.slice(0, kept);
    const reach = mark => {
      let end = index;
      while (list[end]?.marks.some(other => other.eq(mark))) end += 1;
      return end;
    };
    const fresh = part.marks.filter(mark => !open.some(entry => entry.mark.eq(mark))).sort((a, b) => reach(b) - reach(a));
    for (const mark of fresh) {
      const isLink = mark.type === marks.link;
      const bare = isLink && !brackets && isBare(mark, linkText(mark, index)) && isAlike(index, reach(mark));
      open.push({ mark, bare });
      if (!isLink) pieces.push({ text: marker(mark), side: 1 });
      else if (!bare) add('[');
      else if (mark.attrs.isAngled) add('<');
    }
    if (part.wrap) pieces.push({ text: place === 'line' ? ' ' : '\n', isWrap: true });
    else if (part.node?.type === nodes.hard_break && !isInCell && endsInAddress(pieces.at(-1))) add('  \n');
    else if (part.node) add(writeNode(part.node, isInCell));
    else if (part.code) add(writeCode(part.text));
    else pieces.push({ text: part.text, isText: !open.some(entry => entry.bare), isLineStart });
    isLineStart = part.wrap || part.node?.type === nodes.hard_break;
  });
  open.reverse().forEach(close);
  if (guards) guardMarkers(pieces);
  return pieces.map(piece => (piece.lead ?? '') + (escapes && piece.isText ? escape(piece) : piece.text) + (piece.last ?? '')).join('');
}

function escape({ text, isLineStart, lead }) {
  const escaped = text.replace(special, '\\$&');
  if (!isLineStart || lead) return escaped;
  return escaped.replace(blockStart, (all, space, start) => space + (/\d/.test(start) ? code(start) + start.slice(1) : `\\${start}`));
}

/** Reads what was written back, as the only block of a file, of an item, or as one line. */
function readBack(text, place, environment) {
  if (place === 'line' || place === 'cell') return readLine(text, environment);
  const lines = place === 'item' ? `- ${text.replaceAll('\n', '\n  ')}` : text;
  const blocks = readBlocks(lines, { ...environment });
  let node = blocks.length === 1 ? blocks[0].node : null;
  if (place === 'item') node = node?.childCount === 1 && node.firstChild.childCount === 1 && node.firstChild.attrs.checked === null ? node.firstChild.firstChild : null;
  return node?.type === nodes.paragraph ? node : null;
}

/**
 * The Markdown of one paragraph, heading or cell. `place` is `block`, `item` for the first paragraph of a list item, `line` for a
 * heading, or `cell`.
 */
export function writeInline(block, place, environment) {
  const list = parts(block);
  if (!list.length) return '';
  const wanted = meaning(place === 'line' ? list.map(part => (part.wrap ? { ...part, wrap: false } : part)) : list);
  const wantedAddresses = addresses(list);
  let fallback;
  for (const manner of manners) {
    const text = write(list, manner, place);
    const back = readBack(text, place, environment);
    const found = back && parts(back);
    if (found && meaning(found) === wanted && wantedAddresses.every(address => addresses(found).includes(address))) return text;
    if (manner.escapes) fallback ??= text;
  }
  return fallback;
}
