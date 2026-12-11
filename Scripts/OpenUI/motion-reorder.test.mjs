import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// The actual original parser, field owner and action route. Pointer crossings,
// Swift membership identity and public UIKit custom actions need native proof.
const output = new URL('./.motion-reorder-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionReorderProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-reorder-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionReorderProps } = await import(output.href);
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
  ? { label: 'סדר הלימוד', position: 'מיקום', earlier: 'הזזה מוקדם יותר', later: 'הזזה מאוחר יותר', labels: ['פתיחה', 'תרגול', 'סיכום'] }
  : { label: 'Study order', position: 'Position', earlier: 'Move earlier', later: 'Move later', labels: ['Introduction', 'Practice', 'Summary'] };
const items = locale => words(locale).labels.map((label, index) => ({ id: ['0', 'practice', 'summary'][index], label }));
const order = ['0', 'practice', 'summary'];
const reorder = (name, locale, binding, rows = items(locale), fallback = [...order].reverse()) => {
  const w = words(locale);
  return 'MotionReorder(' + [name, w.label, w.position, w.earlier, w.later, rows, fallback]
    .map(JSON.stringify).concat(binding ? [binding] : []).join(',') + ')';
};
const localProgram = locale => [
  '$order = ' + JSON.stringify(order), '$note = "keep"',
  'control = ' + reorder('order', locale, '$order'),
  'reset = Button("Reset",@Reset($order))',
  'set = Button("Set order",@Set($order,["summary","0","practice"]))',
  'root = Stack([control,reset,set])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('ordered IDs, Set, Reset and hydration preserve the original owner and localized moves: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program), w = words(locale);
    try {
      await settle();
      const initial = h.find('MotionReorder');
      assert.deepEqual(h.errors, []); assert.ok(initial); assert.equal(initial.enabled, true);
      assert.equal(initial.props.label, w.label); assert.equal(initial.props.positionLabel, w.position);
      assert.equal(initial.props.moveEarlierLabel, w.earlier); assert.equal(initial.props.moveLaterLabel, w.later);
      assert.deepEqual(initial.props.items, items(locale));
      assert.deepEqual(initial.props.currentValue, order);
      assert.deepEqual(initial.props.defaultValue, [...order].reverse());
      // These are genuine field edits through the existing owner; they do not
      // stand in for the original Swift pointer-crossing algorithm.
      h.runtime.setField(initial.id, ['practice', '0', 'summary']);
      h.runtime.setField(initial.id, ['practice', 'summary', '0']);
      await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$order, ['practice', 'summary', '0']);
      assert.deepEqual(h.find('MotionReorder').props.currentValue, ['practice', 'summary', '0']);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$order, order);
      assert.deepEqual(h.find('MotionReorder').props.currentValue, order);
      h.runtime.update(program, true, saved); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$order, ['practice', 'summary', '0']);
      assert.deepEqual(h.find('MotionReorder').props.currentValue, ['practice', 'summary', '0']);
      const buttons = nodes(h.tree).filter(node => node.typeName === 'Button');
      assert.equal(buttons.length, 2);
      await h.runtime.act(buttons[1].id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$order, ['summary', '0', 'practice']);
      assert.deepEqual(h.find('MotionReorder').props.currentValue, ['summary', '0', 'practice']);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('shared reorder projections synchronize and Reset preserves a separately reordered field', async () => {
  const h = mount([
    '$first = ' + JSON.stringify(order), '$second = ' + JSON.stringify(order),
    'one = ' + reorder('first', 'en', '$first'),
    'shared = ' + reorder('shared', 'he', '$first'),
    'other = ' + reorder('second', 'en', '$second'),
    'reset = Button("Reset first",@Reset($first))',
    'root = Stack([one,shared,other,reset])',
  ].join('\n'));
  try {
    await settle();
    h.runtime.setField(h.find('MotionReorder', 'first').id, ['summary', '0', 'practice']); await settle();
    assert.deepEqual(h.find('MotionReorder', 'shared').props.currentValue, ['summary', '0', 'practice']);
    h.runtime.setField(h.find('MotionReorder', 'shared').id, ['practice', 'summary', '0']); await settle();
    assert.deepEqual(h.find('MotionReorder', 'first').props.currentValue, ['practice', 'summary', '0']);
    h.runtime.setField(h.find('MotionReorder', 'second').id, ['summary', 'practice', '0']); await settle();
    await h.runtime.act(h.find('Button').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$first, order);
    assert.deepEqual(h.runtime.store.getSnapshot().$second, ['summary', 'practice', '0']);
    assert.deepEqual(h.find('MotionReorder', 'first').props.currentValue, order);
    assert.deepEqual(h.find('MotionReorder', 'shared').props.currentValue, order);
    assert.deepEqual(h.find('MotionReorder', 'second').props.currentValue, ['summary', 'practice', '0']);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('unbound reorder forms retain independent arrays and neighboring values', async () => {
  const initial = { boards: {
    first: { componentType: 'MotionReorder', value: [...order] },
    second: { componentType: 'MotionReorder', value: ['summary', '0', 'practice'] },
    note: { componentType: 'Input', value: 'keep this note' },
  } };
  const h = mount([
    'one = ' + reorder('first', 'he'), 'two = ' + reorder('second', 'en'),
    'root = Form("boards",Buttons([]),[FormControl("First",one),FormControl("Second",two)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.deepEqual(h.find('MotionReorder', 'first').props.currentValue, order);
    h.runtime.setField(h.find('MotionReorder', 'first').id, ['practice', 'summary', '0']); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().boards.first, { componentType: 'MotionReorder', value: ['practice', 'summary', '0'] });
    assert.deepEqual(h.runtime.store.getSnapshot().boards.second, initial.boards.second);
    assert.deepEqual(h.runtime.store.getSnapshot().boards.note, initial.boards.note);
    h.runtime.setField(h.find('MotionReorder', 'first').id, order); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().boards.first, initial.boards.first);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming reorder cannot change the array or execute original Reset', async () => {
  const current = ['practice', 'summary', '0'];
  const h = mount(localProgram('he'), { complete: false, state: { $order: current } });
  try {
    await settle();
    const control = h.find('MotionReorder'), reset = h.find('Button');
    assert.ok(control); assert.ok(reset);
    assert.equal(control.enabled, false); assert.equal(reset.enabled, false);
    assert.deepEqual(control.props.currentValue, current);
    h.runtime.setField(control.id, order);
    await h.runtime.act(reset.id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$order, current);
    assert.deepEqual(h.find('MotionReorder').props.currentValue, current);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('live labels and membership use current inputs while malformed orders remain unnormalized for native validation', async () => {
  const program = rows => ['$order = ' + JSON.stringify(rows.map(row => row.id)),
    'control = ' + reorder('order', 'en', '$order', rows, rows.map(row => row.id)),
    'root = Stack([control])'].join('\n');
  const first = items('en'), h = mount(program(first));
  try {
    await settle();
    const id = h.find('MotionReorder').id;
    h.runtime.setField(id, ['summary', '0', 'practice']); await settle();
    const renamed = first.map(row => ({ ...row, label: 'Renamed ' + row.label }));
    h.runtime.update(program(renamed), true, h.runtime.store.getSnapshot()); await settle();
    assert.deepEqual(h.find('MotionReorder').props.items, renamed);
    assert.deepEqual(h.find('MotionReorder').props.currentValue, ['summary', '0', 'practice']);
    const replacement = [{ id: '0', label: 'Retained' }, { id: 'new', label: 'New card' }];
    h.runtime.update(program(replacement), true, { $order: ['new', '0'] }); await settle();
    assert.deepEqual(h.find('MotionReorder').props.items, replacement);
    assert.deepEqual(h.find('MotionReorder').props.currentValue, ['new', '0']);
    for (const invalid of [['new', 'new'], ['unknown', '0'], ['0'], [0, 'new']]) {
      h.runtime.setField(h.find('MotionReorder').id, invalid); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot().$order, invalid);
      assert.deepEqual(h.find('MotionReorder').props.currentValue, invalid);
    }
    h.runtime.update(program([]), true, { $order: [] }); await settle();
    assert.deepEqual(h.find('MotionReorder').props.currentValue, []);
    assert.deepEqual(h.find('MotionReorder').props.items, []);
    const one = [{ id: 'only', label: 'Only card' }];
    h.runtime.update(program(one), true, { $order: ['only'] }); await settle();
    assert.deepEqual(h.find('MotionReorder').props.currentValue, ['only']);
    assert.deepEqual(h.find('MotionReorder').props.items, one);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('MotionReorder schema requires localized controls and string IDs without an arbitrary collection cap', () => {
  const w = words('he');
  const valid = { name: 'order', label: w.label, positionLabel: w.position,
    moveEarlierLabel: w.earlier, moveLaterLabel: w.later,
    items: items('he'), defaultValue: order };
  assert.equal(motionReorderProps.safeParse(valid).success, true);
  assert.equal(motionReorderProps.safeParse({ ...valid, items: [], defaultValue: [] }).success, true);
  assert.equal(motionReorderProps.safeParse({ ...valid, items: [{ id: 'a', label: 'א' }], defaultValue: ['a'] }).success, true);
  const many = Array.from({ length: 65 }, (_, i) => ({ id: String(i), label: 'Card ' + i }));
  assert.equal(motionReorderProps.safeParse({ ...valid, items: many, defaultValue: many.map(row => row.id) }).success, true);
  for (const invalid of [
    { ...valid, name: '' }, { ...valid, label: '' }, { ...valid, positionLabel: '' },
    { ...valid, moveEarlierLabel: undefined }, { ...valid, moveLaterLabel: '' },
    { ...valid, items: 'not an array' }, { ...valid, items: [{ id: '', label: 'Card' }] },
    { ...valid, items: [{ id: 'a', label: '' }] }, { ...valid, items: [{ id: 0, label: 'Card' }] },
    { ...valid, defaultValue: undefined }, { ...valid, defaultValue: [0] },
    { ...valid, defaultValue: [''] }, { ...valid, defaultValue: { order } },
  ]) assert.equal(motionReorderProps.safeParse(invalid).success, false);
  // Cross-field uniqueness/permutation, native platform availability and
  // physical drag semantics are checked by the actual Swift/native route.
});
