// 静态冒烟测试：用假 DOM/Canvas 跑一遍脚本，捕捉运行时错误
const fs = require('fs');
const vm = require('vm');

const noop = () => {};
const ctx = new Proxy({
  measureText: (t) => ({ width: t.length * 6 }),
  createLinearGradient: () => ({ addColorStop: noop }),
  createRadialGradient: () => ({ addColorStop: noop }),
}, {
  get: (t, k) => (k in t ? t[k] : noop),
  set: () => true,
});

function el(tag) {
  const o = {
    tagName: tag, children: [], style: {}, dataset: {},
    classList: { add: noop, remove: noop, toggle: noop, contains: () => false },
    appendChild(c) { o.children.push(c); return c; },
    setAttribute: noop, addEventListener: noop, removeEventListener: noop,
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 844, height: 390 }),
    getContext: () => ctx, select: noop, focus: noop,
    innerHTML: '', textContent: '', value: '', checked: false, width: 0, height: 0,
  };
  return o;
}

const db = {};
const document = {
  createElement: (t) => el(t),
  getElementById: (id) => (db[id] = db[id] || el('div')),
  body: el('body'),
};
const store = {};
const localStorage = {
  getItem: (k) => (k in store ? store[k] : null),
  setItem: (k, v) => { store[k] = String(v); },
};
const window = { addEventListener: noop };
const Image = class { constructor() { this.complete = false; this.naturalWidth = 0; this.src = ''; } };

const sandbox = { document, localStorage, window, Image, console, setTimeout, clearTimeout, Math, JSON, Object, String, Number, parseFloat, isNaN };
sandbox.globalThis = sandbox;
vm.createContext(sandbox);

const code = fs.readFileSync('_check.js', 'utf8') + '\n;globalThis.__t = { render, exportJSON, get P(){return P;}, drawDial, drawMusicInner, drawSpeedInner };';
vm.runInContext(code, sandbox);

const t = sandbox.__t;
t.render();
t.exportJSON(false);
const out = db['out'].value;
const parsed = JSON.parse(out);
console.log('keys', Object.keys(parsed).length);
console.log('leftR pt', (parsed.leftR * 844).toFixed(1), 'leftCy pt', (parsed.leftCy * 390).toFixed(1));
console.log('SMOKE OK');
