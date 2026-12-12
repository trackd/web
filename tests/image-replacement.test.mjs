import test from 'node:test';
import assert from 'node:assert/strict';
import {attachImages} from '../assets/player/addon/images.js';

test('raster replacements stay hidden until decoded and keep the previous image alive', async t => {
  const bitmaps = [];
  class Element {
    style = {};
    dataset = {};
    children = [];
    listeners = new Map();
    classList = {add() {}};
    appendChild(child) {
      child.remove();
      this.children.push(child);
      child.parent = this;
      return child;
    }
    insertBefore(child) { return this.appendChild(child); }
    cloneNode() { return new Element(); }
    querySelector() { return null; }
    remove() {
      if (this.parent) this.parent.children = this.parent.children.filter(child => child !== this);
      this.parent = null;
    }
    replaceChildren() { for (const child of [...this.children]) child.remove(); }
    removeAttribute(name) { delete this[name]; }
    addEventListener(name, callback) { this.listeners.set(name, callback); }
    removeEventListener(name) { this.listeners.delete(name); }
  }
  const previousRequest = globalThis.requestAnimationFrame, previousCancel = globalThis.cancelAnimationFrame;
  globalThis.requestAnimationFrame = () => 1;
  globalThis.cancelAnimationFrame = () => {};
  t.after(() => {
    globalThis.requestAnimationFrame = previousRequest;
    globalThis.cancelAnimationFrame = previousCancel;
  });
  const previousDocument = globalThis.document;
  globalThis.document = {createElement(tag) {
    const element = new Element();
    if (tag === 'img') {
      // Reproduce complete=true while the browser is still decoding.
      element.complete = true;
      element.decode = () => new Promise(resolve => { element.finishDecode = resolve; });
      bitmaps.push(element);
    }
    return element;
  }};
  t.after(() => { globalThis.document = previousDocument; });
  const term = new Element();
  let time = 0;
  const player = {el: {querySelector: () => term}, getCurrentTime: () => time, addEventListener() {}};
  const image = asset => ({asset, protocol: 'sixel', imageId: 1, placementId: 1, x: 0, y: 0, width: 10, height: 20});
  const recording = {columns: 1, rows: 1, assets: {
    first: {url: 'first.png', width: 10, height: 20}, second: {url: 'second.png', width: 10, height: 20}
  }, frames: [{time: 0, images: [image('first')]}, {time: 1, images: [image('second')]}, {time: 2, images: []}]};
  const overlay = attachImages(player, recording, 'https://example.com/');
  overlay.render();
  const first = bitmaps[0], firstContainer = first.parent;
  assert.equal(first.alt, '');
  assert.equal(firstContainer.style.visibility, 'hidden');
  const firstLoad = first.listeners.get('load')();
  assert.equal(firstContainer.style.visibility, 'hidden');
  first.finishDecode();
  await firstLoad;
  assert.equal(firstContainer.style.visibility, '');
  time = 1;
  overlay.render();
  const second = bitmaps[1], secondContainer = second.parent;
  assert.equal(secondContainer.style.visibility, 'hidden');
  assert.ok(firstContainer.parent, 'Previous decoded image survives assignment of the new src');
  const secondLoad = second.listeners.get('load')();
  assert.ok(firstContainer.parent, 'Load/complete alone cannot retire the previous image');
  second.finishDecode();
  await secondLoad;
  assert.equal(secondContainer.style.visibility, '');
  assert.equal(firstContainer.parent, null, 'Previous image retires after successful replacement decode');
  time = 2;
  overlay.render();
  assert.equal(secondContainer.parent, null, 'A frame with no images clears the old raster');
  overlay.dispose();
});
