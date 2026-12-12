import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { NativeRuntime } from './native-runtime.mjs';

const output = new URL('./.motion-v3-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  entryPoints: [new URL('./catalogs.jsx', import.meta.url).pathname],
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionLibrary, motionV2Library, motionV3Library, openuiLibrary, torahLibrary } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, complete = true, state = {}) {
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

const boundProgram = label => [
  '$enabled = false',
  `toggle = MotionToggle("showVowels",${JSON.stringify(label)},true,$enabled)`,
  'readback = MotionCheck($enabled,"Current preference")',
  'reset = Button("Reset",@Reset($enabled))',
  'root = Stack([toggle,readback,reset])',
].join('\n');

test('explicit Motion v3 additions preserve original and v1/v2 catalog admission', () => {
  assert.equal(Object.keys(motionLibrary.components).length, 73);
  assert.deepEqual(Object.keys(motionV2Library.components).filter(name => !motionLibrary.components[name]).sort(),
    ['MotionParallaxPhotos', 'MotionProgressRing', 'MotionStudyCard']);
  assert.deepEqual(Object.keys(motionV3Library.components).filter(name => !motionV2Library.components[name]), ['MotionToggle', 'MotionConfirm', 'MotionTabs', 'MotionScratch', 'MotionPullCord', 'MotionLoopGallery', 'MotionRange', 'MotionVerticalSlider', 'MotionPoint', 'MotionReorder', 'MotionHoldConfirm', 'MotionReadingProgress', 'MotionStackingCards']);
  for (const library of [openuiLibrary, torahLibrary, motionLibrary, motionV2Library]) {
    assert.equal(library.components.MotionToggle, undefined);
    assert.equal(library.components.MotionConfirm, undefined);
    assert.equal(library.components.MotionTabs, undefined);
    assert.equal(library.components.MotionScratch, undefined);
    assert.equal(library.components.MotionPullCord, undefined);
    assert.equal(library.components.MotionLoopGallery, undefined);
    assert.equal(library.components.MotionRange, undefined);
    assert.equal(library.components.MotionVerticalSlider, undefined);
    assert.equal(library.components.MotionPoint, undefined);
    assert.equal(library.components.MotionReorder, undefined);
    assert.equal(library.components.MotionHoldConfirm, undefined);
    assert.equal(library.components.MotionReadingProgress, undefined);
    assert.equal(library.components.MotionStackingCards, undefined);
  }
  assert.ok(!motionV3Library.components.VisualCardBlock);
});

for (const label of ['Show vowels', 'הצגת ניקוד']) {
  test(`original Boolean binding, hydration and Reset retain false: ${label}`, async () => {
    const program = boundProgram(label), h = mount(program);
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      assert.equal(h.find('MotionToggle').props.label, label);
      assert.equal(h.find('MotionToggle').props.currentValue, false); // Bound false wins over default true.
      const id = h.find('MotionToggle').id;
      h.runtime.setField(id, true); h.runtime.setField(id, false); h.runtime.setField(id, true);
      await settle();
      assert.equal(h.state.$enabled, true);
      assert.equal(h.find('MotionToggle').props.currentValue, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      const saved = structuredClone(h.state);
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.state.$enabled, false);
      assert.equal(h.find('MotionToggle').props.currentValue, false);
      assert.equal(h.find('MotionCheck').props.checked, false);
      h.runtime.update(program, true, saved); await settle();
      assert.equal(h.find('MotionToggle').props.currentValue, true);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('an unbound MotionToggle uses the original named form field and preserves explicit false', async () => {
  const initial = { settings: {
    showVowels: { componentType: 'MotionToggle', value: false },
    untouched: { componentType: 'Input', value: 'keep' },
  } };
  const h = mount([
    'toggle = MotionToggle("showVowels","הצגת ניקוד",true)',
    'root = Form("settings",Buttons([]),[FormControl("Preference",toggle)])',
  ].join('\n'), true, initial);
  try {
    await settle();
    assert.deepEqual(h.errors, []);
    assert.equal(h.find('MotionToggle').props.currentValue, false);
    h.runtime.setField(h.find('MotionToggle').id, true); await settle();
    assert.deepEqual(h.state.settings.showVowels, { componentType: 'MotionToggle', value: true });
    assert.deepEqual(h.state.settings.untouched, initial.settings.untouched);
    h.runtime.setField(h.find('MotionToggle').id, false); await settle();
    assert.deepEqual(h.state.settings.showVowels, { componentType: 'MotionToggle', value: false });
    assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('streaming MotionToggle remains disabled and cannot write the shared value', async () => {
  const h = mount(boundProgram('Show vowels'), false);
  try {
    await settle();
    const toggle = h.find('MotionToggle');
    assert.ok(toggle); assert.equal(toggle.enabled, false);
    h.runtime.setField(toggle.id, true); await settle();
    assert.equal(h.find('MotionToggle').props.currentValue, false);
    assert.equal(h.state.$enabled, false);
    assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});
