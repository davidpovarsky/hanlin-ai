import test from 'node:test';
import assert from 'node:assert/strict';
import { evaluateRoot } from '@openuidev/lang-core';
import { openuiLibrary } from '@openuidev/react-ui';
import { NativeRuntime } from './native-runtime.mjs';

// Actual original parser/evaluator and native projection. These Node cases do
// not substitute for the separate mounted SwiftUI picker/selection cases.
const program = [
  '$first = "א🌱"',
  '$second = "B"',
  'first = TabItem("first", "First", [TextContent($first)])',
  'second = TabItem("second", "Second", [TextContent($second)])',
  'root = Tabs([first, second])',
].join('\n');

function mount(source = program, complete = true, state = { $first: 'א🌱', $second: 'B' }) {
  const h = { tree: undefined, writes: [], actions: [], calls: [], errors: [] };
  h.runtime = new NativeRuntime({
    library: openuiLibrary,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); return null; } },
    onTree: tree => { h.tree = tree; },
    onState: (...args) => { h.writes.push(args); },
    onAction: event => { h.actions.push(event); },
    onError: error => { h.errors.push(error); },
  });
  h.runtime.update(source, complete, state);
  return h;
}

function originalContent(h) {
  const root = evaluateRoot(h.runtime.result, h.runtime.evalContext);
  assert.equal(root.typeName, 'Tabs');
  return root.props.items.filter(item => item?.props?.value != null);
}

test('Tabs carries the original content metric, including JS UTF-16 and unprojected node fields', () => {
  const h = mount();
  try {
    assert.deepEqual(h.errors, []);
    assert.equal(h.tree.typeName, 'Tabs');
    const items = originalContent(h);
    assert.deepEqual(h.tree.tabContentSizes, items.map(item => ({
      value: item.props.value, size: JSON.stringify(item.props.content).length,
    })));
    const original = JSON.stringify(items[0].props.content);
    assert.notEqual(original.length, Buffer.byteLength(original, 'utf8'), 'The original metric is not byte length');
    assert.notEqual(original.length, [...original].length, 'An emoji contributes two UTF-16 code units');
    assert.notEqual(original.length, JSON.stringify(h.tree.props.items[0].props.content).length,
      'Native ids/flags cannot be used to approximate the installed React metric');
    assert.equal(h.tree.props.items[0].props.content[0].props.text, 'א🌱');
    assert.equal(Object.hasOwn(h.tree.props.items[0], 'tabContentSizes'), false);
    assert.equal(Object.hasOwn(h.tree.props, 'tabContentSizes'), false, 'Internal projection metadata is not a model prop');
    assert.deepEqual(h.writes, []);
    assert.deepEqual(h.actions, []);
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('same-source hydration updates only the original metric and keeps declaration order without dispatch', () => {
  const h = mount();
  try {
    const initial = structuredClone(h.tree);
    h.runtime.update(program, true, { $first: 'א🌱 plus longer current content', $second: 'B' });
    const grown = structuredClone(h.tree);
    assert.equal(grown.id, initial.id);
    assert.deepEqual(grown.tabContentSizes.map(item => item.value), ['first', 'second']);
    assert.ok(grown.tabContentSizes[0].size > initial.tabContentSizes[0].size);
    assert.equal(grown.tabContentSizes[1].size, initial.tabContentSizes[1].size);
    h.runtime.update(program, true, { $first: 'א🌱 plus longer current content', $second: 'C' });
    assert.equal(h.tree.tabContentSizes[1].size, grown.tabContentSizes[1].size,
      'Equal-length replacement is not growth in the original component');
    assert.equal(h.tree.props.items[1].props.content[0].props.text, 'C');
    assert.deepEqual(h.tree.tabContentSizes, originalContent(h).map(item => ({
      value: item.props.value, size: JSON.stringify(item.props.content).length,
    })));
    assert.deepEqual(h.errors, []);
    assert.deepEqual(h.writes, []);
    assert.deepEqual(h.actions, []);
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});

test('streamed original Tabs preserves full content and the last-declared metric through completion', () => {
  const h = mount(program, false);
  try {
    assert.equal(h.tree.enabled, false, 'Existing stream interaction metadata remains unchanged');
    const firstID = h.tree.props.items[0].id;
    const source = program.replace('root = Tabs([first, second])',
      'third = TabItem("third", "Third", [TextContent("תוכן חדש 🌿")])\nroot = Tabs([first, second, third])');
    h.runtime.update(source, false, { $first: 'א🌱', $second: 'B' });
    assert.equal(h.tree.props.items[0].id, firstID);
    assert.deepEqual(h.tree.tabContentSizes.map(item => item.value), ['first', 'second', 'third']);
    const streamed = structuredClone(h.tree.tabContentSizes);
    assert.deepEqual(streamed, originalContent(h).map(item => ({
      value: item.props.value, size: JSON.stringify(item.props.content).length,
    })));
    assert.equal(h.tree.props.items[2].props.content[0].props.text, 'תוכן חדש 🌿');
    h.runtime.update(source, true, { $first: 'א🌱', $second: 'B' });
    assert.deepEqual(h.tree.tabContentSizes, streamed);
    assert.equal(h.tree.enabled, true);
    assert.deepEqual(h.errors, []);
    assert.deepEqual(h.writes, []);
    assert.deepEqual(h.actions, []);
    assert.deepEqual(h.calls, []);
  } finally { h.runtime.dispose(); }
});
