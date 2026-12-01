import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { defineAction } from '@openuidev/lang-core';
import { openuiLibrary } from '@openuidev/react-ui';
import { z } from 'zod';
import { NativeRuntime } from './native-runtime.mjs';

const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];
const settle = () => new Promise(resolve => setImmediate(resolve));
async function settled() { await settle(); await settle(); }
function mount(program, options = {}) {
  const h = { tree: undefined, state: {}, calls: [], events: [], errors: [] };
  h.runtime = new NativeRuntime({
    library: openuiLibrary, policy: 'localPreview', allowsPreviewAction: true,
    toolProvider: { callTool: async (name, args) => { h.calls.push({ name, args }); return { title: 'Live result' }; } },
    onTree: tree => { h.tree = tree; },
    onState: state => { h.state = state; },
    onAction: event => { h.events.push(event); },
    onError: error => { h.errors.push(error); },
    ...options,
  });
  h.runtime.update(program, true, {});
  h.button = label => {
    const node = nodes(h.tree).find(node => node.typeName === 'Button' && node.props.label === label);
    assert.ok(node, 'The original parser must produce the requested button: ' + label);
    return node;
  };
  h.field = name => {
    const node = nodes(h.tree).find(node => node.props?.name === name);
    assert.ok(node, 'The original parser must produce the requested field: ' + name);
    return node;
  };
  return h;
}

const queryProgram = [
  '$value = "Original"',
  'result = Query("lookup", {value: $value}, {})',
  'field = Input("value", "Value", "text", null, $value)',
  'set = Button("Set", @Set($value, "Changed"))',
  'reset = Button("Reset", @Reset($value))',
  'root = Stack([field, Buttons([set, reset]), TextContent($value)])',
].join('\n');

test('preview never acquires Query data on initial render, field edits, Set, Reset or rehydration', async () => {
  const h = mount(queryProgram);
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    assert.equal(h.field('value').props.currentValue, 'Original');
    assert.deepEqual(h.calls, []);
    h.runtime.setField(h.field('value').id, 'Edited'); await settled();
    assert.equal(h.state.$value, 'Edited');
    assert.deepEqual(h.calls, []);
    await h.runtime.act(h.button('Set').id); await settled();
    assert.equal(h.state.$value, 'Changed');
    assert.deepEqual(h.calls, []);
    await h.runtime.act(h.button('Reset').id); await settled();
    assert.equal(h.state.$value, 'Original');
    h.runtime.update(queryProgram, true, { $value: 'Supplied snapshot' }); await settled();
    assert.equal(h.field('value').props.currentValue, 'Supplied snapshot');
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('live default still acquires the original Query and refreshes after a bound field edit', async () => {
  const h = mount(queryProgram, { policy: 'live' });
  try {
    await settled();
    assert.deepEqual(h.calls, [{ name: 'lookup', args: { value: 'Original' } }]);
    h.runtime.setField(h.field('value').id, 'Live edit'); await settled();
    assert.deepEqual(h.calls.at(-1), { name: 'lookup', args: { value: 'Live edit' } });
  } finally { h.runtime.dispose(); }
});

for (const [name, declaration, step, expectedType] of [
  ['OpenUrl', '', '@OpenUrl("https://example.invalid/preview")', 'open_url'],
  ['query Run', 'lookup = Query("lookup", {value: $value}, {})', '@Run(lookup)', 'run'],
  ['mutation Run', 'save = Mutation("save", {value: $value})', '@Run(save)', 'run'],
]) {
  test('preview rejects a composed Set + ' + name + ' before its first local step', async () => {
    const program = ['$value = "Original"', declaration,
      'root = Button("Mixed", Action([@Set($value, "Forbidden partial edit"), ' + step + ']))'].join('\n');
    const h = mount(program);
    try {
      await settled();
      assert.deepEqual(h.errors, []);
      const button = h.button('Mixed');
      assert.deepEqual(h.runtime.actions.get(button.id).action.steps.map(step => step.type), ['set', expectedType]);
      assert.equal(button.enabled, false);
      await h.runtime.act(button.id); await settled();
      assert.equal(h.state.$value, 'Original');
      assert.deepEqual(h.calls, []);
      assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('unknown upstream step diagnostics prevent an earlier Set even when the composer drops that step', async () => {
  const h = mount('$value = "Original"\nroot = Button("Unknown", Action([@Set($value, "Forbidden partial edit"), @NotRegistered("x")]))');
  try {
    assert.ok(h.errors.some(error => error.includes('NotRegistered')));
    assert.equal(h.button('Unknown').enabled, false);
    await h.runtime.act(h.button('Unknown').id); await settled();
    assert.equal(h.state.$value, 'Original');
    assert.deepEqual(h.events, []);
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

const customAction = defineAction({ name: 'OpenCalendar', description: 'Original extension action',
  params: z.object({ id: z.string() }) });
const customLibrary = openuiLibrary.extend({ actions: { add: [customAction] } });
test('an actual upstream custom action cannot execute or permit an earlier Set in preview', async () => {
  const h = mount('$value = "Original"\nroot = Button("Custom", Action([@Set($value, "Forbidden partial edit"), @OpenCalendar("event-id")]))',
    { library: customLibrary });
  try {
    assert.deepEqual(h.errors, []);
    const button = h.button('Custom');
    assert.deepEqual(h.runtime.actions.get(button.id).action.steps.map(step => step.type), ['set', 'custom_action']);
    assert.equal(button.enabled, false);
    await h.runtime.act(button.id); await settled();
    assert.equal(h.state.$value, 'Original');
    assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('live keeps the original custom action, URL action and composed local mutation behavior', async () => {
  const h = mount('$value = "Original"\nroot = Button("Live", Action([@Set($value, "Changed"), @OpenCalendar("event-id"), @OpenUrl("https://example.invalid/live")]))',
    { library: customLibrary, policy: 'live' });
  try {
    assert.deepEqual(h.errors, []);
    assert.equal(h.button('Live').enabled, true);
    await h.runtime.act(h.button('Live').id); await settled();
    assert.equal(h.state.$value, 'Changed');
    assert.deepEqual(h.events.map(event => event.type), ['OpenCalendar', 'open_url']);
    assert.deepEqual(h.events[0].params, { id: 'event-id' });
    assert.equal(h.events[1].params.url, 'https://example.invalid/live');
  } finally { h.runtime.dispose(); }
});

test('preview denies explicit null, unknown legacy action and empty evaluated plan while retaining omitted-action semantics', async () => {
  for (const expression of ['null', '{type:"unregistered",params:{}}', 'Action([])', '@NotRegistered("x")']) {
    const h = mount('root = Button("Blocked", ' + expression + ')');
    try {
      assert.equal(h.button('Blocked').enabled, false, expression);
      await h.runtime.act(h.button('Blocked').id);
      assert.deepEqual(h.events, [], expression);
    } finally { h.runtime.dispose(); }
  }
  const h = mount('root = Button("Original implicit prompt")');
  try {
    assert.equal(h.button('Original implicit prompt').enabled, true);
    await h.runtime.act(h.button('Original implicit prompt').id);
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'Original implicit prompt');
  } finally { h.runtime.dispose(); }
});

test('no preview callback disables explicit and implicit prompts but leaves native fields and Set/Reset usable', async () => {
  const h = mount(queryProgram.replace('TextContent($value)',
    'Button("Continue", @ToAssistant("Local prompt")), Button("Implicit")'), { allowsPreviewAction: false });
  try {
    assert.deepEqual(h.errors, []);
    assert.equal(h.field('value').enabled, true);
    assert.equal(h.button('Set').enabled, true);
    assert.equal(h.button('Reset').enabled, true);
    assert.equal(h.button('Continue').enabled, false);
    assert.equal(h.button('Implicit').enabled, false);
    await h.runtime.act(h.button('Continue').id);
    await h.runtime.act(h.button('Implicit').id);
    assert.deepEqual(h.events, []);
    await h.runtime.act(h.button('Set').id); await settled();
    assert.equal(h.state.$value, 'Changed');
  } finally { h.runtime.dispose(); }
});

test('preview keeps original form validation and one canonical ToAssistant event with message, context and latest state', async () => {
  const program = [
    '$name = ""',
    'nameField = Input("traveler", "Name", "text", {required:true}, $name)',
    'submit = Button("Continue", @ToAssistant("Use this name", {source:"home"}))',
    'root = Form("trip", Buttons([submit]), [FormControl("Name", nameField)])',
  ].join('\n');
  const h = mount(program);
  try {
    assert.deepEqual(h.errors, []);
    await h.runtime.act(h.button('Continue').id); await settled();
    assert.equal(h.events.length, 0);
    assert.ok(h.field('traveler').props.validationError);
    h.runtime.setField(h.field('traveler').id, 'מרים / Miriam'); await settled();
    assert.equal(h.field('traveler').props.validationError, null);
    await h.runtime.act(h.button('Continue').id);
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'Use this name');
    assert.deepEqual(h.events[0].params.context, { source: 'home' });
    assert.equal(h.events[0].formName, 'trip');
    assert.equal(h.events[0].formState.$name, 'מרים / Miriam');
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('original ListItem metadata disables only external actions in a shared native collection', async () => {
  const h = mount('open = ListItem("Open", "URL", null, "Open", @OpenUrl("https://example.invalid"))\nlocal = ListItem("Local", "Draft", null, "Use", @ToAssistant("Local draft"))\nroot = ListBlock([open, local])');
  try {
    assert.deepEqual(h.errors, []);
    const items = nodes(h.tree).filter(node => node.typeName === 'ListItem');
    assert.equal(items.length, 2);
    assert.equal(items[0].enabled, false);
    assert.equal(items[1].enabled, true);
    await h.runtime.act(items[0].id);
    await h.runtime.act(items[1].id);
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].humanFriendlyMessage, 'Local draft');
  } finally { h.runtime.dispose(); }
});

// Match the original native-input-order test seam: the actual shipping bridge,
// catalogs and interpreter run unchanged; only its WK endpoint and DOM shell are
// test doubles. These are Node results, never native WK/UI acceptance.
const dir = dirname(fileURLToPath(import.meta.url));
const generated = resolve(dir, '.native-preview-' + process.pid + '.generated.mjs');
const bundled = await build({ entryPoints: [resolve(dir, 'bridge.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
  plugins: [{ name: 'preview-test-css', setup(builder) {
    builder.onResolve({ filter: /\.css$/ }, args => ({ path: args.path, namespace: 'preview-test-css' }));
    builder.onLoad({ filter: /.*/, namespace: 'preview-test-css' }, () => ({ contents: '', loader: 'js' }));
  } }],
});
await writeFile(generated, bundled.outputFiles[0].contents);
after(() => unlink(generated));
let instance = 0;
async function bridge(program, options = {}, onMessage) {
  const messages = [];
  globalThis.window = { webkit: { messageHandlers: { hanlinOpenUI: { postMessage(body) {
    messages.push(structuredClone(body));
    return onMessage?.(body) ?? Promise.resolve(null);
  } } } } };
  globalThis.document = { compatMode: 'CSS1Compat',
    getElementById: () => ({ getBoundingClientRect: () => ({ height: 1 }) }) };
  globalThis.ResizeObserver = class { observe() {} };
  await import(pathToFileURL(generated).href + '?instance=' + ++instance);
  const api = window.hanlinOpenUI;
  const input = { program, complete: true, target: 'swiftui', state: {},
    catalogID: 'openui.original@1', generation: 1, updateSequence: 1, acknowledgedEditSequence: 0,
    policy: 'localPreview', allowsPreviewAction: true, ...options };
  api.update(input); await settled();
  return { api, input, messages,
    tree: () => messages.findLast(message => message.kind === 'tree')?.tree };
}

test('shipping bridge transmits preview policy to original runtime and suppresses tools and URL actions', async () => {
  const h = await bridge(queryProgram.replace('TextContent($value)', 'Button("Open", @OpenUrl("https://example.invalid"))'));
  try {
    const open = nodes(h.tree()).find(node => node.props?.label === 'Open');
    assert.equal(open.enabled, false);
    h.api.action(open.id, 1); await settled();
    assert.equal(h.messages.some(message => message.kind === 'tool' || message.kind === 'action'), false);
    const set = nodes(h.tree()).find(node => node.props?.label === 'Set');
    h.api.action(set.id, 1); await settled();
    assert.equal(h.messages.findLast(message => message.kind === 'state').state.$value, 'Changed');
    assert.equal(h.messages.some(message => message.kind === 'tool' || message.kind === 'action'), false);
  } finally { h.api.dispose(); }
});

test('policy replacement retires a live pending action before its state acknowledgement can reach the host', async () => {
  let paused = false;
  const waiting = [];
  const h = await bridge('root = Button("Continue", @ToAssistant("Old live prompt"))', { policy: 'live' },
    body => body.kind === 'state' && paused
      ? new Promise(resolve => waiting.push(resolve)) : Promise.resolve(null));
  try {
    paused = true;
    h.api.action(nodes(h.tree()).find(node => node.typeName === 'Button').id, 1); await settled();
    assert.ok(waiting.length > 0);
    assert.equal(h.messages.some(message => message.kind === 'action'), false);
    paused = false;
    h.api.update({ ...h.input, policy: 'localPreview', generation: 2, updateSequence: 1 });
    await settled();
    for (const release of waiting.splice(0)) release(null);
    await settled();
    assert.equal(h.messages.some(message => message.kind === 'action'), false);
    const button = nodes(h.tree()).find(node => node.typeName === 'Button');
    h.api.action(button.id, 1); await settled();
    assert.equal(h.messages.some(message => message.kind === 'action'), false);
    h.api.action(button.id, 2); await settled();
    const events = h.messages.filter(message => message.kind === 'action');
    assert.equal(events.length, 1);
    assert.equal(events[0].generation, 2);
  } finally {
    for (const release of waiting.splice(0)) release(null);
    h.api.dispose();
  }
});

test('callback availability rebuilds native controls and cannot fall back to a production action', async () => {
  const h = await bridge('root = Button("Continue", @ToAssistant("Local prompt"))', { allowsPreviewAction: false });
  try {
    assert.equal(nodes(h.tree()).find(node => node.typeName === 'Button').enabled, false);
    h.api.action('root/root', 1); await settled();
    assert.equal(h.messages.some(message => message.kind === 'action'), false);
    h.api.update({ ...h.input, allowsPreviewAction: true, generation: 2, updateSequence: 1 }); await settled();
    assert.equal(nodes(h.tree()).find(node => node.typeName === 'Button').enabled, true);
    h.api.action('root/root', 2); await settled();
    assert.equal(h.messages.filter(message => message.kind === 'action').length, 1);
  } finally { h.api.dispose(); }
});

test('strict preview rejects React and an unknown trusted policy before mounting either renderer', async () => {
  for (const options of [{ target: 'react' }, { policy: 'unrecognized' }]) {
    const h = await bridge('root = Button("Effect", @ToAssistant("Must not run"))', options);
    try {
      assert.equal(h.tree(), undefined);
      assert.equal(h.messages.some(message => message.kind === 'tool' || message.kind === 'action'), false);
      assert.ok(h.messages.some(message => message.kind === 'error'));
    } finally { h.api.dispose(); }
  }
});


// Exact OpenUI source from HanlinAgentHomePreviewUITests.swift at eeb4036d.
// Only its declared UUID-derived marker is substituted, as in the original test.
test('frozen Home editor fixture keeps its real native input and canonical local draft action', async () => {
  const source = [
    '$previewValue = "3"',
    'field = Input("homePreviewValue", "Preview value", "text", null, $previewValue)',
    'draft = Button("Use preview draft", @ToAssistant("HOME_PREVIEW_LOCAL_ONLY_ABCDEF12"))',
    'external = Button("Open preview source", @OpenUrl("https://example.com/hanlin-home-preview"))',
    'root = Stack([TextContent("Value: " + $previewValue), field, Buttons([draft, external]), TextContent("[Preview source](https://example.com/hanlin-home-preview)")])',
  ].join('\n');
  const h = mount(source);
  try {
    assert.deepEqual(h.errors, []);
    assert.equal(h.field('homePreviewValue').props.currentValue, '3');
    h.runtime.setField(h.field('homePreviewValue').id, '7'); await settled();
    assert.equal(h.state.$previewValue, '7');
    assert.equal(h.button('Use preview draft').enabled, true);
    assert.equal(h.button('Open preview source').enabled, false);
    await h.runtime.act(h.button('Use preview draft').id);
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.equal(h.events[0].humanFriendlyMessage, 'HOME_PREVIEW_LOCAL_ONLY_ABCDEF12');
    assert.equal(h.events[0].formState.$previewValue, '7');
    h.runtime.setField(h.field('homePreviewValue').id, '8'); await settled();
    await h.runtime.act(h.button('Open preview source').id);
    assert.equal(h.state.$previewValue, '8');
    assert.equal(h.events.length, 1);
    assert.deepEqual(h.calls, []);
    assert.equal(nodes(h.tree).find(node => node.props?.text?.startsWith('[Preview source]')).props.text,
      '[Preview source](https://example.com/hanlin-home-preview)');
  } finally { h.runtime.dispose(); }
});

test('retiring the original runtime stops a composed action after an already-started live callback returns', async () => {
  let release;
  const events = [];
  const h = mount('$value = "Original"\nroot = Button("Live", Action([@ToAssistant("Started live"), @Set($value, "Too late"), @OpenUrl("https://example.invalid/late")]))',
    { policy: 'live', onAction: event => {
      events.push(event);
      return new Promise(resolve => { release = resolve; });
    } });
  const pending = h.runtime.act(h.button('Live').id);
  try {
    await settled();
    assert.equal(events.length, 1);
    assert.equal(typeof release, 'function');
    h.runtime.dispose();
    release(null); await pending; await settled();
    assert.equal(events.length, 1);
    assert.equal(h.state.$value, 'Original');
  } finally {
    release?.(null);
    h.runtime.dispose();
  }
});
