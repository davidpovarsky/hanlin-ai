import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// These are actual original evaluator/action checks, not a gesture simulator.
// SwiftUI hold completion, early cancellation and animation need native input.
const output = new URL('./.motion-hold-confirm-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionHoldConfirmProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-hold-confirm-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionHoldConfirmProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, allowsPreviewAction = false, policy = 'localPreview', state = {} } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy, allowsPreviewAction,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, label) => nodes(h.tree).find(node => node.typeName === type &&
    (label === undefined || node.props.label === label));
  return h;
}

const words = locale => locale === 'he'
  ? { label: 'אישור סיום לימוד', hint: 'החזיקו לאישור; הפעלה נגישה מאשרת מיד' }
  : { label: 'Confirm learning', hint: 'Hold to confirm; accessible activation confirms immediately' };
const hold = (label, hint, action) => 'MotionHoldConfirm(' +
  [JSON.stringify(label), JSON.stringify(hint), ...(action === undefined ? [] : [action])].join(',') + ')';
const localProgram = locale => {
  const w = words(locale);
  return [
    '$confirmed = false',
    '$note = "keep"',
    'hold = ' + hold(w.label, w.hint, '@Set($confirmed,true)'),
    'readback = MotionCheck($confirmed,"Current confirmation")',
    'reset = Button("Reset",@Reset($confirmed))',
    'root = Stack([hold,readback,reset])',
  ].join('\n');
};

for (const locale of ['en', 'he']) {
  test('hold action, Reset and hydration use the original owner with localized labels: ' + locale, async () => {
    const program = localProgram(locale), h = mount(program), w = words(locale);
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      const control = h.find('MotionHoldConfirm');
      assert.ok(control); assert.equal(control.enabled, true);
      assert.equal(control.props.label, w.label); assert.equal(control.props.hint, w.hint);
      assert.equal(control.props.hasAction, true);
      assert.equal(h.runtime.store.getSnapshot().$confirmed, false);
      await h.runtime.act(control.id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$confirmed, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      const saved = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(h.find('Button').id); await settle();
      assert.equal(h.runtime.store.getSnapshot().$confirmed, false);
      assert.equal(h.find('MotionCheck').props.checked, false);
      h.runtime.update(program, true, saved); await settle();
      assert.equal(h.runtime.store.getSnapshot().$confirmed, true);
      assert.equal(h.find('MotionCheck').props.checked, true);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('each explicit hold action dispatches one current snapshot and live action replacement uses the current route', async () => {
  const w = words('en');
  const program = message => [
    '$note = ""',
    'field = Input("note","Study note","text",null,$note)',
    'first = ' + hold('First confirmation', w.hint, '@ToAssistant(' + JSON.stringify(message) + ')'),
    'second = ' + hold('Second confirmation', w.hint, '@ToAssistant("Second route")'),
    'root = Stack([field,first,second])',
  ].join('\n');
  const h = mount(program('First route'), { allowsPreviewAction: true });
  try {
    await settle();
    const note = 'Learn together — לימוד משותף';
    h.runtime.setField(h.find('Input').id, note); await settle();
    await h.runtime.act(h.find('MotionHoldConfirm', 'First confirmation').id); await settle();
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'First route');
    assert.equal(h.events[0].formState.$note, note);
    await settle(); assert.equal(h.events.length, 1);
    await h.runtime.act(h.find('MotionHoldConfirm', 'Second confirmation').id); await settle();
    assert.equal(h.events.length, 2); assert.equal(h.events[1].humanFriendlyMessage, 'Second route');
    h.runtime.update(program('Updated route'), true, h.runtime.store.getSnapshot()); await settle();
    await h.runtime.act(h.find('MotionHoldConfirm', 'First confirmation').id); await settle();
    assert.equal(h.events.length, 3);
    assert.equal(h.events[2].humanFriendlyMessage, 'Updated route');
    assert.equal(h.events[2].formState.$note, note);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('streaming and unapproved host actions cannot confirm or change shared state', async () => {
  const streaming = mount(localProgram('he'), { complete: false });
  try {
    await settle();
    const control = streaming.find('MotionHoldConfirm');
    assert.ok(control); assert.equal(control.enabled, false);
    await streaming.runtime.act(control.id); await settle();
    assert.equal(streaming.runtime.store.getSnapshot().$confirmed, false);
    assert.equal(streaming.find('MotionCheck').props.checked, false);
    assert.deepEqual(streaming.calls, []); assert.deepEqual(streaming.events, []);
  } finally { streaming.runtime.dispose(); }
  for (const action of ['@ToAssistant("Send this note")', '@OpenUrl("https://example.invalid")']) {
    const w = words('en'), h = mount('hold = ' + hold(w.label, w.hint, action) + '\nroot = Stack([hold])');
    try {
      await settle(); assert.deepEqual(h.errors, []);
      const control = h.find('MotionHoldConfirm');
      assert.ok(control); assert.equal(control.enabled, false);
      const before = structuredClone(h.runtime.store.getSnapshot());
      await h.runtime.act(control.id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot(), before);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  }
});

test('a missing or null hold action never becomes an implicit continuation in preview or live policy', async () => {
  const w = words('en');
  for (const policy of ['localPreview', 'live']) {
    for (const action of [undefined, 'null']) {
      const h = mount('hold = ' + hold(w.label, w.hint, action) + '\nroot = Stack([hold])',
        { allowsPreviewAction: true, policy });
      try {
        await settle();
        const control = h.find('MotionHoldConfirm');
        // A parser rejection is also a refusal; if it projects, it has no
        // admitted action and the adapter's original callback remains disabled.
        if (control) {
          assert.notEqual(control.props.hasAction, true);
          await h.runtime.act(control.id); await settle();
        }
        assert.deepEqual(h.events, []); assert.deepEqual(h.calls, []);
      } finally { h.runtime.dispose(); }
    }
  }
});

test('MotionHoldConfirm production schema rejects missing and oversized localized label or hint', () => {
  const labels = motionHoldConfirmProps.pick({ label: true, hint: true });
  const valid = words('he');
  assert.equal(labels.safeParse(valid).success, true);
  for (const invalid of [
    { ...valid, label: undefined }, { ...valid, label: '' }, { ...valid, label: 'l'.repeat(161) },
    { ...valid, hint: undefined }, { ...valid, hint: '' }, { ...valid, hint: 'h'.repeat(161) },
    { ...valid, label: 7 }, { ...valid, hint: false },
  ]) assert.equal(labels.safeParse(invalid).success, false);
});
