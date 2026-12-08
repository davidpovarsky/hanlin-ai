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
async function bridge(onAction, onState) {
  const messages = [];
  globalThis.window = { webkit: { messageHandlers: { hanlinOpenUI: { postMessage(body) {
    messages.push(structuredClone(body));
    if (body.kind === 'action' && onAction) return onAction(body);
    if (body.kind === 'state' && onState) return onState(body);
    return Promise.resolve(null);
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

test('immediate Save waits for the full native snapshot to reach the host', async () => {
  for (const expected of ['Persisted answer', 'דוד כהן', 'Cafe\u0301 👩🏽‍💻']) {
    let pause = false, durable = {}, waiting = [];
    const h = await bridge(undefined, body => {
      if (!pause) { durable = structuredClone(body.state); return Promise.resolve(null); }
      return new Promise(resolve => waiting.push(() => {
        durable = structuredClone(body.state); resolve(null);
      }));
    });
    try {
      const id = h.field('name').id;
      h.api.field(id, expected.slice(0, 3), 1, 1); await settle();
      pause = true;
      h.api.field(id, expected, 1, 2);
      let saved = false;
      // Before a commit protocol existed, the enclosing host saved immediately.
      // The same assertion proves that this old path does not wait for delivery.
      const commit = h.api.commit ? h.api.commit(1, 2) : Promise.resolve();
      const saving = commit.then(() => { saved = true; return structuredClone(durable); });
      await settle();
      assert.equal(saved, false, 'Done must not save an acknowledged prefix');
      pause = false;
      for (const release of waiting.splice(0)) release();
      const snapshot = await saving;
      assert.equal(snapshot.$name, expected);
      assert.equal(h.field('name').props.currentValue, expected);
    } finally {
      pause = false;
      for (const release of waiting.splice(0)) release();
      h.api.dispose();
    }
  }
});

test('replacement during a pending Save cannot acknowledge the old generation', async () => {
  let pause = false, waiting = [];
  const h = await bridge(undefined, () => pause
    ? new Promise(resolve => waiting.push(resolve)) : Promise.resolve(null));
  try {
    pause = true;
    h.api.field(h.field('name').id, 'Unsaved old edit', 1, 1);
    const commit = h.api.commit ? h.api.commit(1, 1) : Promise.resolve();
    const outcome = commit.then(() => ({ saved: true }), error => ({ saved: false, error }));
    await settle();
    h.api.update({ ...h.input, generation: 2, updateSequence: 1, state: { $name: 'Restored' } });
    pause = false;
    for (const release of waiting.splice(0)) release(null);
    const result = await outcome;
    assert.equal(result.saved, false, 'Replacement must invalidate the save acknowledgement');
    assert.match(String(result.error), /replaced|generation/i);
    assert.equal(h.field('name').props.currentValue, 'Restored');
  } finally {
    for (const release of waiting.splice(0)) release(null);
    h.api.dispose();
  }
});

test('host rejection of an input snapshot cannot produce a successful Save', async () => {
  let rejecting = false;
  const h = await bridge(undefined, () => rejecting
    ? Promise.reject(new Error('Document state limit reached')) : Promise.resolve(null));
  try {
    rejecting = true;
    h.api.field(h.field('name').id, 'Cannot be persisted', 1, 1);
    const commit = h.api.commit ? h.api.commit(1, 1) : Promise.resolve();
    await assert.rejects(commit, /Document state limit reached/);
  } finally { h.api.dispose(); }
});

test('an immediate action sees the full field state only after its host acknowledgement', async () => {
  let pause = false, durable = {}, waiting = [], actions = [];
  const h = await bridge(() => {
    actions.push(structuredClone(durable));
    return Promise.resolve(null);
  }, body => {
    if (!pause) { durable = structuredClone(body.state); return Promise.resolve(null); }
    return new Promise(resolve => waiting.push(() => {
      durable = structuredClone(body.state); resolve(null);
    }));
  });
  try {
    const actionProgram = program.replace('root = Stack([nameField, otherField])',
      'root = Stack([nameField, otherField, Buttons([Button("Save content", @ToAssistant("Save content"))])])');
    h.api.update({ ...h.input, program: actionProgram, generation: 2, updateSequence: 1 });
    await settle();
    const button = nodes(h.messages.findLast(m => m.kind === 'tree').tree).find(n => n.typeName === 'Button');
    pause = true;
    h.api.field(h.field('name').id, 'Full value before action', 2, 1);
    h.api.action(button.id, 2);
    await settle();
    assert.equal(actions.length, 0, 'A host action must not observe an acknowledged prefix');
    pause = false;
    for (const release of waiting.splice(0)) release();
    await settle();
    assert.equal(actions.length, 1);
    assert.equal(actions[0].$name, 'Full value before action');
  } finally {
    pause = false;
    for (const release of waiting.splice(0)) release();
    h.api.dispose();
  }
});

const shareFormProgram = (value, rules) => `$answer = ${JSON.stringify(value)}
field = Input("answer", "Answer", "text", ${JSON.stringify(rules)}, $answer)
submit = Button("Submit", @ToAssistant("Use this answer"))
root = Form("response", Buttons([submit]), [FormControl("Answer", field)])`;
async function shareFormBridge(value, rules, onState) {
  const h = await bridge(undefined, onState);
  h.api.update({ ...h.input, program: shareFormProgram(value, rules),
    generation: 2, updateSequence: 1, state: {} });
  await settle();
  return h;
}

test('Share Done validates an untouched required Form after ACK and allows repair without reload', async () => {
  let pause = false, waiting = [];
  const h = await shareFormBridge('', { required: true }, () => pause
    ? new Promise(resolve => waiting.push(resolve)) : Promise.resolve(null));
  try {
    pause = true;
    let returned = false;
    const committing = h.api.commit(2, 0, true).then(value => { returned = true; return value; });
    await settle();
    assert.equal(returned, false, 'Form submission must await the original state ACK');
    assert.equal(h.field('answer').props.validationError, null, 'Rules run after the ACK');
    pause = false;
    for (const release of waiting.splice(0)) release(null);
    const rejected = await committing;
    await settle();
    assert.equal(rejected.formsValid, false, 'An untouched required field blocks Done');
    assert.equal(typeof h.field('answer').props.validationError, 'string');
    assert.equal(h.state().$answer, '');
    assert.equal(h.messages.filter(m => ['action', 'tool', 'error'].includes(m.kind)).length, 0);
    h.api.field(h.field('answer').id, 'דוד Cohen', 2, 1);
    await settle();
    const accepted = await h.api.commit(2, 1, true);
    await settle();
    assert.equal(accepted.formsValid, true);
    assert.equal(h.field('answer').props.validationError, null);
    assert.equal(h.state().$answer, 'דוד Cohen');
    assert.equal(h.messages.filter(m => ['action', 'tool', 'error'].includes(m.kind)).length, 0);
  } finally {
    for (const release of waiting.splice(0)) release(null);
    h.api.dispose();
  }
});

test('Share Done uses original min/max and length rules without changing value types', async t => {
  const cases = [
    { value: 1, rules: { min: 2, max: 4 }, valid: false },
    { value: 2, rules: { min: 2, max: 4 }, valid: true },
    { value: 4, rules: { min: 2, max: 4 }, valid: true },
    { value: 5, rules: { min: 2, max: 4 }, valid: false },
    { value: '1', rules: { min: 2, max: 4 }, valid: false },
    { value: '2', rules: { min: 2, max: 4 }, valid: true },
    { value: '4', rules: { min: 2, max: 4 }, valid: true },
    { value: '5', rules: { min: 2, max: 4 }, valid: false },
    { value: 'a', rules: { minLength: 2, maxLength: 4 }, valid: false },
    { value: 'ab', rules: { minLength: 2, maxLength: 4 }, valid: true },
    { value: 'abcd', rules: { minLength: 2, maxLength: 4 }, valid: true },
    { value: 'abcde', rules: { minLength: 2, maxLength: 4 }, valid: false },
  ];
  for (const item of cases) await t.test(`${typeof item.value} ${JSON.stringify(item.value)} ${JSON.stringify(item.rules)}`, async () => {
    const h = await shareFormBridge(item.value, item.rules);
    try {
      const result = await h.api.commit(2, 0, true);
      await settle();
      assert.equal(result.formsValid, item.valid);
      assert.deepEqual(h.state().$answer, item.value, 'Validation must not coerce the acknowledged result');
      assert.equal(h.field('answer').props.validationError === null, item.valid);
      assert.equal(h.messages.filter(m => ['action', 'tool', 'error'].includes(m.kind)).length, 0);
    } finally { h.api.dispose(); }
  });
});

test('ordinary commit remains ACK-only even when a Form declares required rules', async () => {
  const h = await shareFormBridge('', { required: true });
  try {
    assert.deepEqual(await h.api.commit(2, 0), { generation: 2, editSequence: 0 });
    await settle();
    assert.equal(h.field('answer').props.validationError, null);
    assert.equal(h.state().$answer, '');
  } finally { h.api.dispose(); }
});

test('Share Done validates each named Form without requiring or invoking a submit action', async () => {
  const h = await bridge();
  try {
    const program = `$one = "Ready"
$two = ""
first = Input("one", "First", "text", {required: true}, $one)
second = Input("two", "Second", "text", {required: true}, $two)
root = Stack([Form("first", Buttons([]), [FormControl("First", first)]), Form("second", Buttons([]), [FormControl("Second", second)])])`;
    h.api.update({ ...h.input, program, generation: 2, updateSequence: 1, state: {} });
    await settle();
    assert.equal(h.messages.filter(m => m.kind === 'error').length, 0, 'The program must be valid in the original catalog');
    assert.equal((await h.api.commit(2, 0, true)).formsValid, false);
    await settle();
    assert.equal(h.field('one').props.validationError, null);
    assert.equal(typeof h.field('two').props.validationError, 'string');
    h.api.field(h.field('two').id, 'Also ready', 2, 1);
    await settle();
    assert.equal((await h.api.commit(2, 1, true)).formsValid, true);
    assert.equal(h.messages.filter(m => ['action', 'tool', 'error'].includes(m.kind)).length, 0);
  } finally { h.api.dispose(); }
});

test('Share Done cannot validate a changed edit, replacement or disposed mount after a delayed ACK', async t => {
  for (const boundary of ['edit', 'replacement', 'dispose']) await t.test(boundary, async () => {
    let pause = false, waiting = [];
    const h = await shareFormBridge('Valid', { required: true }, () => pause
      ? new Promise(resolve => waiting.push(resolve)) : Promise.resolve(null));
    try {
      pause = true;
      const outcome = h.api.commit(2, 0, true).then(value => ({ value }), error => ({ error }));
      await settle();
      if (boundary === 'edit') h.api.field(h.field('answer').id, 'New edit', 2, 1);
      if (boundary === 'replacement') h.api.update({ ...h.input, program: shareFormProgram('', { required: true }),
        generation: 3, updateSequence: 1, state: {} });
      if (boundary === 'dispose') h.api.dispose();
      pause = false;
      for (const release of waiting.splice(0)) release(null);
      const result = await outcome;
      assert.ok(result.error, 'A stale ACK must never authorize submission');
      assert.match(String(result.error), /replaced|changed/i);
      if (boundary === 'replacement') {
        await settle();
        assert.equal(h.field('answer').props.currentValue, '');
        assert.equal(h.field('answer').props.validationError, null, 'Old validation cannot affect the replacement');
      }
      assert.equal(h.messages.filter(m => ['action', 'tool'].includes(m.kind)).length, 0);
    } finally {
      for (const release of waiting.splice(0)) release(null);
      h.api.dispose();
    }
  });
});

test('Share Done rejects a changed acknowledged state even with the same generation and edit sequence', async () => {
  let pause = false, waiting = [];
  const h = await shareFormBridge('Accepted draft', { required: true }, () => pause
    ? new Promise(resolve => waiting.push(resolve)) : Promise.resolve(null));
  try {
    pause = true;
    const outcome = h.api.commit(2, 0, true).then(value => ({ value }), error => ({ error }));
    await settle();
    h.api.update({ ...h.input, program: shareFormProgram('Accepted draft', { required: true }),
      generation: 2, updateSequence: 2, acknowledgedEditSequence: 0, state: { $answer: 'New host state' } });
    pause = false;
    for (const release of waiting.splice(0)) release(null);
    const result = await outcome;
    assert.ok(result.error, 'State equality is required in addition to the edit sequence');
    assert.match(String(result.error), /state changed/i);
    assert.equal(h.field('answer').props.currentValue, 'New host state');
  } finally {
    for (const release of waiting.splice(0)) release(null);
    h.api.dispose();
  }
});

test('Share Done leaves standalone fields unchanged and original local Set repair remains available', async () => {
  const h = await bridge();
  try {
    const program = `$answer = ""
$outside = ""
inside = Input("answer", "Answer", "text", {required: true}, $answer)
outside = Input("outside", "Outside", "text", {required: true}, $outside)
repair = Button("Repair", @Set($answer, "Fixed"))
root = Stack([outside, Form("response", Buttons([repair]), [FormControl("Answer", inside)])])`;
    h.api.update({ ...h.input, program, generation: 2, updateSequence: 1, state: {} });
    await settle();
    assert.equal((await h.api.commit(2, 0, true)).formsValid, false);
    await settle();
    assert.equal(h.field('outside').props.validationError, null);
    const repair = nodes(h.messages.findLast(m => m.kind === 'tree').tree).find(n => n.props?.label === 'Repair');
    h.api.action(repair.id, 2);
    await settle();
    assert.equal((await h.api.commit(2, 0, true)).formsValid, true);
    assert.equal(h.state().$answer, 'Fixed');
    assert.equal(h.state().$outside, '');
    assert.equal(h.messages.filter(m => ['action', 'tool', 'error'].includes(m.kind)).length, 0);
  } finally { h.api.dispose(); }
});
