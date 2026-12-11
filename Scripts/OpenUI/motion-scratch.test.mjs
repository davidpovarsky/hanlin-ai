import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original parser, field store, Reset executor and production
// registration schema. Physical scratching is a separate native obligation.
const output = new URL('./.motion-scratch-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionScratchProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-scratch-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionScratchProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, state = {} } = {}) {
  const h = { tree: undefined, state: {}, stateEvents: [], errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview',
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; },
    onState: next => { h.state = next; h.stateEvents.push(structuredClone(next)); },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, name) => nodes(h.tree).find(node => node.typeName === type &&
    (name === undefined || node.props.name === name));
  return h;
}
const words = locale => locale === 'he'
  ? { label: 'גרדו או הפעילו לחשיפת התשובה', answer: 'ארבע' }
  : { label: 'Scratch or activate to reveal the answer', answer: 'Four' };
const card = (name, label, answer, bound, fallback = true) =>
  'MotionScratch(' + [JSON.stringify(name), JSON.stringify(label), JSON.stringify(answer),
    String(fallback), ...(bound ? [bound] : [])].join(',') + ')';
const localProgram = locale => {
  const { label, answer } = words(locale);
  return [
    '$revealed = false',
    'scratch = ' + card('answer', label, answer, '$revealed'),
    'readback = MotionCheck($revealed,"Revealed")',
    'reset = Button("Reset",@Reset($revealed))',
    'root = Stack([scratch,readback,reset])',
  ].join('\n');
};

for (const locale of ['en', 'he']) {
  test('scratch reveal edit, hydration and localized content use the original Boolean owner: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program);
    try {
      await settle();
      const initial = h.find('MotionScratch');
      assert.deepEqual(h.errors, []);
      assert.equal(initial.props.label, words(locale).label);
      assert.equal(initial.props.answer, words(locale).answer);
      assert.equal(initial.props.currentValue, false); // Bound false wins over default true.
      assert.equal(initial.props.scratchResetRevision, 0);
      h.runtime.setField(initial.id, true); await settle();
      assert.equal(h.runtime.store.getSnapshot().$revealed, true);
      assert.equal(h.find('MotionScratch').props.currentValue, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$revealed, false);
      assert.equal(h.find('MotionScratch').props.currentValue, false);
      assert.equal(h.find('MotionScratch').props.scratchResetRevision, 1);
      h.runtime.update(program, true, saved); await settle();
      assert.equal(h.runtime.store.getSnapshot().$revealed, true);
      assert.equal(h.find('MotionScratch').props.currentValue, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      assert.equal(h.find('MotionScratch').props.scratchResetRevision, 1);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('an equal-false Reset advances only the affected original scratch rendering identities', async () => {
  const program = [
    '$first = false',
    '$second = false',
    'one = ' + card('one', 'Reveal first', 'First answer', '$first'),
    'shared = ' + card('shared', 'Reveal same answer', 'First answer', '$first'),
    'two = ' + card('two', 'Reveal second', 'Second answer', '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,two,reset])',
  ].join('\n');
  const h = mount(program);
  try {
    await settle();
    const before = structuredClone(h.runtime.store.getSnapshot());
    const stateEvents = h.stateEvents.length;
    for (const name of ['one', 'shared', 'two']) {
      assert.equal(h.find('MotionScratch', name).props.currentValue, false);
      assert.equal(h.find('MotionScratch', name).props.scratchResetRevision, 0);
    }
    // No Boolean edit precedes this Reset: it represents the covered/partially
    // scratched case. The test proves reset intent projection, not a drag.
    await h.runtime.act(h.find('Button').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot(), before);
    assert.equal(h.stateEvents.length, stateEvents); // No synthetic persistence callback.
    assert.equal(h.find('MotionScratch', 'one').props.scratchResetRevision, 1);
    assert.equal(h.find('MotionScratch', 'shared').props.scratchResetRevision, 1);
    assert.equal(h.find('MotionScratch', 'two').props.scratchResetRevision, 0);
    h.runtime.update(program, true, before); await settle();
    assert.equal(h.find('MotionScratch', 'one').props.scratchResetRevision, 1);
    h.runtime.setField(h.find('MotionScratch', 'two').id, true); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.equal(h.find('MotionScratch', 'one').props.currentValue, false);
    assert.equal(h.find('MotionScratch', 'one').props.scratchResetRevision, 2);
    assert.equal(h.find('MotionScratch', 'two').props.currentValue, true);
    assert.equal(h.find('MotionScratch', 'two').props.scratchResetRevision, 0);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound scratch cards preserve explicit false and independent original form fields', async () => {
  const initial = { answers: {
    first: { componentType: 'MotionScratch', value: false },
    second: { componentType: 'MotionScratch', value: false },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + card('first', words('he').label, words('he').answer),
    'two = ' + card('second', 'Reveal second', 'Second answer'),
    'root = Form("answers",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.equal(h.find('MotionScratch', 'first').props.currentValue, false);
    assert.equal(h.find('MotionScratch', 'second').props.currentValue, false);
    h.runtime.setField(h.find('MotionScratch', 'first').id, true); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().answers.first, { componentType: 'MotionScratch', value: true });
    assert.deepEqual(h.runtime.store.getSnapshot().answers.second, initial.answers.second);
    assert.deepEqual(h.runtime.store.getSnapshot().answers.note, initial.answers.note);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming scratch cannot edit its Boolean or execute a Reset identity change', async () => {
  const h = mount(localProgram('he'), { complete: false });
  try {
    await settle();
    const scratch = h.find('MotionScratch'), reset = h.find('Button');
    assert.ok(scratch); assert.ok(reset);
    assert.equal(scratch.enabled, false);
    assert.equal(reset.enabled, false);
    h.runtime.setField(scratch.id, true);
    await h.runtime.act(reset.id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$revealed, false);
    assert.equal(h.find('MotionScratch').props.currentValue, false);
    assert.equal(h.find('MotionScratch').props.scratchResetRevision, 0);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionScratch production schema rejects incomplete text and non-Boolean defaults', () => {
  const valid = { name: 'answer', label: words('he').label, answer: words('he').answer, defaultValue: false };
  assert.equal(motionScratchProps.safeParse(valid).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, name: 'n'.repeat(81) },
    { ...valid, label: '' }, { ...valid, label: 'l'.repeat(161) },
    { ...valid, answer: '' }, { ...valid, answer: 'a'.repeat(1001) },
    { ...valid, answer: 4 }, { ...valid, defaultValue: 'false' }, { ...valid, defaultValue: 1 },
  ]) assert.equal(motionScratchProps.safeParse(invalid).success, false);
});
