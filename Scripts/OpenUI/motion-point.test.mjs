import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// Original parser, pair owner and actions only. Physical two-axis drag, RTL
// geometry and actual UIKit custom-action exposure require the native cases.
const output = new URL('./.motion-point-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionPointProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-point-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionPointProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, state = {} } = {}) {
  const h = { tree: undefined, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview',
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, name) => nodes(h.tree).find(node => node.typeName === type &&
    (name === undefined || node.props.name === name));
  return h;
}
const words = locale => locale === 'he'
  ? { label: 'מיקום התרשים', x: 'אופקי', y: 'אנכי', up: 'הגדלת הערך האנכי', down: 'הקטנת הערך האנכי' }
  : { label: 'Chart position', x: 'Horizontal', y: 'Vertical', up: 'Increase vertical value', down: 'Decrease vertical value' };
const point = (name, locale, bound, fallback = [5, 5]) => {
  const w = words(locale);
  return 'MotionPoint(' + [name, w.label, w.x, w.y, w.up, w.down].map(JSON.stringify).concat(
    ['-10', '10', '-20', '20', JSON.stringify(fallback), '2', '5', ...(bound ? [bound] : [])]
  ).join(',') + ')';
};
const localProgram = locale => [
  '$point = [0,0]',
  'control = ' + point('position', locale, '$point'),
  'reset = Button("Reset",@Reset($point))',
  'set = Button("Set point",@Set($point,[-4,15]))',
  'root = Stack([control,reset,set])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('point coordinates, Set, Reset and hydration preserve zero and localized axes: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program), w = words(locale);
    try {
      await settle();
      const initial = h.find('MotionPoint');
      assert.deepEqual(h.errors, []); assert.ok(initial); assert.equal(initial.enabled, true);
      assert.equal(initial.props.label, w.label);
      assert.equal(initial.props.xLabel, w.x); assert.equal(initial.props.yLabel, w.y);
      assert.equal(initial.props.increaseYLabel, w.up); assert.equal(initial.props.decreaseYLabel, w.down);
      assert.deepEqual(initial.props.defaultValue, [5, 5]); assert.deepEqual(initial.props.currentValue, [0, 0]);
      assert.equal(initial.props.xStep, 2); assert.equal(initial.props.yStep, 5);
      h.runtime.setField(initial.id, [2, 0]);
      h.runtime.setField(initial.id, [2, 5]);
      h.runtime.setField(initial.id, [8, -5]);
      await settle();
      // A point is not a range: x > y must remain in the original order.
      assert.deepEqual(h.runtime.store.getSnapshot().$point, [8, -5]);
      assert.deepEqual(h.find('MotionPoint').props.currentValue, [8, -5]);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$point, [0, 0]);
      assert.deepEqual(h.find('MotionPoint').props.currentValue, [0, 0]);
      h.runtime.update(program, true, saved); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$point, [8, -5]);
      assert.deepEqual(h.find('MotionPoint').props.currentValue, [8, -5]);
      const buttons = nodes(h.tree).filter(node => node.typeName === 'Button');
      assert.equal(buttons.length, 2);
      await h.runtime.act(buttons[1].id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$point, [-4, 15]);
      assert.deepEqual(h.find('MotionPoint').props.currentValue, [-4, 15]);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('shared point controls synchronize both coordinates and Reset preserves an independent point', async () => {
  const h = mount([
    '$first = [0,0]', '$second = [8,-5]',
    'one = ' + point('first', 'en', '$first'),
    'shared = ' + point('shared', 'he', '$first'),
    'other = ' + point('second', 'en', '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,other,reset])',
  ].join('\n'));
  try {
    await settle();
    h.runtime.setField(h.find('MotionPoint', 'first').id, [4, 10]); await settle();
    assert.deepEqual(h.find('MotionPoint', 'shared').props.currentValue, [4, 10]);
    h.runtime.setField(h.find('MotionPoint', 'shared').id, [-2, 15]); await settle();
    assert.deepEqual(h.find('MotionPoint', 'first').props.currentValue, [-2, 15]);
    h.runtime.setField(h.find('MotionPoint', 'second').id, [8, -10]); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, [0, 0]);
    assert.deepEqual(h.runtime.store.getSnapshot().$second, [8, -10]);
    assert.deepEqual(h.find('MotionPoint', 'first').props.currentValue, [0, 0]);
    assert.deepEqual(h.find('MotionPoint', 'shared').props.currentValue, [0, 0]);
    assert.deepEqual(h.find('MotionPoint', 'second').props.currentValue, [8, -10]);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound point controls retain the original form pair and neighboring values', async () => {
  const initial = { positions: {
    first: { componentType: 'MotionPoint', value: [0, 0] },
    second: { componentType: 'MotionPoint', value: [8, -5] },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + point('first', 'he'),
    'two = ' + point('second', 'en'),
    'root = Form("positions",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.deepEqual(h.find('MotionPoint', 'first').props.currentValue, [0, 0]);
    assert.deepEqual(h.find('MotionPoint', 'second').props.currentValue, [8, -5]);
    h.runtime.setField(h.find('MotionPoint', 'first').id, [4, -10]); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().positions.first, { componentType: 'MotionPoint', value: [4, -10] });
    assert.deepEqual(h.runtime.store.getSnapshot().positions.second, initial.positions.second);
    assert.deepEqual(h.runtime.store.getSnapshot().positions.note, initial.positions.note);
    h.runtime.setField(h.find('MotionPoint', 'first').id, [0, 0]); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().positions.first, initial.positions.first);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming point control cannot edit either coordinate or execute original Reset', async () => {
  const h = mount(localProgram('he'), { complete: false, state: { $point: [4, 10] } });
  try {
    await settle();
    const original = h.find('MotionPoint'), reset = h.find('Button');
    assert.ok(original); assert.ok(reset);
    assert.equal(original.enabled, false); assert.equal(reset.enabled, false);
    assert.deepEqual(original.props.currentValue, [4, 10]);
    h.runtime.setField(original.id, [6, 15]);
    await h.runtime.act(reset.id); await settle();
    // An admitted Reset would write initializer [0,0], not the saved pair.
    assert.deepEqual(h.runtime.store.getSnapshot().$point, [4, 10]);
    assert.deepEqual(h.find('MotionPoint').props.currentValue, [4, 10]);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionPoint schema requires two finite coordinates, localized axes and positive steps', () => {
  const w = words('he');
  const valid = { name: 'position', label: w.label, xLabel: w.x, yLabel: w.y,
    increaseYLabel: w.up, decreaseYLabel: w.down, xMinimum: -10, xMaximum: 10,
    yMinimum: -20, yMaximum: 20, defaultValue: [8, -5], xStep: 2, yStep: 5 };
  assert.equal(motionPointProps.safeParse(valid).success, true);
  assert.equal(motionPointProps.safeParse({ ...valid, xStep: undefined, yStep: undefined }).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, label: '' }, { ...valid, xLabel: '' },
    { ...valid, yLabel: undefined }, { ...valid, increaseYLabel: '' }, { ...valid, decreaseYLabel: 'x'.repeat(81) },
    { ...valid, xMinimum: '-10' }, { ...valid, yMinimum: NaN },
    { ...valid, xMaximum: Infinity }, { ...valid, yMinimum: -Infinity },
    { ...valid, xStep: 0 }, { ...valid, yStep: -2 }, { ...valid, xStep: NaN }, { ...valid, yStep: Infinity },
    { ...valid, defaultValue: undefined }, { ...valid, defaultValue: [0] }, { ...valid, defaultValue: [0, 0, 0] },
    { ...valid, defaultValue: [NaN, 0] }, { ...valid, defaultValue: [0, Infinity] },
    { ...valid, defaultValue: { x: 0, y: 0 } }, { ...valid, defaultValue: [0, '0'] },
  ]) assert.equal(motionPointProps.safeParse(invalid).success, false);
  // Native projection validates domain ordering, distinct y action labels and
  // each live coordinate without silently rewriting the original field owner.
});
