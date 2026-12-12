import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// This exercises the actual original evaluator and shared data owner.
// It does not emulate native scrolling or inspect the progress-bar pixels.
const output = new URL('./.motion-reading-progress-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionReadingProgressProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-reading-progress-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionReadingProgressProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, policy = 'localPreview', state = {} } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy, allowsPreviewAction: true,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, label) => nodes(h.tree).find(node => node.typeName === type
    && (label === undefined || node.props.label === label));
  return h;
}

const words = locale => locale === 'he'
  ? { label: 'קטע קריאה', paragraphs: ['**טקסט מילולי** — אין עיצוב Markdown.', '<a href="https://example.invalid">קישור מילולי בלבד</a>'], updated: ['קטע מעודכן', 'מילים חדשות'] }
  : { label: 'Reading excerpt', paragraphs: ['**Literal text** — no Markdown rendering.', '<a href="https://example.invalid">Literal link only</a>'], updated: ['Updated excerpt', 'New words'] };
const programFor = locale => {
  const w = words(locale);
  return [
    '$note = "keep"',
    '$paragraphs = ' + JSON.stringify(w.paragraphs),
    '$height = 240',
    'reader = MotionReadingProgress(' + JSON.stringify(w.label) + ',$paragraphs,$height)',
    'change = Button("Set excerpts",@Set($paragraphs,' + JSON.stringify(w.updated) + '))',
    'reset = Button("Reset excerpts",@Reset($paragraphs))',
    'changeHeight = Button("Set viewport",@Set($height,320.5))',
    'resetHeight = Button("Reset viewport",@Reset($height))',
    'root = Stack([reader,change,reset,changeHeight,resetHeight])',
  ].join('\n');
};

for (const locale of ['en', 'he']) {
  test('original reader projects exact localized plain text without a percentage field: ' + locale, async () => {
    const w = words(locale), h = mount(programFor(locale));
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      const reader = h.find('MotionReadingProgress');
      assert.ok(reader); assert.equal(reader.enabled, true);
      assert.equal(reader.props.label, w.label);
      assert.deepEqual(reader.props.paragraphs, w.paragraphs);
      assert.equal(reader.props.height, 240);
      for (const key of ['name', 'value', 'currentValue', 'progress', 'hasAction']) {
        assert.equal(reader.props[key], undefined, key + ' must not create a reader-owned field/action');
      }
      assert.deepEqual(h.runtime.store.getSnapshot().$paragraphs, w.paragraphs);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('existing Set, Reset and hydration update reader data through the original owner', async () => {
  const program = programFor('he'), w = words('he'), h = mount(program);
  try {
    await settle();
    const readerID = h.find('MotionReadingProgress').id;
    await h.runtime.act(h.find('Button', 'Set excerpts').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$paragraphs, w.updated);
    assert.deepEqual(h.find('MotionReadingProgress').props.paragraphs, w.updated);
    assert.equal(h.find('MotionReadingProgress').id, readerID);
    await h.runtime.act(h.find('Button', 'Set viewport').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$height, 320.5);
    assert.equal(h.find('MotionReadingProgress').props.height, 320.5);
    assert.equal(h.find('MotionReadingProgress').id, readerID);
    const saved = structuredClone(h.runtime.store.getSnapshot());
    await h.runtime.act(h.find('Button', 'Reset excerpts').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$paragraphs, w.paragraphs);
    assert.deepEqual(h.find('MotionReadingProgress').props.paragraphs, w.paragraphs);
    await h.runtime.act(h.find('Button', 'Reset viewport').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$height, 240);
    assert.equal(h.find('MotionReadingProgress').props.height, 240);
    h.runtime.update(program, true, saved); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$paragraphs, w.updated);
    assert.deepEqual(h.find('MotionReadingProgress').props.paragraphs, w.updated);
    assert.equal(h.runtime.store.getSnapshot().$height, 320.5);
    assert.equal(h.find('MotionReadingProgress').props.height, 320.5);
    assert.equal(h.find('MotionReadingProgress').id, readerID);
    assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('the reader cannot acquire an implicit field or host action in preview or live policy', async () => {
  for (const policy of ['localPreview', 'live']) {
    const h = mount(programFor('en'), { policy });
    try {
      await settle();
      const reader = h.find('MotionReadingProgress'), before = structuredClone(h.runtime.store.getSnapshot());
      assert.ok(reader);
      h.runtime.setField(reader.id, 1); await settle();
      await h.runtime.act(reader.id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot(), before);
      assert.deepEqual(h.find('MotionReadingProgress').props.paragraphs, words('en').paragraphs);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  }
});

test('streaming keeps original reader data without admitting controls or edits', async () => {
  const h = mount(programFor('he'), { complete: false });
  try {
    await settle();
    const reader = h.find('MotionReadingProgress');
    assert.ok(reader); assert.equal(reader.enabled, false);
    assert.deepEqual(reader.props.paragraphs, words('he').paragraphs);
    const before = structuredClone(h.runtime.store.getSnapshot());
    h.runtime.setField(reader.id, 1);
    await h.runtime.act(reader.id);
    await h.runtime.act(h.find('Button', 'Set excerpts').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot(), before);
    assert.deepEqual(h.find('MotionReadingProgress').props.paragraphs, words('he').paragraphs);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('the registered production schema bounds actual text and viewport inputs', () => {
  const valid = { label: 'Reading', paragraphs: ['Literal **text**'] };
  assert.equal(motionReadingProgressProps.safeParse(valid).success, true);
  assert.equal(motionReadingProgressProps.safeParse({ ...valid, height: 240.5 }).success, true);
  assert.equal(motionReadingProgressProps.safeParse({ label: '🙂'.repeat(80), paragraphs: ['🙂'.repeat(400)], height: 480 }).success, true);
  assert.equal(motionReadingProgressProps.safeParse({ label: 'A', paragraphs: Array(16).fill('A'.repeat(800)), height: 120 }).success, true);
  for (const [index, bad] of [
    { ...valid, label: '' }, { ...valid, label: '🙂'.repeat(81) },
    { ...valid, paragraphs: [] }, { ...valid, paragraphs: Array(17).fill('a') },
    { ...valid, paragraphs: [''] }, { ...valid, paragraphs: ['🙂'.repeat(401)] },
    { ...valid, paragraphs: [4] }, { ...valid, paragraphs: [{ text: 'Not a plain string' }] },
    ...[119, 481, NaN, Infinity, -Infinity, '240'].map(height => ({ ...valid, height })),
  ].entries()) {
    assert.equal(motionReadingProgressProps.safeParse(bad).success, false,
      'Invalid schema fixture ' + index + ': ' + JSON.stringify(bad));
  }
  const parsed = motionReadingProgressProps.parse({ ...valid, progress: 1, action: 'unregistered' });
  assert.deepEqual(parsed, valid, 'Undeclared percentage/action fields must not enter the registered props');
});
