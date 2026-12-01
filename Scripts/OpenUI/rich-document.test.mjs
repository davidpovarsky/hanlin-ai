import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { openuiLibrary } from '@openuidev/react-ui';
import { NativeRuntime } from './native-runtime.mjs';

const path = process.env.HANLIN_RICH_TEMPLATE_OUTPUT;
assert.ok(path, 'Set HANLIN_RICH_TEMPLATE_OUTPUT to the output of the exact Swift authoring test.');
const fixtures = JSON.parse(readFileSync(path, 'utf8'));
assert.equal(fixtures.length, 7);
const settle = () => new Promise(resolve => setImmediate(resolve));
const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];

function mount(fixture, saved = {}) {
  const result = { tree: undefined, state: saved, events: [], calls: [], errors: [] };
  result.runtime = new NativeRuntime({ library: openuiLibrary,
    onTree: tree => { result.tree = tree; },
    onState: state => { result.state = { ...result.state, ...state }; },
    onAction: event => { result.events.push(event); },
    onError: error => { result.errors.push(error); },
    toolProvider: { callTool: async (...args) => { result.calls.push(args); return {}; } },
  });
  result.runtime.update(fixture.program, true, saved);
  return result;
}

for (const fixture of fixtures) {
  test(`actual Swift ${fixture.template} authoring uses accepted original upstream components without render effects`, async () => {
    const mounted = mount(fixture);
    try {
      await settle();
      assert.deepEqual(mounted.errors, []);
      assert.ok(nodes(mounted.tree).some(node => node.typeName === fixture.expectedComponent));
      assert.deepEqual(mounted.calls, []);
      assert.deepEqual(mounted.events, []);
    } finally { mounted.runtime.dispose(); }
  });
}

test('original checklist bindings survive JSON storage and reopening', async () => {
  const fixture = fixtures.find(item => item.template === 'checklist');
  const first = mount(fixture);
  try {
    const field = nodes(first.tree).find(node => node.typeName === 'CheckBoxGroup');
    first.runtime.setField(field.id, { item0: true, item1: false }); await settle();
    const saved = JSON.parse(JSON.stringify(first.state));
    const second = mount(fixture, saved);
    try {
      const restored = nodes(second.tree).find(node => node.typeName === 'CheckBoxGroup');
      assert.deepEqual(restored.props.currentValue, { item0: true, item1: false });
      const label = nodes(second.tree).find(node => node.typeName === 'Input' && node.props.currentValue === 'Documents');
      second.runtime.setField(label.id, 'דרכון / Passport'); await settle();
      const checklist = nodes(second.tree).find(node => node.typeName === 'CheckBoxGroup');
      assert.equal(checklist.props.items[0].props.label, 'דרכון / Passport');
      assert.deepEqual(checklist.props.currentValue, { item0: true, item1: false });
    } finally { second.runtime.dispose(); }
  } finally { first.runtime.dispose(); }
});

test('editable original table field survives saved state rather than resetting to source defaults', async () => {
  const fixture = fixtures.find(item => item.template === 'table');
  assert.equal(fixture.target, 'react');
  const first = mount(fixture);
  try {
    const table = nodes(first.tree).find(node => node.typeName === 'EditableTable');
    const edited = [{ id: 'row0', values: ['Passport', '3'] }];
    first.runtime.setField(table.id, edited); await settle();
    const second = mount(fixture, JSON.parse(JSON.stringify(first.state)));
    try {
      assert.deepEqual(nodes(second.tree).find(node => node.typeName === 'EditableTable').props.currentValue, edited);
    } finally { second.runtime.dispose(); }
  } finally { first.runtime.dispose(); }
});

test('original chart responds to editable native control state', async () => {
  const fixture = fixtures.find(item => item.template === 'chart');
  const mounted = mount(fixture);
  try {
    const slider = nodes(mounted.tree).find(node => node.typeName === 'Slider');
    mounted.runtime.setField(slider.id, [35]); await settle();
    const series = nodes(mounted.tree).find(node => node.typeName === 'Series');
    assert.deepEqual(series.props.values, [35, 12]);
    assert.deepEqual(mounted.errors, []);
  } finally { mounted.runtime.dispose(); }
});

test('canonical action is emitted only after an actual original button action', async () => {
  const fixture = fixtures.find(item => item.template === 'action');
  const mounted = mount(fixture);
  try {
    assert.equal(mounted.events.length, 0);
    const button = nodes(mounted.tree).find(node => node.typeName === 'Button');
    await mounted.runtime.act(button.id);
    assert.equal(mounted.events.length, 1);
    assert.equal(mounted.events[0].type, 'continue_conversation');
    assert.equal(mounted.events[0].params.context.hanlinDocumentAction, 'complete');
  } finally { mounted.runtime.dispose(); }
});
