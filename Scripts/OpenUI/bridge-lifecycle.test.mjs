import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

// Use the original native-input-order harness seam and actual shipping bridge.
// The WK endpoint, ResizeObserver delivery and DOM geometry are controlled here.
// Only React's DOM mount is a test double; these are bridge protocol assertions,
// not React layout, browser, WKWebView or native UI acceptance.
const dir = dirname(fileURLToPath(import.meta.url));
const generated = resolve(dir, `.bridge-lifecycle-${process.pid}.generated.mjs`);
const bundle = await build({ entryPoints: [resolve(dir, 'bridge.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
  plugins: [{ name: 'bridge-lifecycle-dom', setup(builder) {
    builder.onResolve({ filter: /\.css$/ }, args => ({ path: args.path, namespace: 'bridge-lifecycle-css' }));
    builder.onLoad({ filter: /.*/, namespace: 'bridge-lifecycle-css' }, () => ({ contents: '', loader: 'js' }));
    builder.onResolve({ filter: /^react-dom\/client$/ },
      args => ({ path: args.path, namespace: 'bridge-lifecycle-mount' }));
    builder.onLoad({ filter: /.*/, namespace: 'bridge-lifecycle-mount' }, () => ({
      contents: 'export const createRoot = root => ({ render(element) { root.rendered = element; }, unmount() { root.rendered = undefined; } });',
      loader: 'js',
    }));
  } }],
});
await writeFile(generated, bundle.outputFiles[0].contents);
after(() => unlink(generated));
const settle = () => new Promise(resolve => setImmediate(resolve));
let instance = 0;

async function bridge(onHeight) {
  const messages = [];
  let resize, ready = false, releaseReady, height = 81.25;
  const readyReply = new Promise(resolve => { releaseReady = resolve; });
  const root = { getBoundingClientRect: () => ({ height }) };
  globalThis.window = { webkit: { messageHandlers: { hanlinOpenUI: { postMessage(body) {
    messages.push(structuredClone(body));
    if (body.kind === 'ready') return readyReply;
    // The original native coordinator admits only "ready" before document
    // admission. Leave its reply pending while delivering the first resize.
    if (!ready) return Promise.reject(new Error('Presentation closed'));
    if (body.kind === 'height' && onHeight) return onHeight(body);
    return Promise.resolve(null);
  } } } } };
  globalThis.document = { compatMode: 'CSS1Compat', getElementById: () => root };
  globalThis.ResizeObserver = class {
    constructor(callback) { resize = callback; }
    observe(element) { assert.equal(element, root); }
  };
  await import(`${pathToFileURL(generated).href}?instance=${++instance}`);
  return {
    api: window.hanlinOpenUI, messages, root,
    resize: () => resize(),
    admit: () => { ready = true; releaseReady(null); },
    setHeight: value => { height = value; },
    input: (target = 'react', generation = 1) => ({
      program: 'root = TextContent("Original content")', complete: true,
      target, generation, state: {}, catalogID: 'openui.original@1',
      updateSequence: 1, acknowledgedEditSequence: 0,
    }),
  };
}

test('an initial resize before document admission emits neither height nor a late error', async t => {
  const h = await bridge();
  try {
    assert.deepEqual(h.messages, [{ kind: 'ready' }]);
    h.resize();
    // Admit before the rejected message's catch runs, reproducing a late error
    // that the native coordinator would otherwise accept on a ready document.
    h.admit();
    await settle();
    t.diagnostic('initial resize messages: ' + JSON.stringify(h.messages));
    assert.deepEqual(h.messages, [{ kind: 'ready' }]);
  } finally { h.admit(); h.api.dispose(); }
});

test('an admitted React generation still publishes measured height and subsequent resizes', async () => {
  const h = await bridge();
  try {
    h.admit();
    h.api.update(h.input());
    assert.ok(h.root.rendered, 'The original bridge must enter its React mount path');
    h.resize();
    h.setHeight(145.1);
    h.resize();
    assert.deepEqual(h.messages.filter(m => m.kind === 'height'), [
      { kind: 'height', generation: 1, height: 82 },
      { kind: 'height', generation: 1, height: 146 },
    ]);
    assert.deepEqual(await h.api.commit(1, 0), { generation: 1, editSequence: 0 });
  } finally { h.api.dispose(); }
});

test('height delivery follows target and generation replacement and ignores an old update', async () => {
  const h = await bridge();
  try {
    h.admit();
    h.api.update(h.input());
    h.resize();
    h.api.update(h.input('swiftui', 2));
    h.resize();
    h.api.update(h.input('react', 3));
    h.resize();
    h.api.update(h.input('react', 1));
    h.resize();
    assert.deepEqual(h.messages.filter(m => m.kind === 'height').map(m => m.generation), [1, 3, 3]);
  } finally { h.api.dispose(); }
});

test('a resize after disposal stays silent and a fresh document can measure after admission', async () => {
  const first = await bridge();
  first.admit();
  first.api.update(first.input());
  first.api.dispose();
  const boundary = first.messages.length;
  first.resize();
  await settle();
  assert.deepEqual(first.messages.slice(boundary), []);
  const fresh = await bridge();
  try {
    fresh.resize();
    fresh.admit();
    await settle();
    assert.deepEqual(fresh.messages, [{ kind: 'ready' }]);
    fresh.api.update(fresh.input());
    fresh.resize();
    assert.deepEqual(fresh.messages.at(-1), { kind: 'height', generation: 1, height: 82 });
  } finally { fresh.api.dispose(); }
});

for (const replacement of ['react', 'swiftui', 'disposed']) {
  test('a delayed height rejection cannot report on ' + replacement + ' replacement', async () => {
    let rejectHeight;
    const h = await bridge(() => new Promise((_, reject) => { rejectHeight = reject; }));
    try {
      h.admit();
      h.api.update(h.input());
      h.resize();
      assert.equal(typeof rejectHeight, 'function');
      if (replacement === 'disposed') h.api.dispose();
      else h.api.update(h.input(replacement, 2));
      const boundary = h.messages.length;
      rejectHeight(new Error('Old presentation closed'));
      await settle();
      assert.equal(h.messages.slice(boundary).some(m => m.kind === 'error'), false);
    } finally { h.api.dispose(); }
  });
}

test('a current React height rejection remains visible with its original generation', async () => {
  const h = await bridge(() => Promise.reject(new Error('Current measurement denied')));
  try {
    h.admit();
    h.api.update(h.input());
    h.resize();
    await settle();
    assert.deepEqual(h.messages.filter(m => m.kind === 'error'), [
      { kind: 'error', generation: 1, message: 'Error: Current measurement denied' },
    ]);
  } finally { h.api.dispose(); }
});
