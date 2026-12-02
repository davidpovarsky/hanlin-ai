import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { openuiLibrary } from '@openuidev/react-ui';
import { NativeRuntime } from './native-runtime.mjs';

// Execute the pinned original callback body verbatim as a finite semantic oracle.
// This is not React mounting/effect settlement or native SwiftUI evidence.
const directory = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const uiDist = dirname(require.resolve('@openuidev/react-ui'));
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const originalHashes = {
  CheckBoxGroup: 'cb8ebeec1080f86187e029ed3a572a705100c25239ca289de52fc7b976f6841b',
  SwitchGroup: '5048dc9bdf0d6fd8102623cdc0168976853469d1e4ab1bdc1c4c39c7aebff492',
};
const callbacks = {}, originalSources = {};
for (const type of Object.keys(originalHashes)) {
  const path = resolve(uiDist, 'genui-lib', type, 'index.js');
  const bytes = await readFile(path), source = bytes.toString('utf8');
  assert.equal(sha(bytes), originalHashes[type], 'Oracle source must be the exact pinned original ' + type);
  const begin = 'const getAggregate = React.useCallback(() => {';
  const end = '}, [field.value, items]);';
  assert.equal(source.split(begin).length, 2);
  assert.equal(source.split(end).length, 2);
  const body = source.slice(source.indexOf(begin) + begin.length, source.indexOf(end));
  callbacks[type] = new Function('field', 'items', body);
  originalSources[type] = { path, sha256: sha(bytes), body_sha256: sha(body) };
}
const sdkPath = resolve(directory,
  '../../Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/OpenUINativeBooleanGroupTests.swift');
const uiPath = resolve(directory, '../../AI_HLYUITests/HanlinOpenUINativeBooleanGroupUITests.swift');
const nativePath = resolve(directory,
  '../../Packages/HanlinPresentationSDK/Sources/HanlinRichUI/NativeOpenUINode.swift');
const sdkSource = await readFile(sdkPath, 'utf8'), uiSource = await readFile(uiPath, 'utf8');
function sdkProgram(name) {
  const marker = 'private let ' + name + ' = """\n';
  assert.equal(sdkSource.split(marker).length, 2, 'Qualify the actual SDK fixture: ' + name);
  const after = sdkSource.slice(sdkSource.indexOf(marker) + marker.length);
  const end = after.indexOf('\n    """');
  assert.ok(end > 0);
  return after.slice(0, end).split('\n').map(line => line.replace(/^ {4}/, '')).join('\n');
}
const programs = { CheckBoxGroup: sdkProgram('checkBoxProgram'), SwitchGroup: sdkProgram('switchProgram') };
const twoFormsProgram = sdkProgram('twoFormsProgram');
const uiMarker = 'NATIVE_BOOLEANS_ABCDEF12';
const uiStart = 'let source = """\n';
assert.equal(uiSource.split(uiStart).length, 2, 'Qualify the exact app UI fixture, not a separate substitute');
const uiAfter = uiSource.slice(uiSource.indexOf(uiStart) + uiStart.length);
const uiEnd = uiAfter.indexOf('\n        """');
assert.ok(uiEnd > 0);
const uiProgram = uiAfter.slice(0, uiEnd).split('\n').map(line => line.replace(/^ {8}/, '')).join('\n')
  .replaceAll('\\(marker)', uiMarker);
const uiIDs = {};
for (const name of ['checkGroupID', 'switchGroupID']) {
  const match = uiSource.match(new RegExp('let ' + name + ' = "([^"]+)"'));
  assert.ok(match, 'The UI source must declare the original element path ' + name);
  uiIDs[name] = match[1];
}
const item = (name, ...checked) => ({ props: {
  name, ...(checked.length ? { defaultChecked: checked[0] } : {}),
} });
const cases = [
  { name: 'missing-current-preserves-all-defaults',
    items: [item('first', true), item('second', true), item('unset')],
    expected: { first: true, second: true, unset: false } },
  { name: 'null-root-falls-back',
    items: [item('first', true), item('second', false)], current: null,
    expected: { first: true, second: false } },
  { name: 'explicit-false-is-not-a-missing-value',
    items: [item('first', true), item('second', true)], current: { first: false },
    expected: { first: false, second: true } },
  { name: 'null-member-falls-back',
    items: [item('first', true), item('second')], current: { first: null, second: null },
    expected: { first: true, second: false } },
  { name: 'only-declared-keys-survive',
    items: [item('first', true)], current: { first: false, removed: true },
    expected: { first: false } },
  { name: 'empty-name-is-a-declared-key',
    items: [item('', true)], expected: { '': true } },
  { name: 'empty-name-explicit-false-is-retained',
    items: [item('', true)], current: { '': false }, expected: { '': false } },
  { name: 'last-duplicate-default-wins',
    items: [item('same', true), item('same', false)], expected: { same: false } },
  { name: 'null-duplicate-falls-back-to-last-default',
    items: [item('same', true), item('same', false)], current: { same: null },
    expected: { same: false } },
  { name: 'explicit-duplicate-value-wins',
    items: [item('same', true), item('same', false)], current: { same: true },
    expected: { same: true } },
  { name: 'null-default-falls-back-to-false',
    items: [item('nullDefault', null)], current: {},
    expected: { nullDefault: false } },
  { name: 'empty-group-removes-stale-keys',
    items: [], current: { removed: true }, expected: {} },
];
const edited = { first: false, second: true, zero: false, duplicate: false, '': true };
const seededValue = { first: null, zero: false, removed: true };
const wrapped = (type, value) => ({ componentType: type, value });
const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];
const settle = () => new Promise(resolve => setImmediate(resolve));
async function settled() { await settle(); await settle(); }
function mount(program, { state = {}, complete = true } = {}) {
  const h = { tree: null, errors: [], states: [], events: [] };
  h.runtime = new NativeRuntime({
    library: openuiLibrary, policy: 'live',
    onTree: tree => { h.tree = tree; },
    onState: (next, previous) => { h.states.push({ next, previous }); },
    onAction: event => { h.events.push(event); },
    onError: error => { h.errors.push(error); },
  });
  h.runtime.update(program, complete, state);
  h.group = (type, name) => {
    const found = nodes(h.tree).find(n => n.typeName === type && n.props.name === name);
    assert.ok(found, 'Actual original parser must produce ' + type + '/' + name);
    return found;
  };
  h.button = label => {
    const found = nodes(h.tree).find(n => n.typeName === 'Button' && n.props.label === label);
    assert.ok(found, 'Actual original parser must produce button ' + label);
    return found;
  };
  return h;
}
function originalAggregate(type, field) {
  return callbacks[type]({ value: field.props.currentValue }, field.props.items);
}

test('exact pinned original callbacks qualify 24 nullish/default/declared-key observations', async () => {
  const observations = [];
  for (const type of Object.keys(callbacks)) {
    for (const entry of cases) {
      const actual = callbacks[type]({ value: entry.current }, entry.items);
      assert.deepEqual(actual, entry.expected, type + ': ' + entry.name);
      observations.push({ type, name: entry.name, items: entry.items,
        hasCurrent: Object.hasOwn(entry, 'current'),
        ...(Object.hasOwn(entry, 'current') ? { current: entry.current } : {}),
        expected: actual });
    }
  }
  if (process.env.HANLIN_BOOLEAN_ORACLE_OUTPUT) {
    await writeFile(process.env.HANLIN_BOOLEAN_ORACLE_OUTPUT, JSON.stringify({
      schema: 1, status: 'EXECUTED_ORIGINAL_CALLBACK_BODY_ONLY',
      native_source_sha256: sha(await readFile(nativePath)),
      source: originalSources, observations,
      react_dom: 'NOT_RUN', swiftui: 'NOT_RUN',
    }, null, 2) + '\n', { flag: 'wx' });
  }
});

test('actual SDK fixture strings use original schemas, defaults, descriptions and no implicit hydration', async () => {
  for (const [type, program] of Object.entries(programs)) {
    const h = mount(program);
    try {
      await settled();
      assert.deepEqual(h.errors, []);
      const group = h.group(type, 'preferences');
      assert.equal(group.enabled, true);
      assert.equal(group.props.items.length, 6);
      assert.deepEqual(group.props.items.map(i => i.props.name),
        ['first', 'second', 'zero', 'duplicate', 'duplicate', '']);
      assert.equal(group.props.items[1].props.description, 'Second untouched default');
      assert.equal(group.props.items[4].props.defaultChecked, false);
      assert.deepEqual(originalAggregate(type, group),
        { first: true, second: true, zero: true, duplicate: false, '': true });
      assert.equal(h.runtime.store.getSnapshot().booleans, undefined);
    } finally { h.runtime.dispose(); }
  }
});

test('original runtime acknowledges the complete declared aggregate and submits the canonical form action', async () => {
  for (const [type, program] of Object.entries(programs)) {
    const initial = { booleans: { preferences: wrapped(type, seededValue) } };
    const h = mount(program, { state: initial });
    try {
      await settled();
      assert.deepEqual(h.errors, []);
      const field = h.group(type, 'preferences'), aggregate = originalAggregate(type, field);
      aggregate.first = false;
      assert.deepEqual(aggregate, edited);
      h.runtime.setField(field.id, aggregate);
      await settled();
      assert.deepEqual(h.runtime.store.getSnapshot().booleans,
        { preferences: wrapped(type, edited) });
      assert.deepEqual(h.group(type, 'preferences').props.currentValue, edited);
      await h.runtime.act(h.button('Submit boolean group').id);
      assert.equal(h.events.length, 1);
      assert.deepEqual(h.events[0], {
        type: 'continue_conversation', params: { context: { source: 'boolean-groups' } },
        humanFriendlyMessage: 'Boolean groups submitted', formName: 'booleans',
        formState: { booleans: { preferences: wrapped(type, edited) } },
      });
    } finally { h.runtime.dispose(); }
  }
});

test('actual SDK same-name fixture retains independent original form namespaces', async () => {
  const second = { preferences: wrapped('SwitchGroup', { first: false, second: false }) };
  const h = mount(twoFormsProgram, { state: {
    firstForm: { preferences: wrapped('CheckBoxGroup', { first: true, removed: true }) },
    secondForm: second,
  } });
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    const checks = h.group('CheckBoxGroup', 'preferences');
    const switches = h.group('SwitchGroup', 'preferences');
    assert.notEqual(checks.id, switches.id);
    const aggregate = originalAggregate('CheckBoxGroup', checks);
    aggregate.first = false;
    h.runtime.setField(checks.id, aggregate);
    await settled();
    assert.deepEqual(h.runtime.store.getSnapshot().firstForm,
      { preferences: wrapped('CheckBoxGroup', { first: false, second: true }) });
    assert.deepEqual(h.runtime.store.getSnapshot().secondForm, second);
  } finally { h.runtime.dispose(); }
});

test('actual app UI fixture resolves original native IDs and observable edited sibling payloads', async () => {
  const h = mount(uiProgram);
  try {
    await settled();
    assert.deepEqual(h.errors, []);
    for (const [type, name, id] of [
      ['CheckBoxGroup', 'checks', uiIDs.checkGroupID],
      ['SwitchGroup', 'switches', uiIDs.switchGroupID],
    ]) {
      const field = h.group(type, name);
      assert.equal(field.id, id, 'UI must tap the real original parser node ID');
      assert.deepEqual(field.props.currentValue, seededValue);
      const aggregate = originalAggregate(type, field);
      aggregate.first = false;
      assert.deepEqual(aggregate, edited);
      h.runtime.setField(field.id, aggregate);
    }
    await settled();
    assert.deepEqual(h.runtime.store.getSnapshot()['$checks'], edited);
    assert.deepEqual(h.runtime.store.getSnapshot()['$switches'], edited);
    await h.runtime.act(h.button('Use boolean groups').id);
    assert.equal(h.events.length, 1);
    assert.equal(h.events[0].humanFriendlyMessage, uiMarker + '|false|true|false|true');
    assert.deepEqual(h.events[0].params.context, { checks: edited, switches: edited });
  } finally { h.runtime.dispose(); }
});

test('original streaming state disables edits/actions and ending the stream does not hydrate Boolean defaults', async () => {
  for (const [type, program] of Object.entries(programs)) {
    const h = mount(program, { complete: false });
    try {
      await settled();
      const group = h.group(type, 'preferences');
      assert.equal(group.enabled, false);
      h.runtime.setField(group.id, edited);
      await h.runtime.act(h.button('Submit boolean group').id);
      await settled();
      assert.equal(h.runtime.store.getSnapshot().booleans, undefined);
      assert.deepEqual(h.events, []);
      h.runtime.update(program, true, h.runtime.store.getSnapshot());
      await settled();
      assert.deepEqual(h.errors, []);
      assert.equal(h.group(type, 'preferences').enabled, true);
      assert.equal(h.runtime.store.getSnapshot().booleans, undefined);
      assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  }
});
