import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {appleTypeOverlays} from '../apple-type-overlays.mjs';
import {compileTypeScript} from '../typescript-compiler.mjs';

// A deliberately small type-contract fixture. This proves original compiler
// behavior, not native Apple availability or an actual Apple operation.
const declarationFixture = [
  'export interface HanlinAppleOperationMap { "fixture.lookup": {parameters: {query: string}; result: {count: number; title: string}}; }',
  'export type HanlinAppleOperationID = keyof HanlinAppleOperationMap;',
  "export type HanlinAppleParameters<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['parameters'];",
  "export type HanlinAppleResult<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['result'];",
  'export interface HanlinAppleCapabilityQuery { text?: string; }',
].join('\n');

async function compilation(source, declarations = declarationFixture) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-apple-types-'));
  try { return await compileTypeScript({source, appleDeclarations: declarations}, {root}); }
  finally { await fs.rm(root, {recursive: true, force: true}); }
}

test('original compiler accepts the real custom runtime import and retains typed output', async () => {
  const result = await compilation([
    "import {apple} from 'hanlin:runtime';",
    "const records = await apple.catalog({text: 'fixture'});",
    "const result = await apple.invoke('fixture.lookup', {query: 'שלום'});",
    "export const count: number = result.count + records.length;"
  ].join('\n'));
  assert.equal(result.succeeded, true, JSON.stringify(result.diagnostics));
  assert.equal(result.compilerVersion, '6.0.3');
  assert.match(result.javaScript, /from 'hanlin:runtime'/);
  assert.match(result.javaScript, /await apple.invoke/);
  assert.ok(!result.javaScript.includes('interface HanlinAppleOperationMap'));
});

test('original strict diagnostics still reject incompatible native parameters and results', async () => {
  const argumentsResult = await compilation("import {apple} from 'hanlin:runtime'; await apple.invoke('fixture.lookup', {query: 42});");
  assert.equal(argumentsResult.succeeded, false);
  assert.equal(argumentsResult.javaScript, null);
  assert.ok(argumentsResult.diagnostics.some(value => value.code === 2322 || value.code === 2345));
  const result = await compilation("import {apple} from 'hanlin:runtime'; const result = await apple.invoke('fixture.lookup', {query: 'x'}); export const count: string = result.count;");
  assert.equal(result.succeeded, false);
  assert.ok(result.diagnostics.some(value => value.code === 2322));
});

test('type overlays are virtual, content-addressed and tied to the actual SDK module', () => {
  const options = {root: path.resolve('fixture'), declarations: declarationFixture};
  const first = appleTypeOverlays(options);
  const same = appleTypeOverlays(options);
  const changed = appleTypeOverlays({...options, declarations: declarationFixture.replace('count: number', 'count: string')});
  assert.deepEqual(first, same);
  assert.notEqual(first[0].file, changed[0].file);
  assert.notEqual(first[0].version, changed[0].version);
  const moduleA = appleTypeOverlays({...options, appleModule: path.resolve('sdk-a/apple-services.d.ts')});
  const moduleB = appleTypeOverlays({...options, appleModule: path.resolve('sdk-b/apple-services.d.ts')});
  assert.notEqual(moduleA[0].version, moduleB[0].version);
  assert.match(moduleA[1].text, /interface AppleNativeServices/);
  assert.throws(() => appleTypeOverlays({...options, declarations: {}}), /must be text/);
});

test('JavaScriptCore type overlay preserves synchronous native results', () => {
  const overlays = appleTypeOverlays({root: path.resolve('fixture'),
    declarations: declarationFixture, synchronousGlobal: true});
  const global = overlays.find(value => value.file.endsWith('jsc.d.ts'));
  assert.match(global.text, /declare const apple/);
  assert.match(global.text, /schemaRevision\?: number/);
  assert.ok(!global.text.includes('Promise<'));
});
