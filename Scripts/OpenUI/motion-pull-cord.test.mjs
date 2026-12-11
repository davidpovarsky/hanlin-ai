import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original parser, field owner, Reset and production schema.
// Actual pulls and accessibility activation remain genuine native obligations.
const output = new URL('./.motion-pull-cord-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionPullCordProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-pull-cord-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionPullCordProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, state = {} } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview',
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, name) => nodes(h.tree).find(node => node.typeName === type &&
    (name === undefined || node.props.name === name));
  return h;
}
const words = locale => locale === 'he'
  ? { label: 'תצוגת לילה', onLabel: 'פעיל', offLabel: 'כבוי' }
  : { label: 'Night display', onLabel: 'On', offLabel: 'Off' };
const cord = (name, labels, bound, fallback = true) =>
  'MotionPullCord(' + [JSON.stringify(name), JSON.stringify(labels.label),
    JSON.stringify(labels.onLabel), JSON.stringify(labels.offLabel),
    String(fallback), ...(bound ? [bound] : [])].join(',') + ')';
const localProgram = locale => [
  '$enabled = false',
  'cord = ' + cord('nightDisplay', words(locale), '$enabled'),
  'readback = MotionCheck($enabled,"Current preference")',
  'reset = Button("Reset",@Reset($enabled))',
  'root = Stack([cord,readback,reset])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('pull cord Boolean edits, hydration and localized labels use the original owner: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program);
    try {
      await settle();
      const initial = h.find('MotionPullCord');
      assert.deepEqual(h.errors, []);
      assert.ok(initial); assert.equal(initial.enabled, true);
      for (const [key, value] of Object.entries(words(locale))) assert.equal(initial.props[key], value);
      assert.equal(initial.props.defaultValue, true);
      assert.equal(initial.props.currentValue, false);
      h.runtime.setField(initial.id, true); h.runtime.setField(initial.id, false); h.runtime.setField(initial.id, true);
      await settle();
      assert.equal(h.runtime.store.getSnapshot().$enabled, true);
      assert.equal(h.find('MotionPullCord').props.currentValue, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$enabled, false);
      assert.equal(h.find('MotionPullCord').props.currentValue, false);
      assert.equal(h.find('MotionCheck').props.checked, false);
      h.runtime.update(program, true, saved); await settle();
      // The owner snapshot, not the onState callback cache, is authoritative
      // after original hydration, which may correctly suppress an echo.
      assert.equal(h.runtime.store.getSnapshot().$enabled, true);
      assert.equal(h.find('MotionPullCord').props.currentValue, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('pull cords sharing a reactive target synchronize without changing an independent field', async () => {
  const program = [
    '$first = false', '$second = false',
    'one = ' + cord('first', words('en'), '$first'),
    'shared = ' + cord('shared', { ...words('en'), label: 'Same preference' }, '$first'),
    'other = ' + cord('second', words('he'), '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,other,reset])',
  ].join('\n');
  const h = mount(program);
  try {
    await settle();
    for (const name of ['first', 'shared', 'second']) assert.equal(h.find('MotionPullCord', name).props.currentValue, false);
    h.runtime.setField(h.find('MotionPullCord', 'first').id, true); await settle();
    assert.equal(h.runtime.store.getSnapshot().$first, true);
    assert.equal(h.find('MotionPullCord', 'first').props.currentValue, true);
    assert.equal(h.find('MotionPullCord', 'shared').props.currentValue, true);
    assert.equal(h.find('MotionPullCord', 'second').props.currentValue, false);
    h.runtime.setField(h.find('MotionPullCord', 'second').id, true); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$first, false);
    assert.equal(h.runtime.store.getSnapshot().$second, true);
    assert.equal(h.find('MotionPullCord', 'first').props.currentValue, false);
    assert.equal(h.find('MotionPullCord', 'shared').props.currentValue, false);
    assert.equal(h.find('MotionPullCord', 'second').props.currentValue, true);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound pull cords preserve explicit false and independent original form fields', async () => {
  const initial = { preferences: {
    first: { componentType: 'MotionPullCord', value: false },
    second: { componentType: 'MotionPullCord', value: false },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + cord('first', words('he')),
    'two = ' + cord('second', { ...words('en'), label: 'Second preference' }),
    'root = Form("preferences",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.equal(h.find('MotionPullCord', 'first').props.currentValue, false);
    assert.equal(h.find('MotionPullCord', 'second').props.currentValue, false);
    h.runtime.setField(h.find('MotionPullCord', 'first').id, true); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.first, { componentType: 'MotionPullCord', value: true });
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.second, initial.preferences.second);
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.note, initial.preferences.note);
    h.runtime.setField(h.find('MotionPullCord', 'first').id, false); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.first, initial.preferences.first);
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.note, initial.preferences.note);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming pull cord cannot edit its Boolean or execute Reset', async () => {
  const h = mount(localProgram('he'), { complete: false });
  try {
    await settle();
    const original = h.find('MotionPullCord'), reset = h.find('Button');
    assert.ok(original); assert.ok(reset);
    assert.equal(original.enabled, false); assert.equal(reset.enabled, false);
    h.runtime.setField(original.id, true);
    await h.runtime.act(reset.id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$enabled, false);
    assert.equal(h.find('MotionPullCord').props.currentValue, false);
    assert.equal(h.find('MotionCheck').props.checked, false);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionPullCord production schema rejects missing localized labels and non-Boolean defaults', () => {
  const valid = { name: 'nightDisplay', ...words('he'), defaultValue: false };
  assert.equal(motionPullCordProps.safeParse(valid).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, name: 'n'.repeat(81) },
    { ...valid, label: '' }, { ...valid, label: 'l'.repeat(161) },
    { ...valid, onLabel: '' }, { ...valid, onLabel: 'o'.repeat(81) },
    { ...valid, offLabel: '' }, { ...valid, offLabel: 'f'.repeat(81) },
    { ...valid, onLabel: undefined }, { ...valid, offLabel: undefined },
    { ...valid, label: 3 }, { ...valid, defaultValue: 'false' },
    { ...valid, defaultValue: 1 }, { ...valid, defaultValue: null },
  ]) assert.equal(motionPullCordProps.safeParse(invalid).success, false);
});
