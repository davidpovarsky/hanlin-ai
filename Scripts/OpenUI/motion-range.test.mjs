import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original parser and pair-valued field owner. These calls do not
// stand in for the original Swift thumb gestures or native adjustable actions.
const output = new URL('./.motion-range-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionRangeProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-range-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionRangeProps } = await import(output.href);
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
  ? { label: 'טווח מחירים', lowerLabel: 'מחיר מזערי', upperLabel: 'מחיר מרבי' }
  : { label: 'Price range', lowerLabel: 'Minimum price', upperLabel: 'Maximum price' };
const range = (name, labels, bound, fallback = [20, 90]) =>
  'MotionRange(' + [JSON.stringify(name), JSON.stringify(labels.label),
    JSON.stringify(labels.lowerLabel), JSON.stringify(labels.upperLabel),
    '0', '100', JSON.stringify(fallback), '5', ...(bound ? [bound] : [])].join(',') + ')';
const localProgram = locale => [
  '$limits = [0,80]',
  'control = ' + range('prices', words(locale), '$limits'),
  'reset = Button("Reset",@Reset($limits))',
  'root = Stack([control,reset])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('range pair edits, Reset and hydration keep the original owner and localized labels: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program);
    try {
      await settle();
      const initial = h.find('MotionRange');
      assert.deepEqual(h.errors, []); assert.ok(initial); assert.equal(initial.enabled, true);
      for (const [key, value] of Object.entries(words(locale))) assert.equal(initial.props[key], value);
      assert.equal(initial.props.minimum, 0); assert.equal(initial.props.maximum, 100);
      assert.equal(initial.props.step, 5);
      assert.deepEqual(initial.props.defaultValue, [20, 90]);
      assert.deepEqual(initial.props.currentValue, [0, 80]);
      h.runtime.setField(initial.id, [25, 75]);
      h.runtime.setField(initial.id, [30, 75]);
      h.runtime.setField(initial.id, [30, 70]);
      await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$limits, [30, 70]);
      assert.deepEqual(h.find('MotionRange').props.currentValue, [30, 70]);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$limits, [0, 80]);
      assert.deepEqual(h.find('MotionRange').props.currentValue, [0, 80]);
      h.runtime.update(program, true, saved); await settle();
      // Hydration may correctly suppress its callback; read the actual owner.
      assert.deepEqual(h.runtime.store.getSnapshot().$limits, [30, 70]);
      assert.deepEqual(h.find('MotionRange').props.currentValue, [30, 70]);
      h.runtime.setField(h.find('MotionRange').id, [0, 0]); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$limits, [0, 0]);
      assert.deepEqual(h.find('MotionRange').props.currentValue, [0, 0]);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('two ranges sharing one pair synchronize while Reset preserves an independent pair', async () => {
  const h = mount([
    '$first = [20,80]', '$second = [10,90]',
    'one = ' + range('first', words('en'), '$first'),
    'shared = ' + range('shared', words('he'), '$first'),
    'other = ' + range('second', { ...words('en'), label: 'Separate range' }, '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,other,reset])',
  ].join('\n'));
  try {
    await settle();
    h.runtime.setField(h.find('MotionRange', 'first').id, [35, 75]); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, [35, 75]);
    assert.deepEqual(h.find('MotionRange', 'shared').props.currentValue, [35, 75]);
    h.runtime.setField(h.find('MotionRange', 'shared').id, [40, 70]); await settle();
    assert.deepEqual(h.find('MotionRange', 'first').props.currentValue, [40, 70]);
    h.runtime.setField(h.find('MotionRange', 'second').id, [15, 85]); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, [20, 80]);
    assert.deepEqual(h.runtime.store.getSnapshot().$second, [15, 85]);
    assert.deepEqual(h.find('MotionRange', 'first').props.currentValue, [20, 80]);
    assert.deepEqual(h.find('MotionRange', 'shared').props.currentValue, [20, 80]);
    assert.deepEqual(h.find('MotionRange', 'second').props.currentValue, [15, 85]);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound ranges retain pair-valued original form fields and neighboring values', async () => {
  const initial = { filters: {
    first: { componentType: 'MotionRange', value: [0, 0] },
    second: { componentType: 'MotionRange', value: [10, 90] },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + range('first', words('he')),
    'two = ' + range('second', { ...words('en'), label: 'Second range' }),
    'root = Form("filters",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.deepEqual(h.find('MotionRange', 'first').props.currentValue, [0, 0]);
    assert.deepEqual(h.find('MotionRange', 'second').props.currentValue, [10, 90]);
    h.runtime.setField(h.find('MotionRange', 'first').id, [5, 25]); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().filters.first, { componentType: 'MotionRange', value: [5, 25] });
    assert.deepEqual(h.runtime.store.getSnapshot().filters.second, initial.filters.second);
    assert.deepEqual(h.runtime.store.getSnapshot().filters.note, initial.filters.note);
    h.runtime.setField(h.find('MotionRange', 'first').id, [0, 0]); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().filters.first, initial.filters.first);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming range cannot edit either endpoint or execute its original Reset', async () => {
  const h = mount(localProgram('he'), { complete: false });
  try {
    await settle();
    const original = h.find('MotionRange'), reset = h.find('Button');
    assert.ok(original); assert.ok(reset);
    assert.equal(original.enabled, false); assert.equal(reset.enabled, false);
    h.runtime.setField(original.id, [30, 70]);
    await h.runtime.act(reset.id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$limits, [0, 80]);
    assert.deepEqual(h.find('MotionRange').props.currentValue, [0, 80]);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionRange schema requires two finite values, real labels and a positive step', () => {
  const valid = { name: 'prices', ...words('he'), minimum: 0, maximum: 100, defaultValue: [0, 0], step: 5 };
  assert.equal(motionRangeProps.safeParse(valid).success, true);
  assert.equal(motionRangeProps.safeParse({ ...valid, step: undefined }).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, name: 'n'.repeat(81) },
    { ...valid, label: '' }, { ...valid, label: 'l'.repeat(161) },
    { ...valid, lowerLabel: '' }, { ...valid, upperLabel: '' },
    { ...valid, lowerLabel: 'l'.repeat(81) }, { ...valid, upperLabel: 'u'.repeat(81) },
    { ...valid, lowerLabel: undefined }, { ...valid, upperLabel: undefined },
    { ...valid, minimum: '0' }, { ...valid, maximum: Infinity },
    { ...valid, minimum: NaN }, { ...valid, step: 0 }, { ...valid, step: -5 },
    { ...valid, step: NaN }, { ...valid, step: Infinity },
    { ...valid, defaultValue: undefined }, { ...valid, defaultValue: [] },
    { ...valid, defaultValue: [0] }, { ...valid, defaultValue: [0, 20, 40] },
    { ...valid, defaultValue: [0, '20'] }, { ...valid, defaultValue: [0, NaN] },
    { ...valid, defaultValue: [0, Infinity] }, { ...valid, defaultValue: null },
  ]) assert.equal(motionRangeProps.safeParse(invalid).success, false);
  // Ordering and live bounds depend on evaluated/native props; the hosted
  // test observes rejection through the real rendered control, not this schema.
});
