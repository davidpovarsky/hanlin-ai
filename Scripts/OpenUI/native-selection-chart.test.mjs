import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { readFile, writeFile, unlink } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { openuiLibrary } from '@openuidev/react-ui';
import { NativeRuntime } from './native-runtime.mjs';

// The pinned helpers are a semantic oracle, not a production private import.
// These tests execute their real implementation. React effect settlement still
// requires the actual mounted React/WK test; this is not a DOM substitute.
const dir = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const uiDist = dirname(require.resolve('@openuidev/react-ui'));
const { normalizeSelection, getStoredDefaultValue, toggleSelection } =
  await import(pathToFileURL(resolve(uiDist, 'genui-lib/selectionFieldUtils.js')).href);
const generated = resolve(dir, `.native-selection-chart-${process.pid}.generated.mjs`);
const catalogModule = resolve(dir, `.native-selection-catalog-${process.pid}.generated.mjs`);
const bundle = await build({ entryPoints: [resolve(dir, 'bridge.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
  plugins: [{ name: 'native-selection-test-css', setup(builder) {
    builder.onResolve({ filter: /\.css$/ }, args => ({ path: args.path, namespace: 'native-selection-test-css' }));
    builder.onLoad({ filter: /.*/, namespace: 'native-selection-test-css' }, () => ({ contents: '', loader: 'js' }));
  } }],
});
const catalog = await build({ entryPoints: [resolve(dir, 'catalogs.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic' });
await writeFile(generated, bundle.outputFiles[0].contents);
await writeFile(catalogModule, catalog.outputFiles[0].contents);
after(async () => { await unlink(generated); await unlink(catalogModule); });
const { nativeComponentNames, torahLibrary } = await import(pathToFileURL(catalogModule).href);
const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];
const settle = () => new Promise(resolve => setImmediate(resolve));
async function settled() { await settle(); await settle(); }

const selectionProgram = `red = ChipItem("red", "אדום")
blue = ChipItem("blue", "Blue")
locked = ChipItem("locked", "Locked", null, true)
choices = Chips("choices", "multiple", [red, blue, locked], {required: true}, "red")
first = OptionCard("a", "**First**", "Original subtitle")
second = OptionCard("b", "Second")
cards = OptionCards("cards", "single", [first, second], {required: true}, ["a", "b"])
save = Button("Use selection", @ToAssistant("Selection submitted"))
root = Form("selection", Buttons([save]), [FormControl("Choices", choices), FormControl("Cards", cards)])`;
const chartsProgram = `radar = RadarChart(["תורה", "History", "Science"], [Series("First", [4, 2, 0]), Series("Second", [1, 3, 2])])
radial = RadialChart(["One", "Two", "Zero"], [25, 50, 0])
root = Stack([radar, radial])`;

function mount(program, { state = {}, complete = true, ...options } = {}) {
  const h = { tree: undefined, states: [], events: [], calls: [], errors: [] };
  h.runtime = new NativeRuntime({
    library: openuiLibrary, policy: 'localPreview', allowsPreviewAction: true,
    toolProvider: { callTool: async (name, args) => { h.calls.push({ name, args }); return {}; } },
    onTree: tree => { h.tree = tree; },
    onState: (next, previous) => { h.states.push({ next, previous }); },
    onAction: event => { h.events.push(event); },
    onError: error => { h.errors.push(error); },
    ...options,
  });
  h.runtime.update(program, complete, state);
  h.field = name => {
    const found = nodes(h.tree).find(n => n.props?.name === name);
    assert.ok(found, 'The actual original parser must produce field ' + name);
    return found;
  };
  h.button = label => {
    const found = nodes(h.tree).find(n => n.typeName === 'Button' && n.props.label === label);
    assert.ok(found, 'The actual original parser must produce button ' + label);
    return found;
  };
  return h;
}

test('the original catalog already declares all six names and native advertisement is exact', () => {
  const additions = ['Chips', 'ChipItem', 'OptionCards', 'OptionCard', 'RadarChart', 'RadialChart'];
  for (const name of additions) {
    assert.ok(openuiLibrary.components[name]);
    assert.ok(torahLibrary.components[name]);
    assert.ok(nativeComponentNames.includes(name), name + ' must be actually advertised natively');
  }
  assert.equal(new Set(nativeComponentNames).size, nativeComponentNames.length);
  assert.equal(nativeComponentNames.includes('Icon'), false, 'Do not advertise unimplemented Lucide mapping');
});

test('the original helper oracle distinguishes null, empty, scalar and array defaults', () => {
  assert.deepEqual(normalizeSelection('single', '', 'a'), []);
  assert.deepEqual(normalizeSelection('single', null, ['a', 'b']), ['a']);
  assert.deepEqual(normalizeSelection('single', ['b', 'a'], 'a'), ['b']);
  assert.deepEqual(normalizeSelection('multiple', [], ['a']), []);
  assert.deepEqual(normalizeSelection('multiple', 'b', ['a']), ['b']);
  assert.deepEqual(normalizeSelection('multiple', [null, 'a', '', 3], ['b']), ['a', '']);
  assert.equal(getStoredDefaultValue('single', ['a', 'b']), 'a');
  assert.deepEqual(getStoredDefaultValue('multiple', 'a'), ['a']);
  assert.equal(getStoredDefaultValue('single', ''), undefined);
  assert.deepEqual(toggleSelection('single', ['a'], 'a'), []);
  assert.deepEqual(toggleSelection('multiple', ['a', 'b'], 'a'), ['b']);
  // The original effect re-applies an existing default when a single toggle
  // stores undefined. This proves the helper values, not mounted React effects.
  const cleared = toggleSelection('single', ['a'], 'a')[0];
  assert.equal(cleared, undefined);
  assert.equal(getStoredDefaultValue('single', 'a'), 'a');
  assert.deepEqual(normalizeSelection('single', cleared, 'a'), ['a']);
});

test('untouched selection defaults hydrate the original form store without a persistence or Host callback', async () => {
  const h = mount(selectionProgram);
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    assert.deepEqual(h.runtime.lastState.selection, {
      choices: { value: ['red'], componentType: 'Chips' },
      cards: { value: 'a', componentType: 'OptionCards' },
    });
    assert.deepEqual(h.states, [], 'Default hydration must not request persistence');
    h.runtime.update(selectionProgram, true, {}); await settled();
    assert.deepEqual(h.states, [], 'A source re-render must not announce unchanged local defaults');
    assert.deepEqual(h.events, []);
    assert.deepEqual(h.calls, []);
    await h.runtime.act(h.button('Use selection').id); await settled();
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].type, 'continue_conversation');
    assert.deepEqual(h.events[0].formState.selection, h.runtime.lastState.selection);
    assert.deepEqual(h.states, []);
  } finally { h.runtime.dispose(); }
});


test('a real changed declaration still emits original state when local selection defaults exist', async () => {
  const form = selectionProgram.replace('root = Form(', 'form = Form(');
  const program = '$count = 1\n' + form + '\nroot = Stack([form, TextContent("Count " + $count)])';
  const h = mount(program);
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    assert.equal(h.states.length, 1);
    assert.equal(h.runtime.lastState.$count, 1);
    h.runtime.update(program.replace('$count = 1', '$count = 2'), true, {}); await settled();
    assert.equal(h.states.length, 2);
    assert.equal(h.states[1].next.$count, 2);
    assert.deepEqual(h.runtime.lastState.selection.choices.value, ['red']);
  } finally { h.runtime.dispose(); }
});

test('streaming leaves defaults unhydrated and controls disabled until the actual final program', async () => {
  const h = mount(selectionProgram, { complete: false });
  try {
    await settled();
    assert.equal(h.runtime.lastState.selection, undefined);
    assert.equal(h.field('choices').enabled, false);
    h.runtime.setField(h.field('choices').id, ['blue']); await settled();
    assert.equal(h.runtime.lastState.selection, undefined);
    const final = selectionProgram.replace('{required: true}, "red")', '{required: true}, "blue")');
    h.runtime.update(final, true, {}); await settled();
    assert.deepEqual(h.errors, []);
    assert.deepEqual(h.runtime.lastState.selection.choices.value, ['blue']);
    assert.equal(h.field('choices').enabled, true);
    assert.deepEqual(h.states, []);
    assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('original form namespaces, existing selections and scalar/array wrappers remain intact', async () => {
  const state = { selection: {
    choices: { value: ['blue'], componentType: 'Chips' },
    cards: { value: 'b', componentType: 'OptionCards' },
    sibling: { value: 'Preserve', componentType: 'Input' },
  } };
  const program = selectionProgram.replace('root = Form(', 'primary = Form(') +
    '\nsecondary = Form("other", Buttons([Button("Other")]), [FormControl("Other choices", Chips("choices", "multiple", [red, blue], null, ["red"]))])' +
    '\nroot = Stack([primary, secondary])';
  const h = mount(program, { state });
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    assert.deepEqual(h.runtime.lastState.selection, state.selection);
    assert.deepEqual(h.runtime.lastState.other.choices, { value: ['red'], componentType: 'Chips' });
    const choices = nodes(h.tree).filter(n => n.typeName === 'Chips');
    h.runtime.setField(choices[0].id, ['red', 'blue']);
    h.runtime.setField(h.field('cards').id, 'a');
    await settled();
    assert.deepEqual(h.runtime.lastState.selection.choices.value, ['red', 'blue']);
    assert.equal(h.runtime.lastState.selection.cards.value, 'a');
    assert.equal(h.runtime.lastState.selection.sibling.value, 'Preserve');
    assert.deepEqual(h.runtime.lastState.other.choices.value, ['red']);
    assert.equal(h.runtime.lastState.selection.cards.componentType, 'OptionCards');
  } finally { h.runtime.dispose(); }
});

test('explicit null is distinct from missing default hydration and required empty selection uses original validators', async () => {
  const state = { selection: {
    choices: { value: null, componentType: 'Chips' },
    cards: { value: '', componentType: 'OptionCards' },
  } };
  const h = mount(selectionProgram, { state });
  try {
    await settled();
    assert.deepEqual(h.runtime.lastState.selection, state.selection);
    assert.deepEqual(h.states, []);
    h.runtime.setField(h.field('choices').id, []); await settled();
    await h.runtime.act(h.button('Use selection').id); await settled();
    assert.equal(h.events.length, 0);
    assert.ok(h.field('choices').props.validationError);
    assert.ok(h.field('cards').props.validationError);
    h.runtime.setField(h.field('choices').id, ['blue']);
    h.runtime.setField(h.field('cards').id, 'b'); await settled();
    await h.runtime.act(h.button('Use selection').id); await settled();
    assert.equal(h.events.length, 1);
    assert.equal(h.field('choices').props.validationError, null);
    assert.equal(h.field('cards').props.validationError, null);
  } finally { h.runtime.dispose(); }
});

test('single clear re-applies its source default locally while a field without a default stays empty', async () => {
  const h = mount(selectionProgram);
  try {
    await settled();
    h.runtime.setField(h.field('cards').id, null); await settled();
    assert.equal(h.runtime.lastState.selection.cards.value,
      getStoredDefaultValue('single', ['a', 'b']));
    assert.equal(h.field('cards').props.currentValue, 'a');
    assert.equal(h.states.length, 1, 'The clear is a user edit; hydration adds no second save callback');
    assert.deepEqual(h.events, []);
    const withoutDefault = selectionProgram.replace(', {required: true}, ["a", "b"])', ', {required: true})');
    const other = mount(withoutDefault);
    try {
      await settled();
      other.runtime.setField(other.field('cards').id, 'b'); await settled();
      other.runtime.setField(other.field('cards').id, null); await settled();
      assert.equal(other.runtime.lastState.selection.cards.value, undefined);
      assert.equal(other.field('cards').props.currentValue, null);
      await other.runtime.act(other.button('Use selection').id); await settled();
      assert.equal(other.events.length, 0);
    } finally { other.runtime.dispose(); }
  } finally { h.runtime.dispose(); }
});

test('partial and completed original chart evaluation preserves supplied labels, series and zero values', async () => {
  const h = mount(chartsProgram, { complete: false });
  try {
    await settled();
    h.runtime.update(chartsProgram, true, {}); await settled();
    assert.deepEqual(h.errors, []);
    const radar = nodes(h.tree).find(n => n.typeName === 'RadarChart');
    const radial = nodes(h.tree).find(n => n.typeName === 'RadialChart');
    assert.deepEqual(radar.props.labels, ['תורה', 'History', 'Science']);
    assert.deepEqual(radar.props.series.map(s => [s.props.category, s.props.values]),
      [['First', [4, 2, 0]], ['Second', [1, 3, 2]]]);
    assert.deepEqual(radial.props.labels, ['One', 'Two', 'Zero']);
    assert.deepEqual(radial.props.values, [25, 50, 0]);
    assert.deepEqual(h.runtime.lastState, {});
    assert.deepEqual(h.events, []);
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

let instance = 0;
async function bridge(program, options = {}) {
  const messages = [];
  globalThis.window = { webkit: { messageHandlers: { hanlinOpenUI: { postMessage(body) {
    messages.push(structuredClone(body)); return Promise.resolve(null);
  } } } } };
  globalThis.document = { compatMode: 'CSS1Compat', getElementById: () => ({ getBoundingClientRect: () => ({ height: 1 }) }) };
  globalThis.ResizeObserver = class { observe() {} };
  await import(`${pathToFileURL(generated).href}?instance=${++instance}`);
  const api = window.hanlinOpenUI;
  const input = { program, complete: true, target: 'swiftui', state: {}, policy: 'localPreview',
    allowsPreviewAction: true, catalogID: 'openui.original@1', generation: 1,
    updateSequence: 1, acknowledgedEditSequence: 0, ...options };
  api.update(input); await settled();
  const field = name => nodes(messages.findLast(m => m.kind === 'tree')?.tree).find(n => n.props?.name === name);
  const button = label => nodes(messages.findLast(m => m.kind === 'tree')?.tree)
    .find(n => n.typeName === 'Button' && n.props.label === label);
  const state = () => messages.findLast(m => m.kind === 'state')?.state;
  return { api, input, field, button, state, messages };
}

test('shipping bridge preserves delayed native selection echoes and rejects an old generation command', async () => {
  const h = await bridge(selectionProgram);
  try {
    const id = h.field('choices').id;
    h.api.field(id, ['blue'], 1, 1); await settled();
    const older = structuredClone(h.state());
    h.api.field(id, ['red', 'blue'], 1, 2); await settled();
    h.api.update({ ...h.input, state: older, updateSequence: 2, acknowledgedEditSequence: 1 });
    await settled();
    assert.deepEqual(h.field('choices').props.currentValue, ['red', 'blue']);
    assert.deepEqual(h.state().selection.choices.value, ['red', 'blue']);
    h.api.update({ ...h.input, generation: 2, state: {
      selection: { choices: { value: ['red'], componentType: 'Chips' },
        cards: { value: 'b', componentType: 'OptionCards' } },
    } });
    await settled();
    h.api.field(id, ['locked'], 1, 3); await settled();
    assert.deepEqual(h.field('choices').props.currentValue, ['red']);
    assert.equal(h.field('cards').props.currentValue, 'b');
    assert.equal(h.messages.filter(m => m.kind === 'error').length, 0);
  } finally { h.api.dispose(); }
});

test('shipping bridge sends actual hydrated defaults only with the explicit canonical action', async () => {
  const h = await bridge(selectionProgram);
  try {
    assert.equal(h.messages.filter(m => m.kind === 'state').length, 0);
    assert.equal(h.messages.filter(m => m.kind === 'action').length, 0);
    await h.api.action(h.button('Use selection').id, 1); await settled();
    const actions = h.messages.filter(m => m.kind === 'action');
    assert.equal(actions.length, 1);
    assert.equal(actions[0].event.type, 'continue_conversation');
    assert.deepEqual(actions[0].event.formState.selection, {
      choices: { value: ['red'], componentType: 'Chips' },
      cards: { value: 'a', componentType: 'OptionCards' },
    });
    assert.equal(h.messages.filter(m => m.kind === 'tool').length, 0);
  } finally { h.api.dispose(); }
});

test('new selection children stay on the original preview policy and image node path', async () => {
  const program = `photo = Image("Supplied option", "https://example.invalid/option.png")
card = OptionCard("photo", "[Local title](https://example.invalid/link)", null, photo)
field = OptionCards("imageChoice", "single", [card])
blocked = Button("Blocked", @OpenUrl("https://example.invalid"))
root = Stack([field, blocked])`;
  const h = await bridge(program);
  try {
    assert.equal(h.field('imageChoice').typeName, 'OptionCards');
    const image = nodes(h.messages.findLast(m => m.kind === 'tree').tree).find(n => n.typeName === 'Image');
    assert.equal(image.props.src, 'https://example.invalid/option.png');
    assert.equal(h.button('Blocked').enabled, false);
    h.api.field(h.field('imageChoice').id, 'photo', 1, 1); await settled();
    assert.equal(h.state().imageChoice.value, 'photo');
    await h.api.action(h.button('Blocked').id, 1); await settled();
    assert.equal(h.messages.filter(m => m.kind === 'action' || m.kind === 'tool').length, 0);
    assert.equal(h.messages.filter(m => m.kind === 'error').length, 0);
    // Actual AsyncImage acquisition/Markdown link behavior is an Apple mount
    // gate; a Node tree does not prove no native resource request.
  } finally { h.api.dispose(); }
});


test('the exact authored original-app and SDK image fixtures use the original positional schema', async () => {
  const uiSource = await readFile(resolve(dir, '../../AI_HLYUITests/HanlinOpenUINativeSelectionChartUITests.swift'), 'utf8');
  const uiMatch = uiSource.match(/let source = """\n([\s\S]*?)\n        """/);
  assert.ok(uiMatch, 'Keep the actual original-app fixture visible to its parser qualification');
  const uiProgram = uiMatch[1].replace(/^        /gm, '')
    .replaceAll(String.raw`\(marker)`, 'NATIVE_SELECTION_ABCDEF12');
  const ui = mount(uiProgram);
  try {
    await settled();
    assert.deepEqual(ui.errors, []);
    assert.equal(ui.field('choices').typeName, 'Chips');
    assert.equal(ui.field('cards').typeName, 'OptionCards');
    assert.equal(ui.field('defaultCard').props.currentValue, 'a');
    assert.equal(nodes(ui.tree).filter(n => n.typeName === 'RadarChart').length, 1);
    assert.equal(nodes(ui.tree).filter(n => n.typeName === 'RadialChart').length, 1);
    await ui.runtime.act(ui.button('Use native choices').id); await settled();
    assert.equal(ui.events.length, 0, 'The exact empty required card fixture must reject submit');
    ui.runtime.setField(ui.field('cards').id, 'b'); await settled();
    await ui.runtime.act(ui.button('Use native choices').id); await settled();
    assert.equal(ui.events.length, 1);
    assert.equal(ui.events[0].humanFriendlyMessage, 'NATIVE_SELECTION_ABCDEF12');
  } finally { ui.runtime.dispose(); }

  const sdkSource = await readFile(resolve(dir,
    '../../Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/OpenUINativeSelectionChartTests.swift'), 'utf8');
  const nativeFormMatch = sdkSource.match(/private let nativeFormProgram = """\n([\s\S]*?)\n    """/);
  const nativeID = sdkSource.match(/private let nativeFormActionID = "([^"]+)"/);
  assert.ok(nativeFormMatch && nativeID, 'The ordinary SDK mount must use its real original field/action fixture');
  const native = mount(nativeFormMatch[1].replace(/^    /gm, ''));
  try {
    await settled();
    assert.deepEqual(native.errors, []);
    assert.equal(native.button('Submit original defaults').id, nativeID[1]);
    await native.runtime.act(nativeID[1]); await settled();
    assert.equal(native.events.length, 1);
    assert.deepEqual(native.events[0].formState.selection, {
      choices: { value: ['red'], componentType: 'Chips' },
      cards: { value: 'b', componentType: 'OptionCards' },
    });
  } finally { native.runtime.dispose(); }
  const imageMatch = sdkSource.match(/private func imageProgram[\s\S]*?"""\n([\s\S]*?)\n        """/);
  assert.ok(imageMatch, 'Use the exact public SDK mount fixture');
  const imageProgram = imageMatch[1].replace(/^        /gm, '')
    .replaceAll(String.raw`\(url.absoluteString)`, 'https://example.invalid/observed-card.png');
  const image = mount(imageProgram);
  try {
    await settled();
    assert.deepEqual(image.errors, []);
    const actual = nodes(image.tree).find(n => n.typeName === 'Image');
    assert.equal(actual.props.src, 'https://example.invalid/observed-card.png');
    assert.equal(actual.props.alt, 'Supplied card image');
  } finally { image.runtime.dispose(); }
});
