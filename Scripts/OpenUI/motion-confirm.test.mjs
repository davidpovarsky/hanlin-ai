import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { NativeRuntime } from './native-runtime.mjs';

// Exercise the original parser, store and action executor with the real v3
// catalog. The callbacks observe dispatch; they do not implement host effects.
const output = new URL('./.motion-confirm-test.generated.mjs', import.meta.url);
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

function mount(program, { complete = true, allowsPreviewAction = false } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy: 'localPreview', allowsPreviewAction,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, {});
  h.find = type => nodes(h.tree).find(node => node.typeName === type);
  return h;
}

const localProgram = label => [
  '$confirmed = false',
  'confirm = MotionConfirm(' + JSON.stringify(label) + ',@Set($confirmed,true))',
  'readback = MotionCheck($confirmed,"Current confirmation")',
  'reset = Button("Reset",@Reset($confirmed))',
  'root = Stack([confirm,readback,reset])',
].join('\n');

for (const label of ['Confirm learning', 'אישור סיום לימוד']) {
  test('original confirmation action and Reset share one Boolean owner: ' + label, async () => {
    const h = mount(localProgram(label));
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      const confirm = h.find('MotionConfirm');
      assert.ok(confirm);
      assert.equal(confirm.props.label, label);
      assert.equal(confirm.props.hasAction, true);
      assert.equal(confirm.enabled, true);
      assert.equal(h.state.$confirmed, false);
      assert.equal(h.find('MotionCheck').props.checked, false);
      await h.runtime.act(confirm.id); await settle();
      assert.equal(h.state.$confirmed, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.state.$confirmed, false);
      assert.equal(h.find('MotionCheck').props.checked, false);
      await h.runtime.act(h.find('MotionConfirm').id); await settle();
      assert.equal(h.state.$confirmed, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('explicit confirmation returns the actual edited state through the original allowed host action', async () => {
  const h = mount([
    '$note = ""',
    'field = Input("note","Study note","text",null,$note)',
    'confirm = MotionConfirm("Confirm note",@ToAssistant("Use this note"))',
    'root = Stack([field,confirm])',
  ].join('\n'), { allowsPreviewAction: true });
  try {
    await settle();
    assert.deepEqual(h.errors, []);
    assert.equal(h.find('MotionConfirm').enabled, true);
    const note = 'Learn together — לימוד משותף';
    h.runtime.setField(h.find('Input').id, note); await settle();
    assert.equal(h.state.$note, note);
    assert.equal(h.find('Input').props.currentValue, note);
    await h.runtime.act(h.find('MotionConfirm').id); await settle();
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'Use this note');
    assert.equal(h.events[0].formState.$note, note);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('streaming and disallowed preview confirmations cannot mutate state or dispatch host effects', async () => {
  const streaming = mount(localProgram('Confirm learning'), { complete: false });
  try {
    await settle();
    assert.deepEqual(streaming.errors, []);
    assert.equal(streaming.find('MotionConfirm').enabled, false);
    await streaming.runtime.act(streaming.find('MotionConfirm').id); await settle();
    assert.equal(streaming.state.$confirmed, false);
    assert.equal(streaming.find('MotionCheck').props.checked, false);
    assert.deepEqual(streaming.calls, []); assert.deepEqual(streaming.events, []);
  } finally { streaming.runtime.dispose(); }
  for (const action of ['@ToAssistant("Send this note")', '@OpenUrl("https://example.invalid")']) {
    const h = mount('confirm = MotionConfirm("Confirm external action",' + action + ')\nroot = Stack([confirm])');
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      assert.ok(h.find('MotionConfirm'));
      assert.equal(h.find('MotionConfirm').enabled, false);
      const before = structuredClone(h.state);
      await h.runtime.act(h.find('MotionConfirm').id); await settle();
      assert.deepEqual(h.state, before);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  }
});
