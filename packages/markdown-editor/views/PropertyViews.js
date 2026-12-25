import { cleanName, readProperties, writeProperties } from '../services/documents/PropertyService.js';

const make = (tag, attributes, ...children) => {
  const element = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  element.append(...children);
  return element;
};

/** The properties at the top of a file, folded into one row until it is opened. Each has a field. */
export class PropertiesView {
  #entries = [];
  #text = null;
  /** Edits in one field are undone together. */
  #turn = -1;

  constructor(node, view, position) {
    this.view = view;
    this.position = position;
    this.button = make('button', { type: 'button', class: 'fold', 'aria-expanded': 'false' }, 'Properties');
    this.rows = make('div', { class: 'rows' });
    this.dom = make('div', { class: 'properties', contenteditable: 'false' }, this.button, this.rows);
    this.button.addEventListener('click', () => {
      this.button.setAttribute('aria-expanded', this.dom.classList.toggle('open'));
    });
    this.dom.addEventListener('focusin', () => { this.#turn -= 1; });
    this.update(node);
  }

  update(node) {
    if (node.type.name !== 'properties') return false;
    if (node.attrs.text !== this.#text) {
      this.#text = node.attrs.text;
      this.#entries = readProperties(this.#text);
      this.#draw();
    }
    return true;
  }

  stopEvent() {
    return true;
  }

  ignoreMutation() {
    return true;
  }

  #save() {
    this.#text = writeProperties(this.#entries);
    this.view.dispatch(this.view.state.tr.setNodeAttribute(this.position(), 'text', this.#text).setMeta('composition', this.#turn));
  }

  #change(entry, changes) {
    Object.assign(entry, changes, { written: undefined });
    this.#save();
  }

  #draw() {
    const add = make('button', { type: 'button', class: 'add' }, 'Add Property');
    add.addEventListener('click', () => {
      this.#entries.push({ isNew: true, name: '', kind: 'text', value: '', quote: '' });
      this.#draw();
      this.rows.querySelector('.row:last-of-type input.name').focus();
    });
    this.rows.replaceChildren(...this.#entries.filter(entry => entry.kind !== 'line').map(entry => this.#row(entry)), add);
  }

  #row(entry) {
    const remove = make('button', { type: 'button', class: 'remove', 'aria-label': `Remove ${entry.name || 'Property'}`, title: 'Remove' });
    remove.addEventListener('click', () => {
      this.#entries = this.#entries.filter(other => other !== entry);
      this.#draw();
      this.#save();
    });
    return make('div', { class: 'row' }, this.#name(entry), this.#field(entry), remove);
  }

  #name(entry) {
    if (!entry.isNew) return make('span', { class: 'name', title: entry.name }, entry.name);
    const name = make('input', { class: 'name', placeholder: 'Name', 'aria-label': 'Name', spellcheck: 'false' });
    name.value = entry.name;
    name.addEventListener('input', () => {
      const isTaken = this.#entries.some(other => other !== entry && other.name === cleanName(name.value).trim());
      name.classList.toggle('taken', isTaken);
      this.#change(entry, { name: isTaken ? '' : cleanName(name.value).trim() });
    });
    return name;
  }

  #field(entry) {
    const isSource = entry.kind === 'source';
    const field = make(isSource ? 'textarea' : 'input', { class: 'field', 'aria-label': entry.name || 'Value' });
    if (entry.kind === 'switch') {
      field.type = 'checkbox';
      field.checked = entry.value === 'true';
      field.addEventListener('change', () => this.#change(entry, { value: String(field.checked) }));
      return field;
    }
    if (isSource) {
      field.rows = entry.value.split('\n').length;
      field.spellcheck = false;
    }
    field.placeholder = entry.kind === 'list' ? 'Separate with commas' : 'Empty';
    field.value = entry.value;
    field.addEventListener('input', () => this.#change(entry, { value: field.value }));
    return field;
  }
}
