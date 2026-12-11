import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original parser and scalar field owner. Native adjustable
// actions, vertical geometry and pointer snapping require the hosted cases.
const output = new URL('./.motion-vertical-slider-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionVerticalSliderProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-vertical-slider-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionVerticalSliderProps } = await import(output.href);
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
const label = locale => locale === 'he' ? 'עוצמת התצוגה' : 'Display intensity';
const slider = (name, text, bound, fallback = 5) =>
  'MotionVerticalSlider(' + [JSON.stringify(name), JSON.stringify(text), '-10', '10',
    String(fallback), '2', ...(bound ? [bound] : [])].join(',') + ')';
const localProgram = locale => [
  '$level = 0',
  'control = ' + slider('intensity', label(locale), '$level'),
  'reset = Button("Reset",@Reset($level))',
  'root = Stack([control,reset])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('vertical scalar edits, Reset and hydration keep zero and the localized original owner: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program);
    try {
      await settle();
      const initial = h.find('MotionVerticalSlider');
      assert.deepEqual(h.errors, []); assert.ok(initial); assert.equal(initial.enabled, true);
      assert.equal(initial.props.label, label(locale));
      assert.equal(initial.props.minimum, -10); assert.equal(initial.props.maximum, 10);
      assert.equal(initial.props.step, 2); assert.equal(initial.props.defaultValue, 5);
      assert.equal(initial.props.currentValue, 0);
      h.runtime.setField(initial.id, 2);
      h.runtime.setField(initial.id, 4);
      h.runtime.setField(initial.id, 6);
      await settle();
      assert.equal(h.runtime.store.getSnapshot().$level, 6);
      assert.equal(h.find('MotionVerticalSlider').props.currentValue, 6);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$level, 0);
      assert.equal(h.find('MotionVerticalSlider').props.currentValue, 0);
      h.runtime.update(program, true, saved); await settle();
      // Hydration may suppress onState; the actual owner remains authoritative.
      assert.equal(h.runtime.store.getSnapshot().$level, 6);
      assert.equal(h.find('MotionVerticalSlider').props.currentValue, 6);
      h.runtime.setField(h.find('MotionVerticalSlider').id, -2); await settle();
      assert.equal(h.runtime.store.getSnapshot().$level, -2);
      assert.equal(h.find('MotionVerticalSlider').props.currentValue, -2);
      h.runtime.setField(h.find('MotionVerticalSlider').id, 0); await settle();
      assert.equal(h.runtime.store.getSnapshot().$level, 0);
      assert.equal(h.find('MotionVerticalSlider').props.currentValue, 0);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('shared vertical sliders synchronize one scalar while Reset preserves an independent value', async () => {
  const h = mount([
    '$first = 0', '$second = -4',
    'one = ' + slider('first', label('en'), '$first'),
    'shared = ' + slider('shared', label('he'), '$first'),
    'other = ' + slider('second', 'Separate intensity', '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,other,reset])',
  ].join('\n'));
  try {
    await settle();
    h.runtime.setField(h.find('MotionVerticalSlider', 'first').id, 2); await settle();
    assert.equal(h.runtime.store.getSnapshot().$first, 2);
    assert.equal(h.find('MotionVerticalSlider', 'shared').props.currentValue, 2);
    h.runtime.setField(h.find('MotionVerticalSlider', 'shared').id, 4); await settle();
    assert.equal(h.find('MotionVerticalSlider', 'first').props.currentValue, 4);
    h.runtime.setField(h.find('MotionVerticalSlider', 'second').id, -2); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$first, 0);
    assert.equal(h.runtime.store.getSnapshot().$second, -2);
    assert.equal(h.find('MotionVerticalSlider', 'first').props.currentValue, 0);
    assert.equal(h.find('MotionVerticalSlider', 'shared').props.currentValue, 0);
    assert.equal(h.find('MotionVerticalSlider', 'second').props.currentValue, -2);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound vertical sliders preserve zero in original form fields and neighboring values', async () => {
  const initial = { preferences: {
    first: { componentType: 'MotionVerticalSlider', value: 0 },
    second: { componentType: 'MotionVerticalSlider', value: -4 },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + slider('first', label('he')),
    'two = ' + slider('second', 'Separate intensity'),
    'root = Form("preferences",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.equal(h.find('MotionVerticalSlider', 'first').props.currentValue, 0);
    assert.equal(h.find('MotionVerticalSlider', 'second').props.currentValue, -4);
    h.runtime.setField(h.find('MotionVerticalSlider', 'first').id, 2); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.first, { componentType: 'MotionVerticalSlider', value: 2 });
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.second, initial.preferences.second);
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.note, initial.preferences.note);
    h.runtime.setField(h.find('MotionVerticalSlider', 'first').id, 0); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().preferences.first, initial.preferences.first);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming vertical slider cannot edit the scalar or execute original Reset', async () => {
  const h = mount(localProgram('he'), { complete: false, state: { $level: 4 } });
  try {
    await settle();
    const original = h.find('MotionVerticalSlider'), reset = h.find('Button');
    assert.ok(original); assert.ok(reset);
    assert.equal(original.enabled, false); assert.equal(reset.enabled, false);
    assert.equal(original.props.currentValue, 4);
    h.runtime.setField(original.id, 6);
    await h.runtime.act(reset.id); await settle();
    // Reset would change 4 to the source initializer 0 if it were admitted.
    assert.equal(h.runtime.store.getSnapshot().$level, 4);
    assert.equal(h.find('MotionVerticalSlider').props.currentValue, 4);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionVerticalSlider schema requires a finite scalar, real label and positive step', () => {
  const valid = { name: 'intensity', label: label('he'), minimum: -10, maximum: 10, defaultValue: 0, step: 2 };
  assert.equal(motionVerticalSliderProps.safeParse(valid).success, true);
  assert.equal(motionVerticalSliderProps.safeParse({ ...valid, step: undefined }).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, name: 'n'.repeat(81) },
    { ...valid, label: '' }, { ...valid, label: 'l'.repeat(161) },
    { ...valid, label: undefined }, { ...valid, minimum: '-10' },
    { ...valid, minimum: NaN }, { ...valid, minimum: -Infinity },
    { ...valid, maximum: Infinity }, { ...valid, step: 0 },
    { ...valid, step: -2 }, { ...valid, step: NaN }, { ...valid, step: Infinity },
    { ...valid, defaultValue: undefined }, { ...valid, defaultValue: '0' },
    { ...valid, defaultValue: [] }, { ...valid, defaultValue: [0] },
    { ...valid, defaultValue: NaN }, { ...valid, defaultValue: Infinity },
    { ...valid, defaultValue: null },
  ]) assert.equal(motionVerticalSliderProps.safeParse(invalid).success, false);
  // Increasing bounds and evaluated live values are checked by the actual
  // native projection, which must not silently normalize the original owner.
});
