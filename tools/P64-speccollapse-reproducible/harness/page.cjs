'use strict';
// Loads a page's own scripts (external and inline, in page order) into a Node vm context with a minimal document.
// No statistics are computed here: every number comes from the page scripts.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// UI-only script that is not loaded (no engine code; recorded in README)
const SKIP_SRC = new Set(['../hub/shared/a11y-landmarks.js']);

function scriptsOf(html) {
  const out = [];
  const re = /<script([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html))) {
    const src = (m[1].match(/\bsrc\s*=\s*"([^"]+)"/i) || [])[1];
    if (src) out.push({ src }); else out.push({ code: m[2] });
  }
  return out;
}

function makeElement(id) {
  const el = {
    id, value: '', innerHTML: '', textContent: '', className: '', disabled: false, hidden: false,
    style: {}, dataset: {}, children: [], options: [],
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener() {}, removeEventListener() {}, setAttribute() {}, getAttribute() { return null; },
    querySelectorAll() { return []; }, querySelector(q) { return makeElement(q); },
    appendChild(c) { el.children.push(c); return c; }, focus() {},
    getContext() { return null; }, getBoundingClientRect() { return { width: 900, height: 300 }; }
  };
  return el;
}

function makeDocument(html) {
  const ids = new Set([...html.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map(m => m[1]));
  const els = new Map();
  return {
    readyState: 'complete', body: makeElement('body'), documentElement: makeElement('html'),
    getElementById(id) {
      if (!ids.has(id)) return null;
      if (!els.has(id)) els.set(id, makeElement(id));
      return els.get(id);
    },
    querySelectorAll() { return []; }, querySelector(q) { return makeElement(q); },
    addEventListener() {}, createElement(t) { return makeElement(t); }, createElementNS(_, t) { return makeElement(t); }
  };
}

function loadPage(pageFile) {
  const html = fs.readFileSync(pageFile, 'utf8');
  const document = makeDocument(html);
  const sandbox = {
    document, console, Math, JSON, Number, String, Array, Object, Set, Map, Date, isFinite, parseFloat, parseInt,
    alert() {}, localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} },
    navigator: {}, location: { href: 'file://page', search: '', hash: '' }, setTimeout() {}, requestAnimationFrame() {}
  };
  sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
  const ctx = vm.createContext(sandbox);
  const loaded = [];
  for (const s of scriptsOf(html)) {
    if (s.src) {
      if (SKIP_SRC.has(s.src)) { loaded.push('SKIP ' + s.src); continue; }
      const f = path.resolve(path.dirname(pageFile), s.src);
      if (!fs.existsSync(f)) throw new Error('script not found: ' + f);
      vm.runInContext(fs.readFileSync(f, 'utf8'), ctx, { filename: f });
      loaded.push(path.relative(path.dirname(pageFile), f).split(path.sep).join('/'));
    } else {
      vm.runInContext(s.code, ctx, { filename: pageFile + '#inline' });
      loaded.push('inline');
    }
  }
  return { ctx, loaded, run: (code) => vm.runInContext(code, ctx) };
}

module.exports = { loadPage };
