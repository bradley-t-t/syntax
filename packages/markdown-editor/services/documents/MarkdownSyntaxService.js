import MarkdownIt from 'markdown-it';

/** Keeps the link definitions that the parser takes out of the text. */
function keepDefinitions(parser) {
  const rules = parser.block.ruler.__rules__;
  const original = rules.find(rule => rule.name === 'reference').fn;
  parser.block.ruler.at('reference', (state, start, end, silent) => {
    if (!original(state, start, end, silent)) return false;
    if (silent) return true;
    const token = state.push('definition', '', 0);
    token.map = [start, state.line];
    token.content = state.getLines(start, state.line, state.blkIndent, false).replace(/\n+$/, '');
    return true;
  });
}

const footnoteStart = /^\[\^([^\s\]]+)\]:/;

function footnoteBlock(state, start, end, silent) {
  if (state.sCount[start] - state.blkIndent >= 4) return false;
  const first = state.bMarks[start] + state.tShift[start];
  const match = footnoteStart.exec(state.src.slice(first, state.eMarks[start]));
  if (!match) return false;
  if (silent) return true;
  (state.env.footnotes ??= new Set()).add(match[1]);
  const open = state.push('footnote_open', '', 1);
  open.meta = match[1];

  const old = {
    bMark: state.bMarks[start], tShift: state.tShift[start], sCount: state.sCount[start], bsCount: state.bsCount[start],
    blkIndent: state.blkIndent, parentType: state.parentType,
  };
  const textStart = first + match[0].length;
  const space = /^[ \t]*/.exec(state.src.slice(textStart, state.eMarks[start]))[0].length;
  state.bMarks[start] = textStart;
  state.tShift[start] = space;
  state.blkIndent += 4;
  state.sCount[start] = state.blkIndent;
  state.parentType = 'footnote';
  state.md.block.tokenize(state, start, end, true);
  Object.assign(state, { blkIndent: old.blkIndent, parentType: old.parentType });
  state.bMarks[start] = old.bMark;
  state.tShift[start] = old.tShift;
  state.sCount[start] = old.sCount;
  open.map = [start, state.line];
  state.push('footnote_close', '', -1);
  return true;
}

function footnoteReference(state, silent) {
  const match = /^\[\^([^\s\]]+)\]/.exec(state.src.slice(state.pos, state.posMax));
  if (!match || !state.env.footnotes?.has(match[1])) return false;
  if (!silent) state.push('footnote_reference', '', 0).meta = match[1];
  state.pos += match[0].length;
  return true;
}

/** GitHub-flavored Markdown, as the page shows it. */
export function makeParser() {
  const parser = new MarkdownIt({ html: true, linkify: true });
  // A bare name such as `notes.md` is no address.
  parser.linkify.set({ fuzzyLink: false });
  keepDefinitions(parser);
  parser.block.ruler.before('reference', 'footnote', footnoteBlock, { alt: ['paragraph', 'reference'] });
  parser.inline.ruler.before('link', 'footnote_reference', footnoteReference);
  return parser;
}
