import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// These cases exercise the original evaluator and field/action transport.
// Swift's original Button callback and its synchronous pending owner require
// the separate hosted native tests; portable results do not qualify that UI.
const output = new URL('./.motion-study-card-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV2Library, motionV3Library } from "./catalogs.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-study-card-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV2Library, motionV3Library } = await import(output.href);
after(() => unlink(output));
const versions = [['v2', motionV2Library], ['v3', motionV3Library]];
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => {
  await new Promise(resolve => setImmediate(resolve));
  await new Promise(resolve => setImmediate(resolve));
};
const words = locale => locale === 'he'
  ? { front: 'מהו הערך הראשון?', back: 'הערך הראשון הוא אחד.', otherFront: 'מהו הערך השני?', otherBack: 'הערך השני הוא שניים.' }
  : { front: 'What is the first value?', back: 'The first value is one.', otherFront: 'What is the second value?', otherBack: 'The second value is two.' };
const program = locale => {
  const w = words(locale);
  return [
    '$flipped = false', '$other = false', '$note = "keep"',
    'one = MotionStudyCard("first",' + JSON.stringify(w.front) + ',' + JSON.stringify(w.back) + ',$flipped)',
    'two = MotionStudyCard("second",' + JSON.stringify(w.otherFront) + ',' + JSON.stringify(w.otherBack) + ',$other)',
    'reveal = Button("Reveal",@Set($flipped,true))',
    'reset = Button("Reset",@Reset($flipped))',
    'root = Stack([one,two,reveal,reset])',
  ].join('\n');
};
function mount(library, source, { complete = true, state = {} } = {}) {
  const h = { tree: undefined, states: [], errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library, policy: 'localPreview',
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; },
    onState: (next, previous) => h.states.push({
      next: structuredClone(next), previous: structuredClone(previous),
    }),
    onError: error => h.errors.push(error),
    onAction: event => h.events.push(event),
  });
  h.runtime.update(source, complete, state);
  h.all = type => nodes(h.tree).filter(node => node.typeName === type);
  h.card = name => h.all('MotionStudyCard').find(node => node.props.name === name);
  h.button = label => h.all('Button').find(node => node.props.label === label);
  return h;
}

for (const [version, library] of versions) {
  for (const locale of ['en', 'he']) {
    test('original Study Card ' + version + '/' + locale + ' preserves ordered Boolean writes, Set/Reset and hydration', async () => {
      const source = program(locale), h = mount(library, source);
      try {
        await settle();
        assert.deepEqual(h.errors, []);
        const first = h.card('first'), second = h.card('second');
        assert.ok(first); assert.ok(second); assert.notEqual(first.id, second.id);
        assert.equal(first.enabled, true);
        assert.equal(first.props.currentValue, false);
        assert.equal(first.props.front, words(locale).front);
        assert.equal(first.props.back, words(locale).back);

        // These are real original bridge field writes in one JS turn. The
        // native suite separately proves the Button computes this sequence.
        const doubleStart = h.states.length;
        h.runtime.setField(first.id, true);
        h.runtime.setField(first.id, false);
        await settle();
        assert.deepEqual(h.states.slice(doubleStart).map(event => event.next.$flipped), [true, false]);
        assert.equal(h.runtime.store.getSnapshot().$flipped, false);
        assert.equal(h.card('first').props.currentValue, false);
        assert.equal(h.card('second').props.currentValue, false);

        const tripleStart = h.states.length;
        h.runtime.setField(first.id, true);
        h.runtime.setField(first.id, false);
        h.runtime.setField(first.id, true);
        await settle();
        assert.deepEqual(h.states.slice(tripleStart).map(event => event.next.$flipped), [true, false, true]);
        assert.equal(h.runtime.store.getSnapshot().$flipped, true);
        assert.equal(h.card('first').props.currentValue, true);
        assert.equal(h.card('first').id, first.id);
        assert.equal(h.runtime.store.getSnapshot().$other, false);

        await h.runtime.act(h.button('Reset').id); await settle();
        assert.equal(h.runtime.store.getSnapshot().$flipped, false);
        await h.runtime.act(h.button('Reveal').id); await settle();
        assert.equal(h.runtime.store.getSnapshot().$flipped, true);
        assert.equal(h.runtime.store.getSnapshot().$other, false);

        const saved = structuredClone(h.runtime.store.getSnapshot());
        saved.$other = true;
        const beforeHydration = h.states.length;
        h.runtime.update(source, true, saved); await settle();
        assert.equal(h.states.length, beforeHydration, 'Hydration must not echo a new original field edit.');
        assert.equal(h.card('first').id, first.id);
        assert.equal(h.card('second').id, second.id);
        assert.equal(h.card('first').props.currentValue, true);
        assert.equal(h.card('second').props.currentValue, true);
        await h.runtime.act(h.button('Reset').id); await settle();
        assert.equal(h.runtime.store.getSnapshot().$flipped, false);
        assert.equal(h.runtime.store.getSnapshot().$other, true);
        assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
        assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
      } finally { h.runtime.dispose(); }
    });
  }
}

test('unbound original Study Card names preserve independent typed form values', async () => {
  const source = [
    'one = MotionStudyCard("first","First question","First answer")',
    'two = MotionStudyCard("second","Second question","Second answer")',
    'root = Stack([one,two])',
  ].join('\n');
  const h = mount(motionV3Library, source);
  try {
    await settle();
    const first = h.card('first'), second = h.card('second');
    assert.ok(first); assert.ok(second); assert.notEqual(first.id, second.id);
    assert.equal(first.props.currentValue, null);
    assert.equal(second.props.currentValue, null);
    h.runtime.setField(first.id, true); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().first, { value: true, componentType: 'MotionStudyCard' });
    assert.equal(h.card('second').props.currentValue, null);
    h.runtime.setField(second.id, true); h.runtime.setField(first.id, false); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().first, { value: false, componentType: 'MotionStudyCard' });
    assert.deepEqual(h.runtime.store.getSnapshot().second, { value: true, componentType: 'MotionStudyCard' });
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

for (const [version, library] of versions) {
  test('incomplete original Study Card ' + version + ' rejects edits/actions without completion replay', async () => {
    const source = program('he'), h = mount(library, source, { complete: false });
    try {
      await settle();
      const first = h.card('first');
      assert.ok(first); assert.equal(first.enabled, false);
      assert.equal(h.button('Reveal').enabled, false);
      const before = h.states.length;
      h.runtime.setField(first.id, true);
      h.runtime.setField(first.id, false);
      await h.runtime.act(h.button('Reveal').id); await settle();
      assert.equal(h.states.length, before);
      assert.equal(h.runtime.store.getSnapshot().$flipped, false);
      h.runtime.update(source, true, structuredClone(h.runtime.store.getSnapshot())); await settle();
      assert.equal(h.card('first').enabled, true);
      assert.equal(h.card('first').props.currentValue, false);
      h.runtime.setField(h.card('first').id, true); await settle();
      assert.equal(h.runtime.store.getSnapshot().$flipped, true);
      await h.runtime.act(h.button('Reset').id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$flipped, false);
      assert.equal(h.runtime.store.getSnapshot().$other, false);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}
