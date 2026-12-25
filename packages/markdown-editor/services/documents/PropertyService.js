const keyLine = /^([^\s:#\-?[\]{}&*!|>'"%@`][^:]*):(?:[ \t]+(.*))?$/;
const special = /^(?:[?:,[\]{}#&*!|>'"%@`]|-(?:\s|$))|:(?:\s|$)|\s#|^\s|\s$/;

/** A plain or quoted word or line. Null for anything that says more than that. */
function readScalar(text) {
  const double = text.match(/^"([^"\\]*)"$/);
  const single = text.match(/^'([^']*)'$/);
  if (double || single) return { value: (double ?? single)[1], quote: double ? '"' : "'" };
  return special.test(text) ? null : { value: text, quote: '' };
}

function readList(items) {
  const scalars = items.map(item => readScalar(item.trim()));
  return scalars.every(item => item && item.value && !item.value.includes(',')) ? { value: scalars.map(item => item.value).join(', '), quotes: Object.fromEntries(scalars.map(item => [item.value, item.quote])) } : null;
}

function readValue(first, rest) {
  if (!rest.length) {
    if (first === 'true' || first === 'false') return { kind: 'switch', value: first };
    const flow = first.match(/^\[(.*)\]$/);
    const list = flow && (flow[1].trim() ? readList(flow[1].split(',')) : { value: '', quotes: {} });
    if (list) return { kind: 'list', ...list };
    const scalar = readScalar(first);
    if (scalar) return { kind: 'text', ...scalar };
  } else if (!first) {
    const items = rest.map(line => line.match(/^(\s*-[ \t]+)(.+)$/));
    const list = items.every(Boolean) && readList(items.map(item => item[2]));
    if (list) return { kind: 'list', ...list, bullet: items[0][1] };
  }
  return { kind: 'source', value: [first, ...rest].join('\n') };
}

/** The settings of a file, one entry each. Blank lines and comments between them are entries without a name. */
export function readProperties(text) {
  const entries = [];
  const lines = text ? text.split('\n') : [];
  for (let index = 0; index < lines.length; index += 1) {
    const found = lines[index].match(keyLine);
    if (!found) {
      entries.push({ kind: 'line', value: lines[index] });
      continue;
    }
    const rest = [];
    while (index + 1 < lines.length && /^(\s+\S|-\s)/.test(lines[index + 1])) rest.push(lines[index += 1]);
    entries.push({ name: found[1].trim(), ...readValue((found[2] ?? '').trim(), rest), written: [lines[index - rest.length], ...rest].join('\n') });
  }
  return entries;
}

function writeScalar(value, quote, isItem) {
  if (!value) return '';
  if (quote === "'" && !value.includes("'")) return `'${value}'`;
  return quote || special.test(value) || (isItem && /[[\]{}]/.test(value)) ? `"${value.replace(/["\\]/g, '\\$&')}"` : value;
}

function writeValue({ kind, value, quote, quotes, bullet }) {
  if (kind !== 'list') return kind === 'text' ? writeScalar(value.replace(/\n/g, ' '), quote) : value;
  const items = value.split(',').map(item => item.trim()).filter(Boolean).map(item => writeScalar(item, quotes[item], true));
  return bullet && items.length ? items.map(item => `\n${bullet}${item}`).join('') : `[${items.join(', ')}]`;
}

/** An entry that still has the text it was read from is written with it. */
export function writeProperties(entries) {
  return entries.map(entry => {
    if (!entry.name) return entry.value ?? null;
    return entry.written ?? `${entry.name}:${writeValue(entry).replace(/^(?=[^\n])/, ' ')}`;
  }).filter(line => line !== null).join('\n');
}

/** A name that can stand before a colon. */
export const cleanName = name => name.replace(/[:\n]/g, '').replace(/^[\s#\-?[\]{}&*!|>'"%@`]+/, '');
