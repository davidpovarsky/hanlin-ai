import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { NativeRuntime } from './native-runtime.mjs';

// The original parser, shared field owner and host action executor are used
// directly. No navigation implementation or substitute selection store exists.
const output = new URL('./.motion-tabs-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  entryPoints: [new URL('./catalogs.jsx', import.meta.url).pathname],
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, state = {}, allowsPreviewAction = false } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview', allowsPreviewAction,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = type => nodes(h.tree).find(node => node.typeName === type);
  return h;
}
const symbols = ['books.vertical', 'magnifyingglass', 'bookmark', 'graduationcap'];
const titles = locale => locale === 'he'
  ? ['ספרייה', 'חיפוש', 'סימניות', 'לימוד'] : ['Library', 'Search', 'Saved', 'Study'];
const items = locale => titles(locale).map((title, index) => ({ symbol: symbols[index], title }));
const localProgram = locale => [
  '$section = 0',
  'tabs = MotionTabs("learningSection",' + JSON.stringify(items(locale)) + ',2,$section)',
  'readback = MotionNumber($section,"Selected section")',
  'reset = Button("Reset",@Reset($section))',
  'root = Stack([tabs,readback,reset])',
].join('\n');

for (const locale of ['en', 'he']) {
  test('original tab selection, hydration and Reset preserve zero: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program);
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      assert.deepEqual(h.find('MotionTabs').props.items, items(locale));
      assert.equal(h.find('MotionTabs').props.defaultValue, 2);
      assert.equal(h.find('MotionTabs').props.currentValue, 0);
      assert.equal(h.find('MotionTabs').enabled, true);
      const id = h.find('MotionTabs').id;
      h.runtime.setField(id, 3); h.runtime.setField(id, 0); h.runtime.setField(id, 2);
      await settle();
      assert.equal(h.state.$section, 2);
      assert.equal(h.find('MotionTabs').props.currentValue, 2);
      assert.equal(h.find('MotionNumber').props.value, 2);
      const saved = structuredClone(h.state);
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.state.$section, 0);
      assert.equal(h.find('MotionTabs').props.currentValue, 0);
      assert.equal(h.find('MotionNumber').props.value, 0);
      h.runtime.update(program, true, saved); await settle();
      // Hydration restores the supplied snapshot without echoing a new outbound edit.
      assert.equal(h.runtime.store.getSnapshot().$section, 2);
      assert.equal(h.state.$section, 0); // Last actual callback was the Reset above.
      assert.equal(h.find('MotionTabs').props.currentValue, 2);
      assert.equal(h.find('MotionNumber').props.value, 2);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('unbound MotionTabs uses the original named form field and preserves a stored zero', async () => {
  const initial = { sections: {
    learningSection: { componentType: 'MotionTabs', value: 0 },
    untouched: { componentType: 'Input', value: 'keep' },
  } };
  const h = mount([
    'tabs = MotionTabs("learningSection",' + JSON.stringify(items('he')) + ',2)',
    'root = Form("sections",Buttons([]),[FormControl("Selected section",tabs)])',
  ].join('\n'), { state: initial });
  try {
    await settle();
    assert.deepEqual(h.errors, []);
    assert.equal(h.find('MotionTabs').props.currentValue, 0);
    h.runtime.setField(h.find('MotionTabs').id, 3); await settle();
    assert.deepEqual(h.state.sections.learningSection, { componentType: 'MotionTabs', value: 3 });
    assert.deepEqual(h.state.sections.untouched, initial.sections.untouched);
    h.runtime.setField(h.find('MotionTabs').id, 0); await settle();
    assert.deepEqual(h.state.sections.learningSection, { componentType: 'MotionTabs', value: 0 });
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('the actual edited tab index reaches the permitted original host action', async () => {
  const h = mount([
    '$section = 0',
    'tabs = MotionTabs("learningSection",' + JSON.stringify(items('he')) + ',2,$section)',
    'send = Button("Use selected section",@ToAssistant("Use this section"))',
    'root = Stack([tabs,send])',
  ].join('\n'), { allowsPreviewAction: true });
  try {
    await settle();
    assert.deepEqual(h.errors, []);
    h.runtime.setField(h.find('MotionTabs').id, 3); await settle();
    assert.equal(h.find('MotionTabs').props.currentValue, 3);
    assert.equal(h.state.$section, 3);
    await h.runtime.act(h.find('Button').id); await settle();
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'Use this section');
    assert.equal(h.events[0].formState.$section, 3);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('streaming MotionTabs remains disabled and cannot write the shared index', async () => {
  const h = mount(localProgram('he'), { complete: false });
  try {
    await settle();
    assert.deepEqual(h.errors, []);
    const tabs = h.find('MotionTabs');
    assert.ok(tabs); assert.equal(tabs.enabled, false);
    h.runtime.setField(tabs.id, 3); await settle();
    assert.equal(h.state.$section, 0);
    assert.equal(h.find('MotionTabs').props.currentValue, 0);
    assert.equal(h.find('MotionNumber').props.value, 0);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});
