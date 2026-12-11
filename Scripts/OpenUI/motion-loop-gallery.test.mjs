import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Real original evaluator/store/action projection. These are data/permission
// observations, not a substitute for native paging or full-size image gestures.
const output = new URL('./.motion-loop-gallery-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionLoopGalleryProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-loop-gallery-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionLoopGalleryProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };
const photos = locale => [
  { id: 'cover', src: 'https://example.invalid/cover.png', alt: locale === 'he' ? 'כריכת הספר' : 'Book cover' },
  { id: 'page', src: 'https://example.invalid/page.png', alt: locale === 'he' ? 'עמוד שני' : 'Second page' },
];
const replacement = locale => [
  photos(locale)[1],
  { id: 'detail', src: 'https://example.invalid/detail.png', alt: locale === 'he' ? 'פרט מוגדל' : 'Image detail' },
];

function mount(program, { complete = true, state = {} } = {}) {
  const h = { tree: undefined, states: [], errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview',
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; },
    onState: value => h.states.push(structuredClone(value)),
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.all = type => nodes(h.tree).filter(node => node.typeName === type);
  h.button = label => h.all('Button').find(node => node.props.label === label);
  return h;
}
const program = locale => [
  '$photos = ' + JSON.stringify(photos(locale)),
  '$note = "keep"',
  'gallery = MotionLoopGallery($photos,220)',
  'replace = Button("Replace",@Set($photos,' + JSON.stringify(replacement(locale)) + '))',
  'reset = Button("Reset",@Reset($photos))',
  'root = Stack([gallery,replace,reset])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('loop gallery real image data follows original Set, hydration and Reset: ' + locale, async () => {
    const source = program(locale), h = mount(source);
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      const initial = h.all('MotionLoopGallery')[0];
      assert.ok(initial); assert.equal(initial.enabled, true);
      assert.deepEqual(initial.props.items, photos(locale));
      assert.equal(initial.props.height, 220);
      await h.runtime.act(h.button('Replace').id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$photos, replacement(locale));
      assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, replacement(locale));
      assert.equal(h.all('MotionLoopGallery')[0].id, initial.id);
      const saved = structuredClone(h.runtime.store.getSnapshot()), callbacks = h.states.length;
      h.runtime.update(source, true, saved); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$photos, replacement(locale));
      assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, replacement(locale));
      assert.equal(h.all('MotionLoopGallery')[0].id, initial.id);
      assert.equal(h.states.length, callbacks, 'Hydration must not echo a new data edit.');
      await h.runtime.act(h.button('Reset').id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$photos, photos(locale));
      assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, photos(locale));
      assert.equal(h.all('MotionLoopGallery')[0].id, initial.id);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('loop galleries retain separate original data targets and are not invented selection fields', async () => {
  const first = photos('en'), second = photos('he').map(x => ({ ...x, id: 'other-' + x.id }));
  const h = mount([
    '$first = ' + JSON.stringify(first), '$second = ' + JSON.stringify(second),
    'one = MotionLoopGallery($first,220)', 'two = MotionLoopGallery($second,180)',
    'change = Button("Change first",@Set($first,' + JSON.stringify([...first].reverse()) + '))',
    'root = Stack([one,two,change])',
  ].join('\n'));
  try {
    await settle();
    const ids = h.all('MotionLoopGallery').map(x => x.id);
    assert.equal(new Set(ids).size, 2);
    // The original component exposes no selected-index binding. A field event
    // cannot manufacture one or overwrite its source array.
    h.runtime.setField(ids[0], 1); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, first);
    await h.runtime.act(h.button('Change first').id); await settle();
    assert.deepEqual(h.all('MotionLoopGallery').map(x => x.id), ids);
    assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, [...first].reverse());
    assert.deepEqual(h.all('MotionLoopGallery')[1].props.items, second);
    assert.deepEqual(h.runtime.store.getSnapshot().$second, second);
    const stable = structuredClone(h.runtime.store.getSnapshot());
    stable.$first = stable.$first.map(x => ({ ...x, src: x.src + '?version=2', alt: x.alt + ' updated' }));
    h.runtime.update([
      '$first = ' + JSON.stringify(first), '$second = ' + JSON.stringify(second),
      'one = MotionLoopGallery($first,220)', 'two = MotionLoopGallery($second,180)',
      'change = Button("Change first",@Set($first,' + JSON.stringify([...first].reverse()) + '))',
      'root = Stack([one,two,change])',
    ].join('\n'), true, stable);
    await settle();
    assert.deepEqual(h.all('MotionLoopGallery').map(x => x.id), ids);
    assert.deepEqual(h.all('MotionLoopGallery')[0].props.items.map(x => x.id), stable.$first.map(x => x.id));
    assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, stable.$first);
    assert.deepEqual(h.all('MotionLoopGallery')[1].props.items, second);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming loop gallery and its original data actions stay disabled', async () => {
  const h = mount(program('he'), { complete: false });
  try {
    await settle();
    const gallery = h.all('MotionLoopGallery')[0];
    assert.ok(gallery); assert.equal(gallery.enabled, false);
    assert.equal(h.button('Replace').enabled, false); assert.equal(h.button('Reset').enabled, false);
    await h.runtime.act(h.button('Replace').id);
    await h.runtime.act(h.button('Reset').id);
    h.runtime.setField(gallery.id, 1); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$photos, photos('he'));
    assert.deepEqual(h.all('MotionLoopGallery')[0].props.items, photos('he'));
    assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionLoopGallery production schema preserves one-to-ten photo bounds and rejects malformed data', () => {
  const photo = photos('en')[0];
  assert.equal(motionLoopGalleryProps.safeParse({ items: [photo] }).success, true);
  assert.equal(motionLoopGalleryProps.safeParse({ items: Array.from({ length: 10 }, (_, i) => ({ ...photo, id: String(i) })), height: 360 }).success, true);
  for (const invalid of [
    { items: [] }, { items: Array.from({ length: 11 }, (_, i) => ({ ...photo, id: String(i) })) },
    { items: [{ ...photo, id: '' }] }, { items: [{ ...photo, id: 'x'.repeat(81) }] },
    { items: [{ ...photo, src: 'not a URL' }] }, { items: [{ ...photo, src: 'https://example.invalid/' + 'x'.repeat(2048) }] },
    { items: [{ ...photo, alt: '' }] }, { items: [{ ...photo, alt: undefined }] }, { items: [{ ...photo, alt: 'x'.repeat(161) }] },
    { items: [photo], height: 139 }, { items: [photo], height: 361 },
    { items: [photo], height: NaN }, { items: [photo], height: Infinity }, { items: [photo], height: '220' },
  ]) assert.equal(motionLoopGalleryProps.safeParse(invalid).success, false);
});
