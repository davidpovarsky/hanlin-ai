import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

// Exercise the actual shipping bridge and original interpreter. The native
// target never mounts React; only the WK message endpoint/DOM shell is replaced.
const dir = dirname(fileURLToPath(import.meta.url));
const generated = resolve(dir, `.native-input-order-${process.pid}.generated.mjs`);
const bundle = await build({ entryPoints: [resolve(dir, 'bridge.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
  plugins: [{ name: 'native-test-css', setup(builder) {
    builder.onResolve({ filter: /\.css$/ }, args => ({ path: args.path, namespace: 'native-test-css' }));
    builder.onLoad({ filter: /.*/, namespace: 'native-test-css' }, () => ({ contents: '', loader: 'js' }));
  } }],
});
await writeFile(generated, bundle.outputFiles[0].contents);
after(() => unlink(generated));

const program = `$name = ""
$other = "Original"
nameField = Input("name", "Full name", "text", null, $name)
otherField = Input("other", "Other field", "text", null, $other)
root = Stack([nameField, otherField])`;
const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];
const settle = () => new Promise(resolve => setImmediate(resolve));
let instance = 0;
async function bridge(onAction) {
  const messages = [];
  globalThis.window = { webkit: { messageHandlers: { hanlinOpenUI: { postMessage(body) {
    messages.push(structuredClone(body));
    return body.kind === 'action' && onAction ? onAction(body) : Promise.resolve(null);
  } } } } };
  globalThis.document = { compatMode: 'CSS1Compat', getElementById: () => ({ getBoundingClientRect: () => ({ height: 1 }) }) };
  globalThis.ResizeObserver = class { observe() {} };
  await import(`${pathToFileURL(generated).href}?instance=${++instance}`);
  const api = window.hanlinOpenUI;
  const input = { program, complete: true, target: 'swiftui', state: {},
    catalogID: 'openui.original@1', generation: 1, updateSequence: 1, acknowledgedEditSequence: 0 };
  api.update(input); await settle();
  const field = name => nodes(messages.findLast(m => m.kind === 'tree')?.tree).find(n => n.props?.name === name);
  const state = () => messages.findLast(m => m.kind === 'state')?.state;
  return { api, input, messages, field, state };
}

test('a delayed Swift snapshot cannot roll back a newer native Input edit', async () => {
  const h = await bridge();
  try {
    const id = h.field('name').id;
    h.api.field(id, 'David C', 1, 1); await settle();
    const older = structuredClone(h.state());
    h.api.field(id, 'David Cohen', 1, 2); await settle();
    h.api.update({ ...h.input, state: older, updateSequence: 2, acknowledgedEditSequence: 1 });
    await settle();
    assert.equal(h.field('name').props.currentValue, 'David Cohen');
    assert.equal(h.state().$name, 'David Cohen');
  } finally { h.api.dispose(); }
});

test('burst ASCII, Hebrew and composed Unicode survive delayed echoes and duplicate commands', async () => {
  for (const expected of ['David Cohen', 'דוד כהן', 'Cafe\u0301 👩🏽‍💻']) {
    const h = await bridge();
    try {
      const id = h.field('name').id;
      let sequence = 0, prefix = '', older;
      for (const point of expected) {
        prefix += point;
        h.api.field(id, prefix, 1, ++sequence);
        if (sequence === 2) { await settle(); older = structuredClone(h.state()); }
      }
      await settle();
      h.api.update({ ...h.input, state: older, updateSequence: 2, acknowledgedEditSequence: 2 });
      h.api.field(id, 'outdated duplicate', 1, 1); await settle();
      assert.equal(h.field('name').props.currentValue, expected);
      assert.equal(h.state().$name, expected);
      assert.equal(h.messages.findLast(m => m.kind === 'state').editSequence, sequence);
    } finally { h.api.dispose(); }
  }
});

test('latest state includes both fields and a current host echo can add a sibling value', async () => {
  const h = await bridge();
  try {
    h.api.field(h.field('name').id, 'David Cohen', 1, 1);
    h.api.field(h.field('other').id, 'Another edit', 1, 2); await settle();
    const latest = h.messages.findLast(m => m.kind === 'state');
    assert.equal(latest.state.$name, 'David Cohen');
    assert.equal(latest.state.$other, 'Another edit');
    // A host may receive only the newest burst snapshot. Its merge baseline must
    // still account for both changes, not just the immediately preceding key.
    assert.notEqual(latest.previous.$name, latest.state.$name);
    assert.notEqual(latest.previous.$other, latest.state.$other);
    h.api.update({ ...h.input, state: { ...latest.state, $sibling: 'Preserved' },
      updateSequence: 3, acknowledgedEditSequence: 2 });
    await settle();
    h.api.field(h.field('name').id, 'David Cohen!', 1, 3); await settle();
    assert.equal(h.state().$sibling, 'Preserved');
    assert.equal(h.state().$other, 'Another edit');
  } finally { h.api.dispose(); }
});

test('a new state-store/source generation deliberately replaces state and fences old work', async () => {
  const h = await bridge();
  try {
    const id = h.field('name').id;
    h.api.field(id, 'Edited', 1, 1); await settle();
    const edited = structuredClone(h.state());
    h.api.update({ ...h.input, generation: 2, updateSequence: 1,
      state: { $name: 'Restored by Undo', $other: 'Reset' } });
    await settle();
    assert.equal(h.field('name').props.currentValue, 'Restored by Undo');
    h.api.field(id, 'Late old field', 1, 9);
    h.api.update({ ...h.input, state: edited, updateSequence: 99, acknowledgedEditSequence: 9 });
    await settle();
    assert.equal(h.field('name').props.currentValue, 'Restored by Undo');
    assert.equal(h.field('other').props.currentValue, 'Reset');
    const nextProgram = program.replace('$name = ""', '$name = "New source default"');
    h.api.update({ ...h.input, program: nextProgram, generation: 3, updateSequence: 1, state: {} });
    await settle();
    assert.equal(h.field('name').props.currentValue, 'New source default');
    h.api.field(h.field('name').id, 'New source default', 3, 1); await settle();
    assert.equal(h.messages.findLast(m => m.kind === 'state').editSequence, 1);
    assert.equal(h.messages.findLast(m => m.kind === 'tree').editSequence, 1);
  } finally { h.api.dispose(); }
});

test('a rejected action from a replaced generation cannot report an error on the new content', async () => {
  let rejectAction;
  const h = await bridge(() => new Promise((_, reject) => { rejectAction = reject; }));
  try {
    const actionProgram = 'root = Stack([Buttons([Button("Continue", @ToAssistant("Continue"))])])';
    h.api.update({ ...h.input, program: actionProgram, generation: 2, updateSequence: 1 });
    await settle();
    const button = nodes(h.messages.findLast(m => m.kind === 'tree').tree).find(n => n.typeName === 'Button');
    h.api.action(button.id, 2); await settle();
    assert.equal(typeof rejectAction, 'function');
    h.api.update({ ...h.input, generation: 3, updateSequence: 1 });
    await settle();
    const boundary = h.messages.length;
    rejectAction(new Error('Old action denied'));
    await settle();
    assert.equal(h.messages.slice(boundary).some(m => m.kind === 'error'), false);
    assert.equal(h.field('name').props.currentValue, '');
  } finally { h.api.dispose(); }
});
