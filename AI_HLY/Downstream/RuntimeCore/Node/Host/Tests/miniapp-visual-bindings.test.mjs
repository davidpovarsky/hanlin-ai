import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import os from 'node:os';
import path from 'node:path';
import {inspectMiniAppSource} from '../miniapp-authoring.mjs';

const require = createRequire(import.meta.url);
const compiler = require(process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript');
const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
const expo = "import {Label} from '@bindings/components';\n";

// Type-only SDK fixture, resolved through the complete ORIGINAL authoring
// service. These checks do not execute user source or substitute a native/UI gate.
async function fixture(t, engine = 'expo') {
  // Observe the canonical compiler path, including macOS /tmp and /var aliases.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-visual-bindings-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const packageName = '@bindings/components', pkg = path.join(sdkRoot, 'tooling/node_modules', packageName);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name: packageName, version: '1.0.0-fixture', types: 'index.d.ts'}));
  await fs.writeFile(path.join(pkg, 'index.d.ts'), engine === 'expo' ? [
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {} } }',
    'export declare function Label(props: {title?: string; count?: number; enabled?: boolean; onAction?: (value: number) => void; data?: {title: string}}): JSX.Element;',
    'export declare function importedHandler(value: number): void;'
  ].join('\n') : [
    'export declare class StackLayout { padding: number; text: string; readonly readOnly: number;',
    'get getOnly(): number; onAction: (value: number) => void; }'
  ].join('\n'));
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[packageName]: '1.0.0-fixture'}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({name: 'Bindings fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine}));
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'bindings-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({compilerOptions: {
    strict: true, target: 'ES2022', jsx: 'preserve'}, files: [file]}));
  await fs.writeFile(path.join(project, file), 'export const retainedSource = true;\n');
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source,
    position: engine === 'expo' ? source.lastIndexOf('<Label') + 2 : source.lastIndexOf('layout.') + 2,
    version: 7, includeVisualBindings: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {query, project, sdkRoot, pkg, file};
}
const property = (response, name) => {
  assert.equal(response.visualBindings?.status, 'supported', JSON.stringify(response.visualBindings));
  const result = response.visualBindings.properties.find(value => value.name === name);
  assert.ok(result, 'missing property: ' + name);
  return result;
};
const request = (snapshot, target, candidate) => ({
  schemaVersion: 1, version: snapshot.version, sourceSHA256: snapshot.sourceSHA256,
  manifestSHA256: snapshot.manifestSHA256, appleTypesSHA256: snapshot.appleTypesSHA256,
  propertyID: target.id, candidateID: candidate.id
});
const named = (target, name) => {
  const candidate = target.candidates.find(value => value.name === name);
  assert.ok(candidate, 'missing candidate ' + name + ': ' + target.candidates.map(value => value.name).join(','));
  return candidate;
};

test('bindings use original concrete types for values and event handlers', async t => {
  const f = await fixture(t);
  const source = expo + [
    'const title = "שלום"; const count = 4; const enabled = true;',
    'function handle(value: number): void {}',
    'function wrong(value: string): void {}',
    'const view = <Label title="initial" count={0} enabled onAction={() => {}}/>;'
  ].join('\n');
  const response = await f.query(source);
  const title = property(response, 'title'), count = property(response, 'count');
  assert.deepEqual(title.candidates.map(value => value.name), ['title']);
  assert.deepEqual(count.candidates.map(value => value.name), ['count']);
  const handler = named(property(response, 'onAction'), 'handle');
  assert.equal(handler.kind, 'handler');
  assert.equal(handler.replacement, '{handle}');
  assert.ok(!property(response, 'onAction').candidates.some(value => value.name === 'wrong'));
  assert.equal(named(property(response, 'enabled'), 'enabled').replacement, '={enabled}');
  assert.equal(response.visual.unsupportedProperties.find(value => value.name === 'onAction').reasonCode, 'DYNAMIC_EXPRESSION');
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const retainedSource = true;\n');
});

test('bindings exclude any, unknown, nested any, type-only imports and unsafe lexical values', async t => {
  const f = await fixture(t);
  const source = expo + [
    "import type {importedHandler} from '@bindings/components';",
    'const shadowed = "outer"; const unsafe: any = "x"; const unresolved: unknown = "x";',
    'const unsafeObject: {title: any} = {title: 1}; const safeObject = {title: "ok"};',
    '{ const hidden = "block"; }',
    'function render() {',
    ' const shadowed = 3; let uninitialized: string; const ready = "ready";',
    ' const view = <Label title="initial" data={{title: "x"}} onAction={() => {}}/>;',
    ' const future = "later"; return view;',
    '}'
  ].join('\n');
  const response = await f.query(source);
  assert.deepEqual(property(response, 'title').candidates.map(value => value.name), ['ready']);
  assert.deepEqual(property(response, 'data').candidates.map(value => value.name), ['safeObject']);
  assert.ok(!property(response, 'onAction').candidates.some(value => value.name === 'importedHandler'));
});

test('bindings accept destructured state and current dynamic references without declaring state', async t => {
  const f = await fixture(t);
  const source = expo + [
    'const [title, count]: [string, number] = ["state", 4];',
    'function handle(value: number): void {}',
    'const view = <Label title={title} count={count} onAction={handle}/>;'
  ].join('\n');
  const response = await f.query(source);
  assert.equal(property(response, 'title').currentName, 'title');
  assert.equal(named(property(response, 'title'), 'title').replacement, '{title}');
  assert.equal(property(response, 'onAction').currentName, 'handle');
  assert.equal(named(property(response, 'onAction'), 'handle').kind, 'handler');
});

test('binding proposal preserves UTF16 bytes, unrelated diagnostics, original snapshot and saved source', async t => {
  const f = await fixture(t);
  const source = expo + 'const emoji = "😀"; const café = "e\u0301";\n'
    + 'const view = <Label title="é"/>; const unrelated: number = "existing error";';
  const before = await f.query(source);
  const target = property(before, 'title'), candidate = named(target, 'café');
  assert.equal(target.start, source.indexOf('"é"'));
  const response = await f.query(source, {visualBindingEdit: request(before.visualBindings, target, candidate)});
  const edit = response.visualBindingEdit;
  assert.equal(edit.status, 'proposed', JSON.stringify(edit));
  assert.equal(edit.start, target.start);
  assert.equal(edit.expectedText, '"é"');
  const expected = source.slice(0, target.start) + '{café}' + source.slice(target.start + target.length);
  assert.equal(edit.source, expected);
  assert.equal(edit.sourceSHA256, digest(expected));
  assert.deepEqual(response.diagnostics, before.diagnostics, 'temporary compiler overlay must restore original positions');
  assert.ok(response.diagnostics.some(value => value.code === 'TS2322'));
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const retainedSource = true;\n');
});

test('binding proposal rejects new identical errors at a different original compiler span', async t => {
  const f = await fixture(t);
  const source = expo + [
    'const title = "valid";',
    '// @ts-expect-error',
    'const alreadyUnused = 1;',
    '// @ts-expect-error',
    'const view = <Label title={123}/>;'
  ].join('\n');
  const before = await f.query(source);
  assert.equal(before.diagnostics.filter(value => value.code === 'TS2578').length, 1);
  const target = property(before, 'title'), candidate = named(target, 'title');
  const response = await f.query(source, {visualBindingEdit: request(before.visualBindings, target, candidate)});
  assert.equal(response.visualBindingEdit.status, 'rejected');
  assert.equal(response.visualBindingEdit.code, 'MINIAPP_BINDING_NEW_DIAGNOSTICS');
  assert.match(response.visualBindingEdit.message, /Unused '@ts-expect-error'/);
  assert.deepEqual(response.diagnostics, before.diagnostics, 'rejection must restore the original source and error location');
});

test('binding proposal reauthenticates source revision, SDK manifest and Apple types', async t => {
  const f = await fixture(t), source = expo + 'const title = "next"; const view = <Label title="old"/>;';
  const before = await f.query(source), target = property(before, 'title'), candidate = named(target, 'title');
  const edit = request(before.visualBindings, target, candidate);
  for (const [change, code] of [
    [{version: 8}, 'MINIAPP_BINDING_STALE_SOURCE'],
    [{sourceSHA256: digest(source.normalize('NFD') + ' ')}, 'MINIAPP_BINDING_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'MINIAPP_BINDING_STALE_SDK'],
    [{appleTypesSHA256: '0'.repeat(64)}, 'MINIAPP_BINDING_STALE_SDK']
  ]) {
    assert.equal((await f.query(source, {visualBindingEdit: {...edit, ...change}})).visualBindingEdit.code, code);
  }
});

test('binding proposal rechecks an imported project value when its type changes on disk', async t => {
  const f = await fixture(t), state = path.join(f.project, 'state.ts');
  await fs.writeFile(state, 'export const title: string = "next";\n');
  const source = expo + "import {title} from './state';\nconst view = <Label title=\"old\"/>;";
  const before = await f.query(source), target = property(before, 'title'), candidate = named(target, 'title');
  await fs.writeFile(state, 'export const title: number = 42;\n');
  const response = await f.query(source, {visualBindingEdit: request(before.visualBindings, target, candidate)});
  assert.equal(property(response, 'title').id, target.id, 'original SDK/property identity remains unchanged');
  assert.ok(!property(response, 'title').candidates.some(value => value.name === 'title'));
  assert.equal(response.visualBindingEdit.code, 'MINIAPP_BINDING_UNSUPPORTED_TARGET');
});

test('NativeScript bindings retain original writable-property policy and assignment printer', async t => {
  const f = await fixture(t, 'nativescript');
  const prefix = "import {StackLayout} from '@bindings/components';\nconst next = 8; const layout = new StackLayout();\n";
  const source = prefix + 'layout.padding = 1;';
  const before = await f.query(source), target = property(before, 'padding'), candidate = named(target, 'next');
  assert.equal(candidate.replacement, 'next');
  const response = await f.query(source, {visualBindingEdit: request(before.visualBindings, target, candidate)});
  assert.equal(response.visualBindingEdit.status, 'proposed', JSON.stringify(response.visualBindingEdit));
  assert.equal(response.visualBindingEdit.source, prefix + 'layout.padding = next;');
  for (const key of ['readOnly', 'getOnly']) {
    const readonly = (await f.query(prefix + 'layout.' + key + ' = 1;')).visualBindings;
    assert.deepEqual(readonly.properties, []);
    assert.equal(readonly.unsupportedProperties[0].reasonCode, 'READ_ONLY_PROPERTY');
  }
});

test('binding inspection preserves spread, duplicate and non-MiniApp rejection', async t => {
  const f = await fixture(t);
  const spread = await f.query(expo + 'const title = "x"; const props = {title}; const view = <Label {...props}/>;');
  assert.equal(spread.visualBindings.status, 'unsupported');
  assert.equal(spread.visualBindings.reasonCode, 'JSX_SPREAD');
  const duplicate = await f.query(expo + 'const title = "x"; const view = <Label title="a" title="b"/>;');
  assert.deepEqual(duplicate.visualBindings.properties, []);
  assert.ok(duplicate.visualBindings.unsupportedProperties.every(value => value.reasonCode === 'DUPLICATE_ATTRIBUTE'));
  const runtime = await fixture(t, 'nativescript');
  const unsupported = await runtime.query('const value = 1;', {position: 0, runtimeKind: 'typeScript'});
  assert.equal(unsupported.visualBindings.status, 'unsupported');
  assert.equal(unsupported.visualBindings.reasonCode, 'UNSUPPORTED_ENGINE');
});

test('binding candidate IDs reject arbitrary code and malformed or combined edit requests', async t => {
  const f = await fixture(t), source = expo + 'const title = "next"; const view = <Label title="old"/>;';
  const before = await f.query(source), target = property(before, 'title'), candidate = named(target, 'title');
  const edit = request(before.visualBindings, target, candidate);
  assert.equal((await f.query(source, {visualBindingEdit: {...edit, replacement: '{danger()}'}}))
    .visualBindingEdit.code, 'MINIAPP_BINDING_INVALID_EDIT');
  assert.equal((await f.query(source, {visualBindingEdit: {...edit, candidateID: 'danger()'}}))
    .visualBindingEdit.code, 'MINIAPP_BINDING_UNSUPPORTED_TARGET');
  await assert.rejects(f.query(source, {visualBindingEdit: edit, visualEdit: {}}), /one visual edit/);
  await assert.rejects(f.query(source, {includeVisualBindings: 'true'}), /bindings request.*boolean/);
});

test('binding collection is opt-in and component outline never enumerates binding candidates', async t => {
  const f = await fixture(t);
  let scopes = 0;
  const instrumented = {...compiler, createLanguageService(host) {
    const service = compiler.createLanguageService(host);
    return new Proxy(service, {get(target, key) {
      if (key !== 'getProgram') return Reflect.get(target, key);
      return () => {
        const program = target.getProgram();
        return new Proxy(program, {get(actual, name) {
          if (name !== 'getTypeChecker') return Reflect.get(actual, name);
          return () => new Proxy(actual.getTypeChecker(), {get(checker, member) {
            if (member !== 'getSymbolsInScope') return Reflect.get(checker, member);
            return (...args) => { scopes += 1; return checker.getSymbolsInScope(...args); };
          }});
        }});
      };
    }});
  }};
  const source = expo + 'const title = "next"; const view = <Label title="old"/>;';
  const disabled = await f.query(source, {includeVisualBindings: false, includeComponentOutline: true}, instrumented);
  assert.equal(Object.hasOwn(disabled, 'visualBindings'), false);
  assert.equal(disabled.componentOutline.nodes.length, 1);
  assert.equal(scopes, 0);
  const enabled = await f.query(source, {}, instrumented);
  assert.ok(named(property(enabled, 'title'), 'title'));
  assert.equal(scopes, 1);
});

test('a failed original proposal analysis restores source and snapshot generation before disposal', async t => {
  const f = await fixture(t), source = expo + 'const title = "next"; const view = <Label title="old"/>;';
  const before = await f.query(source), target = property(before, 'title'), candidate = named(target, 'title');
  let restored, restoredVersion, threw = false;
  const sourceFile = path.join(f.project, f.file);
  const instrumented = {...compiler, createLanguageService(host) {
    const service = compiler.createLanguageService(host);
    const current = () => { const value = host.getScriptSnapshot(sourceFile); return value.getText(0, value.getLength()); };
    return new Proxy(service, {get(actual, key) {
      if (key === 'dispose') return () => {
        restored = current(); restoredVersion = host.getScriptVersion(sourceFile); actual.dispose();
      };
      if (key !== 'getProgram') return Reflect.get(actual, key);
      return () => new Proxy(actual.getProgram(), {get(program, name) {
        if (name !== 'getSemanticDiagnostics') return Reflect.get(program, name);
        return (...args) => {
          if (current() !== source) { threw = true; throw new Error('deliberate original proposal diagnostic failure'); }
          return program.getSemanticDiagnostics(...args);
        };
      }});
    }});
  }};
  await assert.rejects(f.query(source, {visualBindingEdit: request(before.visualBindings, target, candidate)}, instrumented),
    /deliberate original proposal diagnostic failure/);
  assert.equal(threw, true);
  assert.equal(restored, source);
  assert.equal(restoredVersion, '7:binding-2');
  assert.equal(await fs.readFile(sourceFile, 'utf8'), 'export const retainedSource = true;\n');
});
