import { PropertiesView } from './PropertyViews.js';

/** A picture, or a box with its description when it cannot be shown. */
class ImageView {
  constructor(node, place) {
    this.dom = document.createElement('span');
    this.dom.className = 'image';
    this.place = place;
    this.#show(node);
  }

  #show(node) {
    this.node = node;
    const image = document.createElement('img');
    image.setAttribute('src', node.attrs.src);
    image.alt = node.attrs.alt;
    image.draggable = false;
    this.dom.replaceChildren(image);
    this.place(image);
  }

  update(node) {
    if (node.type !== this.node.type) return false;
    if (!node.eq(this.node)) this.#show(node);
    return true;
  }

  ignoreMutation() {
    return true;
  }
}

/** Code with a field for its language in the corner. */
class CodeView {
  constructor(node, view, position) {
    this.node = node;
    this.dom = document.createElement('div');
    this.dom.className = 'code';
    const pre = document.createElement('pre');
    this.contentDOM = pre.appendChild(document.createElement('code'));
    this.language = document.createElement('input');
    Object.assign(this.language, { placeholder: 'Language', value: node.attrs.language, spellcheck: false });
    this.language.setAttribute('aria-label', 'Language');
    this.language.contentEditable = 'false';
    this.dom.append(pre, this.language);
    this.language.addEventListener('input', () => {
      view.dispatch(view.state.tr.setNodeAttribute(position(), 'language', this.language.value));
    });
    this.language.addEventListener('keydown', event => {
      if (event.key !== 'Enter' && event.key !== 'Escape') return;
      event.preventDefault();
      view.focus();
    });
  }

  update(node) {
    if (node.type !== this.node.type) return false;
    this.node = node;
    if (this.language.value !== node.attrs.language) this.language.value = node.attrs.language;
    return true;
  }

  stopEvent(event) {
    return event.target === this.language;
  }

  ignoreMutation(mutation) {
    return mutation.type !== 'selection' && !this.contentDOM.contains(mutation.target);
  }
}

export const blockViews = placeImage => ({
  image: node => new ImageView(node, placeImage),
  code_block: (node, view, position) => new CodeView(node, view, position),
  properties: (node, view, position) => new PropertiesView(node, view, position),
});
