import { chainCommands } from 'prosemirror-commands';
import { Plugin, TextSelection } from 'prosemirror-state';
import {
  addColumnAfter, addColumnBefore, addRowAfter, addRowBefore, deleteColumn, deleteRow, deleteTable, goToNextCell, isInTable, selectedRect,
} from 'prosemirror-tables';
import { schema } from '../../models/MarkdownSchema.js';
import { insertBlock } from './BlockCommandService.js';

const { nodes } = schema;

function newTable(rows, columns) {
  const row = type => nodes.table_row.create(null, Array.from({ length: columns }, () => type.create()));
  return nodes.table.create(null, [row(nodes.table_header), ...Array.from({ length: rows - 1 }, () => row(nodes.table_cell))]);
}

/** In a file the first row is the header, every row has as many cells, and a whole column is aligned one way. */
function tidyTable(table) {
  const rows = [];
  table.forEach(row => {
    const cells = [];
    row.forEach(cell => {
      cells.push(cell);
      for (let extra = 1; extra < cell.attrs.colspan; extra += 1) cells.push(null);
    });
    rows.push(cells);
  });
  const count = Math.max(1, ...rows.map(row => row.length));
  const aligns = Array.from({ length: count }, (_, column) => rows[0][column]?.attrs.align ?? null);
  return nodes.table.create(table.attrs, rows.map((cells, index) => {
    const type = index === 0 ? nodes.table_header : nodes.table_cell;
    const isTidy = cells.length === count && cells.every((cell, column) =>
      cell?.type === type && cell.attrs.align === aligns[column] && cell.attrs.colspan === 1 && cell.attrs.rowspan === 1);
    if (isTidy) return table.child(index);
    return nodes.table_row.create(null, aligns.map((align, column) => type.create({ align }, cells[column]?.content)));
  }));
}

export const tidyTables = new Plugin({
  appendTransaction(transactions, before, state) {
    if (!transactions.some(transaction => transaction.docChanged)) return null;
    const transaction = state.tr;
    state.doc.descendants((node, position) => {
      if (node.type === nodes.table) {
        const tidy = tidyTable(node);
        if (!tidy.eq(node)) transaction.replaceWith(transaction.mapping.map(position), transaction.mapping.map(position + node.nodeSize), tidy);
      }
      return !node.isTextblock && node.type !== nodes.table;
    });
    if (!transaction.docChanged) return null;
    // Tidying keeps every cell where it is, so the cursor stays in its own.
    const at = Math.min(state.selection.from, transaction.doc.content.size);
    if (state.selection instanceof TextSelection) transaction.setSelection(TextSelection.near(transaction.doc.resolve(at)));
    return transaction;
  },
});

const align = side => (state, dispatch) => {
  if (!isInTable(state)) return false;
  if (dispatch) {
    const { map, tableStart, table, left, right } = selectedRect(state);
    const transaction = state.tr;
    for (let row = 0; row < map.height; row += 1) {
      for (let column = left; column < right; column += 1) {
        const position = map.map[row * map.width + column];
        transaction.setNodeMarkup(tableStart + position, null, { ...table.nodeAt(position).attrs, align: side });
      }
    }
    dispatch(transaction);
  }
  return true;
};

/** Puts the cursor in a cell of the table that starts before `tableStart`. */
function enterCell(transaction, tableStart, row, column) {
  const table = transaction.doc.nodeAt(tableStart - 1);
  let position = tableStart + 1;
  for (let index = 0; index < row; index += 1) position += table.child(index).nodeSize;
  for (let index = 0; index < column; index += 1) position += table.child(row).child(index).nodeSize;
  return transaction.setSelection(TextSelection.create(transaction.doc, position + 1)).scrollIntoView();
}

/** Adds a row or a column and goes to it. */
const adding = (command, place) => (state, dispatch) => {
  if (!isInTable(state)) return false;
  const rect = selectedRect(state);
  return command(state, dispatch && (transaction => dispatch(enterCell(transaction, rect.tableStart, ...place(rect)))));
};

const rowBelow = adding(addRowAfter, ({ bottom, left }) => [bottom, left]);

/** Return goes down a column, and adds a row under the last. */
export function cellBelow(state, dispatch) {
  if (!isInTable(state)) return false;
  const { map, tableStart, left, bottom } = selectedRect(state);
  if (bottom === map.height) return rowBelow(state, dispatch);
  dispatch?.(enterCell(state.tr, tableStart, bottom, left));
  return true;
}

/** No row goes above the header. */
const rowAbove = (state, dispatch) =>
  isInTable(state) && selectedRect(state).top > 0 && adding(addRowBefore, ({ top, left }) => [top, left])(state, dispatch);

/** Tab goes to the next cell, and adds a row after the last. */
export const nextCell = chainCommands(goToNextCell(1), adding(addRowAfter, ({ bottom }) => [bottom, 0]));

export const tableCommands = {
  table: () => insertBlock(newTable(3, 3), true),
  rowAbove: () => rowAbove,
  rowBelow: () => rowBelow,
  columnBefore: () => adding(addColumnBefore, ({ top, left }) => [top, left]),
  columnAfter: () => adding(addColumnAfter, ({ top, right }) => [top, right]),
  deleteRow: () => deleteRow,
  deleteColumn: () => deleteColumn,
  deleteTable: () => deleteTable,
  alignLeft: () => align('left'),
  alignCenter: () => align('center'),
  alignRight: () => align('right'),
  alignDefault: () => align(null),
};

