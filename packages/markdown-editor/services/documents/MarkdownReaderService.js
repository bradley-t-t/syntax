import { Fragment } from 'prosemirror-model';
import { schema } from '../../models/MarkdownSchema.js';
import { makeParser } from './MarkdownSyntaxService.js';

const parser = makeParser();
const { nodes, marks } = schema;

/** What each paragraph, heading, cell and table row says in the file, for as long as nobody edits it. */
export const writtenText = new WeakMap();

/** Whether an empty line comes before and after each block inside another. */
export const spacing = new WeakMap();

const emphasisMarks = { strong: marks.strong, em: marks.em, s: marks.strike };

function readInline(tokens) {
  const content = [];
  let active = [];
  const add = node => content.push(node.mark(active.reduce((set, mark) => mark.addToSet(set), node.marks)));
  const addText = (text, ...extra) => {
    if (text) add(schema.text(text, extra));
  };
  tokens.forEach((token, index) => {
    const name = token.type.replace(/_(open|close)$/, '');
    if (name === 'link' && token.nesting === 1) {
      const isBare = token.markup === 'linkify' || token.markup === 'autolink';
      active = [...active, marks.link.create({
        href: token.attrGet('href'),
        title: token.attrGet('title') ?? '',
        written: isBare ? tokens[index + 1].content : null,
        isAngled: token.markup === 'autolink',
      })];
    } else if (emphasisMarks[name] && token.nesting === 1) {
      active = [...active, emphasisMarks[name].create({ marker: name === 's' ? '~~' : token.markup[0] })];
    } else if (token.nesting === -1) {
      active = active.slice(0, -1);
    } else {
      switch (token.type) {
        case 'text': addText(token.content); break;
        case 'code_inline': addText(token.content, marks.code.create()); break;
        case 'softbreak': addText(' ', marks.wrap.create()); break;
        case 'hardbreak': add(nodes.hard_break.create()); break;
        case 'image':
          add(nodes.image.create({ src: token.attrGet('src'), alt: parser.renderer.renderInlineAsText(token.children, parser.options, {}), title: token.attrGet('title') ?? '' }));
          break;
        case 'footnote_reference': add(nodes.footnote_reference.create({ label: token.meta })); break;
        case 'html_inline':
          add(/^<br\s*\/?>$/i.test(token.content) ? nodes.hard_break.create() : nodes.tag.create({ source: token.content }));
          break;
        default: addText(token.content);
      }
    }
  });
  return Fragment.from(content);
}

function textBlock(type, attributes, token) {
  const node = type.create(attributes, readInline(token.children));
  writtenText.set(node, token.content);
  return node;
}

/** An item that starts with `[ ]` or `[x]` has a checkbox. */
function readItem(content) {
  const first = content[0];
  const written = first?.type === nodes.paragraph ? writtenText.get(first) : undefined;
  const box = written?.match(/^\[([ xX])\](\s+|$)/);
  if (!box) return nodes.list_item.create(null, content.length ? content : nodes.paragraph.create());
  const rest = first.cut(Math.min(box[0].length, first.content.size));
  writtenText.set(rest, written.slice(box[0].length));
  return nodes.list_item.create({ checked: box[1] !== ' ' }, [rest, ...content.slice(1)]);
}

const alignment = token => token.attrGet('style')?.match(/text-align:\s*(\w+)/)?.[1] ?? null;

const containers = {
  paragraph: (token, [text]) => textBlock(nodes.paragraph, null, text),
  heading: (token, [text]) => textBlock(nodes.heading, { level: Number(token.tag[1]) }, text),
  blockquote: (token, content) => nodes.blockquote.create(null, content.length ? content : nodes.paragraph.create()),
  bullet_list: (token, content, tight) => nodes.bullet_list.create({ marker: token.markup, tight, ...token.meta }, content),
  ordered_list: (token, content, tight) =>
    nodes.ordered_list.create({ marker: token.markup, tight, start: Number(token.attrGet('start') ?? 1), ...token.meta }, content),
  list_item: (token, content) => readItem(content),
  footnote: (token, content) => nodes.footnote.create({ label: token.meta }, content.length ? content : nodes.paragraph.create()),
  table: (token, rows) => nodes.table.create({ rule: token.meta ?? '' }, rows.flat()),
  thead: (token, rows) => rows,
  tbody: (token, rows) => rows,
  tr(token, cells) {
    const row = nodes.table_row.create(null, cells);
    if (token.meta) writtenText.set(row, token.meta);
    return row;
  },
  th: (token, [text]) => textBlock(nodes.table_header, { align: alignment(token) }, text),
  td: (token, [text]) => textBlock(nodes.table_cell, { align: alignment(token) }, text),
};

const text = content => (content ? schema.text(content) : null);

const leaves = {
  inline: token => token,
  fence: token => nodes.code_block.create({ language: token.info.trim() }, text(token.content.replace(/\n$/, ''))),
  code_block: token => nodes.code_block.create(null, text(token.content.replace(/\n+$/, ''))),
  hr: token => nodes.horizontal_rule.create({ marker: token.markup }),
  html_block: token => nodes.source.create({ kind: 'html' }, text(token.content.replace(/\n+$/, ''))),
  definition: token => nodes.source.create({ kind: 'definition' }, text(token.content)),
};

/** Notes how the lists and tables are laid out, which the parser leaves out. */
function noteLayout(tokens, lines) {
  // The column where the text of each open list item starts. Undefined inside a quote, whose lines start with its own marks.
  const columns = [0];
  let quotes = 0;
  tokens.forEach((token, index) => {
    if (token.type === 'blockquote_open') quotes += 1;
    if (token.type === 'blockquote_close') quotes -= 1;
    if (token.type === 'list_item_close') columns.pop();
    if (quotes || !token.map) return;
    const line = lines[token.map[0]];
    if (token.type === 'list_item_open') {
      const match = /^( *)([-*+]|\d+[.)])( {1,4}(?=\S)|)/.exec(line);
      const isOwnLine = match && match[1].length >= columns.at(-1) && tokens[index - 2]?.map?.[0] !== token.map[0];
      const padding = match?.[3].length || 1;
      if (isOwnLine && tokens[index - 1].type.endsWith('list_open')) tokens[index - 1].meta = { indent: Math.min(match[1].length - columns.at(-1), 3), padding };
      columns.push(isOwnLine ? match[1].length + match[2].length + padding : Infinity);
    } else if (token.type === 'table_open' && token.level === 0) {
      token.meta = lines[token.map[0] + 1].trimEnd();
    } else if (token.type === 'tr_open' && token.level === 2) {
      token.meta = line.trimEnd();
    }
  });
  return tokens;
}

/** The blocks of the text, each with the lines it covers. */
export function readBlocks(markdown, environment = {}) {
  const root = { content: [], token: null };
  const stack = [root];
  const lines = markdown.split('\n');
  for (const token of noteLayout(parser.parse(markdown, environment), lines)) {
    if (token.nesting === 1) {
      stack.push({ token, content: [], tight: true });
    } else {
      let block = token.nesting === 0 ? leaves[token.type](token) : null;
      if (token.nesting === -1) {
        const { token: open, content, tight } = stack.pop();
        block = containers[open.type.replace(/_open$/, '')](open, content, tight);
        if (open.type === 'paragraph_open' && !open.hidden && stack.at(-1).token?.type === 'list_item_open') stack.at(-2).tight = false;
        token.map = open.map;
      }
      const previous = stack.at(-1).content.at(-1);
      if (stack.length > 1 && previous?.type?.isBlock && token.map) {
        const isApart = /^[\s>]*$/.test(lines[token.map[0] - 1]);
        spacing.set(previous, { ...spacing.get(previous), after: isApart });
        spacing.set(block, { before: isApart });
      }
      stack.at(-1).content.push(stack.length === 1 ? { node: block, start: token.map[0], end: token.map[1] } : block);
    }
  }
  return root.content;
}

/** What a line of text says, without the blocks it could start. */
export const readLine = (markdown, environment) => readInline(parser.parseInline(markdown, environment)[0].children);

/** Link definitions, in the form the parser keeps them. */
export function readDefinitions(sources) {
  const environment = {};
  parser.parse(sources.join('\n\n'), environment);
  return environment.references ?? {};
}
