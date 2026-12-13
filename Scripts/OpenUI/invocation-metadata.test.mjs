import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build, transform } from 'esbuild';
import { amendOpenUIModule, createInvocationMetadataAmendment, upstreamModules } from './invocation-metadata.mjs';
import { createHostToolProviders } from './tool-wire.mjs';

const directory = dirname(fileURLToPath(import.meta.url));
const fixtures = await mkdtemp(resolve(directory, '.invocation-tests-'));
after(() => rm(fixtures, { recursive: true, force: true }));

// Exercise the actual amended original manager/native interpreter. React UI is
// used only as its original catalog here; mounted React/WK gates are separate.
async function bundleFixture(options, output) {
  const amendment = await createInvocationMetadataAmendment(directory);
  const built = await build({ ...options, absWorkingDir: directory, outfile: resolve(fixtures, output),
    bundle: true, platform: 'node', format: 'esm', target: 'node24', jsx: 'automatic', tsconfigRaw: '{}',
    mainFields: ['module', 'main'], metafile: true,
    external: ['node:*', 'react', 'react-dom'],
    banner: { js: 'import { createRequire as fixtureRequire } from "node:module"; const require = fixtureRequire(import.meta.url);' },
    plugins: [amendment.plugin], define: { 'process.env.NODE_ENV': '"production"', ...options.define } });
  const coreInputs = Object.keys(built.metafile.inputs).filter(path => /@openuidev\/lang-core\/dist\/index\.(mjs|cjs)$/.test(path));
  assert.equal(coreInputs.length, 1, 'The catalog and manager must share one actual original core module');
  assert.ok(coreInputs[0].endsWith('/index.mjs'));
  console.info('ORIGINAL_INVOCATION_FIXTURE', JSON.stringify({ output, coreInputs,
    sourceInputCount: Object.keys(built.metafile.inputs).length }));
  await amendment.verifyApplied(['@openuidev/lang-core']);
  return import(pathToFileURL(resolve(fixtures, output)).href);
}
const original = await bundleFixture({ stdin: { contents:
  'export { createQueryManager } from "@openuidev/lang-core"; export { NativeRuntime } from "./native-runtime.mjs"; export { openuiLibrary } from "@openuidev/react-ui";',
  resolveDir: directory, sourcefile: 'original-invocation-fixture.mjs', loader: 'js' } }, 'original.mjs');
// Keep all original test bodies/assertions and execute them once against the
// same amended core, with their original source-relative resource lookups.
await bundleFixture({ entryPoints: [resolve(directory, 'bridge.test.mjs')],
  define: { 'import.meta.url': JSON.stringify(pathToFileURL(resolve(directory, 'bridge.test.mjs')).href) } }, 'bridge-tests.mjs');

const settle = () => new Promise(resolve => setImmediate(resolve));
const query = (args = { value: 1 }, extra = {}) => ({ statementId: 'read', toolName: 'same_tool',
  args, defaults: {}, deps: undefined, complete: true, ...extra });
function heldHost(generation = 1) {
  const calls = [];
  let current = true;
  const providers = createHostToolProviders(body => new Promise((resolve, reject) => {
    calls.push({ body, resolve, reject });
  }), { generation, isCurrent: () => current, crypto: webcrypto });
  return { calls, ...providers, replace: () => { current = false; } };
}

test('original cache and in-flight redraw retain one invocation; successful refresh creates another', async () => {
  const host = heldHost(), manager = original.createQueryManager(host.nativeToolProvider);
  try {
    manager.evaluateQueries([query()]);
    manager.evaluateQueries([query()]);
    assert.equal(host.calls.length, 1);
    const first = host.calls[0].body.invocation;
    assert.equal(first.statementID, 'read'); assert.equal(first.purpose, 'query');
    host.calls[0].resolve({ result: 'first' }); await settle();
    manager.evaluateQueries([query()]);
    assert.equal(host.calls.length, 1);
    assert.deepEqual(manager.getResult('read'), { result: 'first' });
    manager.invalidate(['read']);
    assert.equal(host.calls.length, 2);
    assert.notEqual(host.calls[1].body.invocation.invocationID, first.invocationID);
    host.calls[1].resolve({ result: 'new read' }); await settle();
    assert.deepEqual(manager.getResult('read'), { result: 'new read' });
  } finally { manager.dispose(); }
});

test('explicit failed-query retry retains its receipt context; key changes are new invocations', async t => {
  t.mock.method(console, 'error', () => {});
  const host = heldHost(), manager = original.createQueryManager(host.nativeToolProvider);
  try {
    manager.evaluateQueries([query()]);
    const first = host.calls[0].body.invocation;
    host.calls[0].reject(new Error('Read completed; reply lost')); await settle();
    assert.equal(manager.getSnapshot().__openui_errors[0].statementId, 'read');
    manager.evaluateQueries([query()]); await settle();
    assert.equal(host.calls.length, 1, 'redraw must not replay a failed operation');
    manager.invalidate(['read'], { retryFailedInvocation: true });
    assert.equal(host.calls[1].body.invocation, first);
    host.calls[1].resolve({ receipt: first.invocationID }); await settle();
    assert.deepEqual(manager.getResult('read'), { receipt: first.invocationID });
    manager.evaluateQueries([query({ value: 2 })]);
    assert.equal(host.calls.length, 3);
    assert.notEqual(host.calls[2].body.invocation.invocationID, first.invocationID);
    host.calls[2].resolve({ value: 2 }); await settle();
  } finally { manager.dispose(); }
});

test('original mutation guard blocks double submission; new explicit clicks never inherit an uncertain invocation', async () => {
  const host = heldHost(), manager = original.createQueryManager(host.nativeToolProvider);
  try {
    manager.registerMutations([{ statementId: 'save', toolName: 'same_tool' }]);
    const pending = manager.fireMutation('save', { value: 1 });
    assert.equal(await manager.fireMutation('save', { value: 1 }), false);
    assert.equal(host.calls.length, 1);
    assert.equal(host.calls[0].body.invocation.purpose, 'explicitAction');
    assert.equal(host.calls[0].body.invocation.statementID, 'save');
    host.calls[0].resolve({ saved: true }); assert.equal(await pending, true);
    const uncertain = manager.fireMutation('save', { value: 1 });
    assert.notEqual(host.calls[1].body.invocation.invocationID, host.calls[0].body.invocation.invocationID);
    host.calls[1].reject(new Error('Write completed; ACK lost'));
    assert.equal(await uncertain, false); await settle();
    assert.equal(host.calls.length, 2, 'uncertain writes must not automatically replay');
    assert.equal(manager.getMutationResult('save').status, 'error');
    const explicitNew = manager.fireMutation('save', { value: 1 });
    assert.equal(host.calls.length, 3);
    assert.notEqual(host.calls[2].body.invocation.invocationID, host.calls[1].body.invocation.invocationID);
    host.calls[2].resolve({ saved: 'new explicit operation' });
    assert.equal(await explicitNew, true);
  } finally { manager.dispose(); }
});

test('actual parsed query dependencies remain query intent while an original Mutation awaits', async () => {
  const host = heldHost(); let tree;
  const runtime = new original.NativeRuntime({ library: original.openuiLibrary,
    toolProvider: host.nativeToolProvider, onTree: value => { tree = value; } });
  try {
    runtime.update('first = Query("same_tool", {step: "first"}, {})\nsecond = Query("same_tool", {from: first.id}, {})\nsave = Mutation("same_tool", {step: "save"})\nroot = Button("Save", @Run(save))', true, {});
    assert.equal(host.calls.length, 1);
    assert.equal(tree.typeName, 'Button');
    const action = runtime.act(tree.id);
    assert.equal(host.calls.length, 2);
    assert.equal(host.calls[1].body.invocation.statementID, 'save');
    assert.equal(host.calls[1].body.invocation.purpose, 'explicitAction');
    host.calls[0].resolve({ id: 'A' }); await settle(); await settle();
    assert.equal(host.calls.length, 3);
    assert.equal(host.calls[2].body.invocation.statementID, 'second');
    assert.equal(host.calls[2].body.invocation.purpose, 'query');
    assert.deepEqual(host.calls[2].body.args, { from: 'A' });
    assert.equal(new Set(host.calls.map(call => call.body.invocation.invocationID)).size, 3);
    host.calls[2].resolve({ result: 'read' }); host.calls[1].resolve({ saved: true });
    await action; await settle();
  } finally { runtime.dispose(); }
});

test('original refresh timer has query provenance during a pending action', async t => {
  t.mock.timers.enable({ apis: ['setInterval'] });
  const host = heldHost(), manager = original.createQueryManager(host.nativeToolProvider);
  try {
    manager.evaluateQueries([query({}, { refreshInterval: 1 })]);
    host.calls[0].resolve({ value: 1 }); await settle();
    manager.registerMutations([{ statementId: 'save', toolName: 'same_tool' }]);
    const action = manager.fireMutation('save', {});
    t.mock.timers.tick(1_000);
    assert.equal(host.calls.length, 3);
    assert.equal(host.calls[1].body.invocation.purpose, 'explicitAction');
    assert.equal(host.calls[2].body.invocation.purpose, 'query');
    assert.notEqual(host.calls[2].body.invocation.invocationID, host.calls[0].body.invocation.invocationID);
    host.calls[2].resolve({ value: 2 }); host.calls[1].resolve({ saved: true });
    await action; await settle();
    assert.deepEqual(manager.getResult('read'), { value: 2 });
  } finally { manager.dispose(); t.mock.timers.reset(); }
});

test('replaced generation cannot dispatch or accept an old original invocation', async t => {
  t.mock.method(console, 'error', () => {});
  const old = heldHost(1), manager = original.createQueryManager(old.nativeToolProvider);
  const next = heldHost(2), replacement = original.createQueryManager(next.nativeToolProvider);
  try {
    manager.evaluateQueries([query()]);
    const oldID = old.calls[0].body.invocation.invocationID;
    old.replace(); old.calls[0].resolve({ stale: true }); await settle();
    assert.notDeepEqual(manager.getResult('read'), { stale: true });
    manager.invalidate(['read'], { retryFailedInvocation: true }); await settle();
    assert.equal(old.calls.length, 1);
    replacement.evaluateQueries([query()]);
    assert.equal(next.calls.length, 1);
    assert.equal(next.calls[0].body.invocation.generation, 2);
    assert.notEqual(next.calls[0].body.invocation.invocationID, oldID);
    next.calls[0].resolve({ current: true }); await settle();
    assert.deepEqual(replacement.getResult('read'), { current: true });
  } finally { manager.dispose(); replacement.dispose(); }
});

test('unextended original providers retain two positional arguments and unchanged results', async () => {
  const calls = [], manager = original.createQueryManager({ callTool: async (...args) => {
    calls.push(args); return { original: true };
  } });
  try {
    manager.evaluateQueries([query()]); await settle();
    manager.registerMutations([{ statementId: 'save', toolName: 'same_tool' }]);
    assert.equal(await manager.fireMutation('save', { value: 2 }), true);
    assert.deepEqual(calls, [['same_tool', { value: 1 }], ['same_tool', { value: 2 }]]);
    assert.deepEqual(manager.getResult('read'), { original: true });
    assert.deepEqual(manager.getMutationResult('save').data, { original: true });
  } finally { manager.dispose(); }
});

test('maintained amendment rejects module drift and parses the exact original React forwarding extension', async () => {
  for (const name of Object.keys(upstreamModules)) {
    const source = await readFile(resolve(directory, 'node_modules', name, 'dist/index.mjs'), 'utf8');
    assert.throws(() => amendOpenUIModule(name, source + '\n'), /Unrecognized original OpenUI module/);
    const amended = amendOpenUIModule(name, source);
    await transform(amended, { loader: 'js', target: 'safari17' });
    assert.ok(amended.length > source.length);
  }
  assert.throws(() => amendOpenUIModule('another-manager', ''), /Unrecognized original OpenUI module/);
});
