import { Schema } from 'prosemirror-model';

const cellAttributes = { align: { default: null }, colspan: { default: 1 }, rowspan: { default: 1 } };

function cell(tag, tableRole) {
  return {
    content: 'inline*',
    attrs: cellAttributes,
    tableRole,
    isolating: true,
    parseDOM: [{
      tag,
      getAttrs: element => ({ align: element.getAttribute('align') || element.style.textAlign || null, colspan: element.colSpan, rowspan: element.rowSpan }),
    }],
    toDOM: node => [tag, node.attrs.align ? { align: node.attrs.align } : {}, 0],
  };
}

// The spaces before and after the marker of each item in the file.
const listSpacing = { indent: { default: 0 }, padding: { default: 1 } };

const nodes = {
  doc: { content: 'block+' },
  paragraph: { content: 'inline*', group: 'block', parseDOM: [{ tag: 'p' }], toDOM: () => ['p', 0] },
  heading: {
    content: 'inline*',
    group: 'block',
    attrs: { level: { default: 1 } },
    defining: true,
    parseDOM: [1, 2, 3, 4, 5, 6].map(level => ({ tag: `h${level}`, attrs: { level } })),
    toDOM: node => [`h${node.attrs.level}`, 0],
  },
  blockquote: { content: 'block+', group: 'block', defining: true, parseDOM: [{ tag: 'blockquote' }], toDOM: () => ['blockquote', 0] },
  bullet_list: {
    content: 'list_item+',
    group: 'block',
    attrs: { marker: { default: '-' }, tight: { default: true }, ...listSpacing },
    parseDOM: [{ tag: 'ul' }],
    toDOM: node => ['ul', node.attrs.tight ? { class: 'tight' } : {}, 0],
  },
  ordered_list: {
    content: 'list_item+',
    group: 'block',
    attrs: { marker: { default: '.' }, tight: { default: true }, start: { default: 1 }, ...listSpacing },
    parseDOM: [{ tag: 'ol', getAttrs: element => ({ start: element.start }) }],
    toDOM: node => ['ol', { start: node.attrs.start, ...(node.attrs.tight && { class: 'tight' }) }, 0],
  },
  // `checked` is null in an item without a checkbox.
  list_item: {
    content: 'block+',
    attrs: { checked: { default: null } },
    defining: true,
    parseDOM: [{ tag: 'li', getAttrs: element => ({ checked: element.querySelector(':scope > input, :scope > p > input, :scope > label > input')?.checked ?? null }) }],
    toDOM(node) {
      const { checked } = node.attrs;
      if (checked === null) return ['li', 0];
      const box = ['input', { type: 'checkbox', 'aria-label': 'Completed', ...(checked && { checked: '' }) }];
      return ['li', { class: 'task' }, ['span', { class: 'box', contenteditable: 'false' }, box], ['div', 0]];
    },
  },
  code_block: {
    content: 'text*',
    marks: '',
    group: 'block',
    code: true,
    defining: true,
    attrs: { language: { default: '' } },
    parseDOM: [{ tag: 'pre', preserveWhitespace: 'full', getAttrs: element => ({ language: element.querySelector('code')?.className.match(/language-(\S+)/)?.[1] ?? '' }) }],
    toDOM: () => ['pre', ['code', 0]],
  },
  // The settings at the top of a file, without the lines around them.
  properties: { group: 'block', atom: true, selectable: false, attrs: { text: {} }, toDOM: () => ['div', { class: 'properties' }] },
  // Text of the file that the page has no shape for, such as HTML. It is edited as it is written.
  source: {
    content: 'text*',
    marks: '',
    group: 'block',
    code: true,
    defining: true,
    attrs: { kind: { default: 'html' } },
    parseDOM: [{ tag: 'pre.source', preserveWhitespace: 'full', priority: 60, getAttrs: element => ({ kind: element.dataset.kind }) }],
    toDOM: node => ['pre', { class: 'source', 'data-kind': node.attrs.kind }, 0],
  },
  footnote: {
    content: 'block+',
    group: 'block',
    defining: true,
    isolating: true,
    attrs: { label: {} },
    parseDOM: [{ tag: 'div.footnote', getAttrs: element => ({ label: element.dataset.label }) }],
    toDOM: node => ['div', { class: 'footnote', 'data-label': node.attrs.label }, 0],
  },
  horizontal_rule: { group: 'block', attrs: { marker: { default: '---' } }, parseDOM: [{ tag: 'hr' }], toDOM: () => ['hr'] },
  table: {
    content: 'table_row+',
    group: 'block',
    tableRole: 'table', allowGapCursor: false,
    isolating: true,
    // The line under the header, as the file has it.
    attrs: { rule: { default: '' } },
    parseDOM: [{ tag: 'table' }],
    toDOM: () => ['table', ['tbody', 0]],
  },
  table_row: { content: '(table_cell | table_header)*', tableRole: 'row', allowGapCursor: false, parseDOM: [{ tag: 'tr' }], toDOM: () => ['tr', 0] },
  table_header: cell('th', 'header_cell'),
  table_cell: cell('td', 'cell'),
  text: { group: 'inline' },
  image: {
    inline: true,
    group: 'inline',
    attrs: { src: {}, alt: { default: '' }, title: { default: '' } },
    parseDOM: [{
      tag: 'img[src]',
      getAttrs: element => ({ src: element.getAttribute('src'), alt: element.alt, title: element.title }),
    }],
    toDOM: node => ['img', node.attrs],
  },
  footnote_reference: {
    inline: true,
    group: 'inline',
    atom: true,
    attrs: { label: {} },
    parseDOM: [{ tag: 'sup.reference', getAttrs: element => ({ label: element.dataset.label }) }],
    toDOM: node => ['sup', { class: 'reference', 'data-label': node.attrs.label }, node.attrs.label],
  },
  tag: {
    inline: true,
    group: 'inline',
    atom: true,
    attrs: { source: {} },
    parseDOM: [{ tag: 'span.tag', getAttrs: element => ({ source: element.textContent }) }],
    toDOM: node => ['span', { class: 'tag' }, node.attrs.source],
  },
  hard_break: { inline: true, group: 'inline', selectable: false, leafText: () => '\n', parseDOM: [{ tag: 'br' }], toDOM: () => ['br'] },
};

function emphasis(tag, others, marker) {
  return {
    attrs: { marker: { default: marker } },
    parseDOM: [tag, ...others].map(rule => (typeof rule === 'string' ? { tag: rule } : rule)),
    toDOM: () => [tag, 0],
  };
}

const marks = {
  // `written` is what a bare address in the file says. Null for a link with words of its own.
  link: {
    attrs: { href: {}, title: { default: '' }, written: { default: null }, isAngled: { default: false } },
    inclusive: false,
    parseDOM: [{ tag: 'a[href]', getAttrs: element => ({ href: element.getAttribute('href'), title: element.title }) }],
    toDOM: mark => ['a', { href: mark.attrs.href, ...(mark.attrs.title && { title: mark.attrs.title }) }, 0],
  },
  strong: emphasis('strong', ['b', { style: 'font-weight', getAttrs: value => /^(bold(er)?|[6-9]\d{2})$/.test(value) && null }], '*'),
  em: emphasis('em', ['i', { style: 'font-style=italic' }], '*'),
  strike: emphasis('del', ['s', 'strike', { style: 'text-decoration=line-through' }], '~~'),
  code: { parseDOM: [{ tag: 'code' }], toDOM: () => ['code', 0] },
  // On the space that stands for a line ending inside a paragraph, so the file keeps its lines.
  wrap: { inclusive: false, excludes: 'wrap', toDOM: () => ['span', 0] },
};

export const schema = new Schema({ nodes, marks });
