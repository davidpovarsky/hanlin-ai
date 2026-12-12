import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original catalog evaluator, shared data and Set/Reset actions.
// Photo inspection, page controls and native scrolling require the hosted tests.
const output = new URL('./.motion-parallax-photos-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-parallax-photos-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };
const initial = locale => [
  { id: 'cover', src: 'https://example.invalid/cover.png', alt: locale === 'he' ? 'כריכת הספר' : 'Book cover' },
  { id: 'page', src: 'https://example.invalid/page.png', alt: locale === 'he' ? 'עמוד שני' : 'Second page' },
];
const recaptioned = locale => initial(locale).map((photo, index) => ({
  ...photo, alt: locale === 'he' ? ['כריכה מעודכנת', 'עמוד מעודכן'][index] : ['Updated cover', 'Updated page'][index],
}));
const reidentified = locale => recaptioned(locale).map((photo, index) => ({
  ...photo, id: ['rebound-cover', 'rebound-page'][index],
}));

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
const program = (locale, style) => [
  '$photos = ' + JSON.stringify(initial(locale)), '$height = 220', '$note = "keep"',
  'gallery = MotionParallaxPhotos($photos,$height,' + JSON.stringify(style) + ')',
  'caption = Button("Recaption",@Set($photos,' + JSON.stringify(recaptioned(locale)) + '))',
  'identity = Button("Reidentify",@Set($photos,' + JSON.stringify(reidentified(locale)) + '))',
  'resize = Button("Resize",@Set($height,280))',
  'reset = Button("Reset",@Reset($photos))',
  'resetHeight = Button("Reset height",@Reset($height))',
  'root = Stack([gallery,caption,identity,resize,reset,resetHeight])',
].join('\n');

for (const style of ['parallax', 'layered']) {
  for (const locale of ['en', 'he']) {
    test('original ' + style + ' photos preserve same-URL data updates, hydration and Reset: ' + locale, async () => {
      const source = program(locale, style), h = mount(source);
      try {
        await settle();
        assert.deepEqual(h.errors, []);
        const original = h.all('MotionParallaxPhotos')[0];
        assert.ok(original); assert.equal(original.enabled, true);
        assert.deepEqual(original.props.items, initial(locale));
        assert.equal(original.props.style, style); assert.equal(original.props.height, 220);
        await h.runtime.act(h.button('Recaption').id); await settle();
        assert.deepEqual(h.runtime.store.getSnapshot().$photos, recaptioned(locale));
        assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, recaptioned(locale));
        assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items.map(photo => photo.src), initial(locale).map(photo => photo.src));
        await h.runtime.act(h.button('Reidentify').id); await settle();
        assert.deepEqual(h.runtime.store.getSnapshot().$photos, reidentified(locale));
        assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, reidentified(locale));
        assert.equal(h.all('MotionParallaxPhotos')[0].id, original.id);
        await h.runtime.act(h.button('Resize').id); await settle();
        assert.equal(h.runtime.store.getSnapshot().$height, 280);
        assert.equal(h.all('MotionParallaxPhotos')[0].props.height, 280);

        const saved = structuredClone(h.runtime.store.getSnapshot());
        saved.$photos = [...saved.$photos].reverse();
        const beforeHydration = h.states.length;
        h.runtime.update(source, true, saved); await settle();
        assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, saved.$photos);
        assert.equal(h.all('MotionParallaxPhotos')[0].id, original.id);
        assert.equal(h.states.length, beforeHydration, 'Original hydration must not echo a new data edit.');
        await h.runtime.act(h.button('Reset').id);
        await h.runtime.act(h.button('Reset height').id); await settle();
        assert.deepEqual(h.runtime.store.getSnapshot().$photos, initial(locale));
        assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, initial(locale));
        assert.equal(h.runtime.store.getSnapshot().$height, 220);
        assert.equal(h.all('MotionParallaxPhotos')[0].props.height, 220);
        assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
        assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
      } finally { h.runtime.dispose(); }
    });
  }
}

test('original parallax variants keep distinct data targets and expose no invented selected field', async () => {
  const first = initial('en'), second = initial('he').map(photo => ({ ...photo, id: 'other-' + photo.id }));
  const source = [
    '$first = ' + JSON.stringify(first), '$second = ' + JSON.stringify(second),
    'one = MotionParallaxPhotos($first,220,"parallax")',
    'two = MotionParallaxPhotos($second,180,"layered")',
    'change = Button("Change first",@Set($first,' + JSON.stringify(recaptioned('en')) + '))',
    'root = Stack([one,two,change])',
  ].join('\n');
  const h = mount(source);
  try {
    await settle();
    const ids = h.all('MotionParallaxPhotos').map(node => node.id);
    assert.equal(new Set(ids).size, 2);
    h.runtime.setField(ids[0], 'page'); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, first);
    assert.deepEqual(h.runtime.store.getSnapshot().$second, second);
    await h.runtime.act(h.button('Change first').id); await settle();
    assert.deepEqual(h.all('MotionParallaxPhotos').map(node => node.id), ids);
    assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, recaptioned('en'));
    assert.deepEqual(h.all('MotionParallaxPhotos')[1].props.items, second);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

for (const style of ['parallax', 'layered']) {
  test('streaming ' + style + ' photo data/actions remain disabled without replay on completion', async () => {
    const source = program('he', style), h = mount(source, { complete: false });
    try {
      await settle();
      const gallery = h.all('MotionParallaxPhotos')[0];
      assert.ok(gallery); assert.equal(gallery.enabled, false);
      for (const label of ['Recaption', 'Reidentify', 'Resize', 'Reset', 'Reset height']) {
        assert.equal(h.button(label).enabled, false);
        await h.runtime.act(h.button(label).id);
      }
      h.runtime.setField(gallery.id, 'page'); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$photos, initial('he'));
      assert.equal(h.runtime.store.getSnapshot().$height, 220);
      h.runtime.update(source, true, structuredClone(h.runtime.store.getSnapshot())); await settle();
      assert.equal(h.all('MotionParallaxPhotos')[0].enabled, true);
      assert.deepEqual(h.all('MotionParallaxPhotos')[0].props.items, initial('he'));
      assert.equal(h.all('MotionParallaxPhotos')[0].props.height, 220);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}
