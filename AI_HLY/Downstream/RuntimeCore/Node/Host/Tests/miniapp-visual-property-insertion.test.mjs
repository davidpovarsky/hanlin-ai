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
const prefix = "import {Label, Required} from '@property-insertion/components';\n";

// Type-only fixture declarations consumed by the complete ORIGINAL service.
// These tests execute source inspection/proposals, never authored MiniApp code.
async function fixture(t, engine = 'expo') {
  // Observe the canonical compiler path, including macOS /tmp and /var aliases.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-property-insertion-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const packageName = '@property-insertion/components';
  const pkg = path.join(sdkRoot, 'tooling/node_modules', packageName);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({
    name: packageName, version: '1.0.0-fixture', types: 'index.d.ts'
  }));
  await fs.writeFile(path.join(pkg, 'index.d.ts'), [
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {}',
    'interface ElementChildrenAttribute { children: {}; } } }',
    'export declare function Label(props: { title?: string; count?: number; enabled?: boolean;',
    'mode?: "compact" | "expanded"; onAction?: (value: number) => void; data?: {title: string};',
    'children?: unknown; unresolved?: any; }): JSX.Element;',
    'export declare function Required(props: {title: string; count?: number}): JSX.Element;',
    'export declare function importedHandler(value: number): void;',
    'export declare class Layout { text: string; }'
  ].join('\n'));
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[packageName]: '1.0.0-fixture'}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({
    name: 'Property insertion fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine
  }));
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'property-insertion-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve'}, files: [file]
  }));
  await fs.writeFile(path.join(project, file), 'export const originalSavedSource = true;\n');
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source,
    position: engine === 'expo' ? source.lastIndexOf('<Label') + 2 : source.lastIndexOf('layout.text') + 2,
    version: 9, includeVisualPropertyInsertion: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {query, project, sdkRoot, pkg, file};
}

function property(response, name) {
  const snapshot = response.visualPropertyInsertion;
  assert.equal(snapshot?.status, 'supported', JSON.stringify(snapshot));
  const result = snapshot.bindings.properties.find(value => value.name === name);
  assert.ok(result, 'missing available property: ' + name);
  return result;
}
const capability = (response, target) => response.visualPropertyInsertion.capabilities.find(value => value.propertyID === target.id);
const edit = (response, target, input) => {
  const metadata = response.visualPropertyInsertion.bindings;
  return {schemaVersion: 1, version: metadata.version, sourceSHA256: metadata.sourceSHA256,
    manifestSHA256: metadata.manifestSHA256, appleTypesSHA256: metadata.appleTypesSHA256, propertyID: target.id, ...input};
};
const literal = value => ({mode: 'literal', literalKind: typeof value, value});
const named = (target, name) => {
  const candidate = target.candidates.find(value => value.name === name);
  assert.ok(candidate, 'missing original candidate: ' + name);
  return candidate;
};
const proposal = response => {
  assert.equal(response.visualPropertyInsertionEdit?.status, 'proposed', JSON.stringify(response.visualPropertyInsertionEdit));
  return response.visualPropertyInsertionEdit;
};

test('missing properties come from original props and omit existing attributes, children and unresolved types', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Label count={1}>kept child</Label>;';
  const response = await f.query(source);
  const title = property(response, 'title');
  assert.equal(title.length, 0);
  assert.equal(title.start, source.indexOf('count={1}') + 'count={1}'.length);
  assert.equal(title.expectedText, '');
  assert.equal(capability(response, title).required, false);
  assert.deepEqual(capability(response, property(response, 'mode')).choices, ['compact', 'expanded']);
  assert.ok(!response.visualPropertyInsertion.bindings.properties.some(value => ['count', 'children', 'unresolved'].includes(value.name)));
  assert.ok(response.visualPropertyInsertion.unsupportedProperties.some(value => value.name === 'children' && value.reasonCode === 'CHILDREN_NOT_INSERTABLE'));
  assert.ok(response.visualPropertyInsertion.unsupportedProperties.some(value => value.name === 'unresolved' && value.reasonCode === 'UNRESOLVED_BINDING_TYPE'));
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const originalSavedSource = true;\n');
});

test('literal insertion uses the original attribute factory for Unicode strings, numbers, booleans and enums', async t => {
  const f = await fixture(t), source = prefix + 'const note = "😀 e\u0301";\r\nconst view = <Label />;';
  const response = await f.query(source);
  for (const [name, value] of [['title', 'שלום "world"\n😀'], ['count', -2.5], ['enabled', false], ['mode', 'compact']]) {
    const target = property(response, name);
    const result = await f.query(source, {visualPropertyInsertionEdit: edit(response, target, literal(value))});
    const accepted = proposal(result);
    assert.equal(accepted.start, target.start);
    assert.equal(accepted.length, 0);
    assert.equal(accepted.expectedText, '');
    assert.equal(accepted.value, value);
    assert.ok(accepted.replacement.startsWith(' ' + name + '={'));
    assert.equal(accepted.source, source.slice(0, target.start) + accepted.replacement + source.slice(target.start));
    assert.equal(accepted.sourceSHA256, digest(accepted.source));
    assert.deepEqual(result.diagnostics, response.diagnostics);
  }
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const originalSavedSource = true;\n');
});

test('named property insertion reuses imported aliases, handler assignability and safe lexical candidates', async t => {
  const f = await fixture(t);
  await fs.writeFile(path.join(f.project, 'state.ts'), 'export const title: string = "from state";\n');
  const source = prefix + [
    "import {title} from './state';",
    "import {importedHandler} from '@property-insertion/components';",
    "import type {importedHandler as typeOnlyHandler} from '@property-insertion/components';",
    'const unsafe: any = "no"; const unknown: unknown = "no";',
    'function wrong(value: string): void {}',
    'const view = <Label/>;',
    'const future = "later";'
  ].join('\n');
  const response = await f.query(source);
  const title = property(response, 'title'), handler = property(response, 'onAction');
  assert.deepEqual(title.candidates.map(value => value.name), ['title']);
  assert.deepEqual(handler.candidates.map(value => value.name), ['importedHandler']);
  for (const [target, name] of [[title, 'title'], [handler, 'importedHandler']]) {
    const candidate = named(target, name);
    const accepted = proposal(await f.query(source, {visualPropertyInsertionEdit:
      edit(response, target, {mode: 'binding', candidateID: candidate.id})}));
    assert.equal(accepted.replacement, ' ' + target.name + '={' + name + '}');
    assert.equal(accepted.candidateID, candidate.id);
  }
  await fs.writeFile(path.join(f.project, 'state.ts'), 'export const title: number = 42;\n');
  const stale = await f.query(source, {visualPropertyInsertionEdit:
    edit(response, title, {mode: 'binding', candidateID: named(title, 'title').id})});
  assert.equal(stale.visualPropertyInsertionEdit.code, 'MINIAPP_PROPERTY_UNSUPPORTED_BINDING');
});

test('one zero-length attribute insertion preserves both JSX forms, whitespace and child content', async t => {
  const f = await fixture(t);
  for (const jsx of ['<Label/>', '<Label></Label>', '<Label count={1}\r\n  >existing child</Label>']) {
    const source = prefix + 'const view = ' + jsx + ';';
    const response = await f.query(source), target = property(response, 'title');
    const accepted = proposal(await f.query(source, {visualPropertyInsertionEdit: edit(response, target, literal('added'))}));
    assert.equal(accepted.replacement, ' title={"added"}');
    assert.equal(accepted.source.slice(0, target.start), source.slice(0, target.start));
    assert.equal(accepted.source.slice(target.start + accepted.replacement.length), source.slice(target.start));
    assert.equal(accepted.source.replace(accepted.replacement, ''), source);
  }
});

test('missing required property can be explicitly added and original diagnostics are restored after analysis', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Required/>;';
  const extra = {position: source.indexOf('<Required') + 2};
  const before = await f.query(source, extra), target = property(before, 'title');
  assert.equal(capability(before, target).required, true);
  assert.ok(before.diagnostics.length > 0, 'the missing required property must be an actual compiler error');
  const response = await f.query(source, {...extra, visualPropertyInsertionEdit: edit(before, target, literal('required value'))});
  assert.equal(proposal(response).replacement, ' title={"required value"}');
  assert.deepEqual(response.diagnostics, before.diagnostics, 'the proposal must not replace the current source snapshot');
});

test('property creation preserves rejection for spreads, duplicate attributes, incomplete JSX and local components', async t => {
  const f = await fixture(t);
  for (const [body, code, marker] of [
    ['const values = {}; const view = <Label {...values}/>;', 'JSX_SPREAD', '<Label'],
    ['const view = <Label count={1} count={2}/>;', 'DUPLICATE_ATTRIBUTE', '<Label'],
    ['const view = <Label', 'INCOMPLETE_ELEMENT', '<Label'],
    ['function Local(props: {title?: string}) { return <Label/>; } const view = <Local/>;', 'UNVERIFIED_COMPONENT', '<Local']
  ]) {
    const source = prefix + body;
    const response = await f.query(source, {position: source.lastIndexOf(marker) + 2});
    assert.equal(response.visualPropertyInsertion.status, 'unsupported');
    assert.equal(response.visualPropertyInsertion.reasonCode, code);
    assert.deepEqual(response.visualPropertyInsertion.capabilities, []);
  }
});

test('property insertion rejects malformed requests, unsupported values and arbitrary candidate source', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Label/>;';
  const before = await f.query(source), title = property(before, 'title'), mode = property(before, 'mode');
  const base = edit(before, title, literal('safe'));
  for (const [request, code] of [
    [{...base, replacement: ' bad={execute()}'}, 'MINIAPP_PROPERTY_INVALID_EDIT'],
    [{...base, candidateID: 'invented'}, 'MINIAPP_PROPERTY_INVALID_EDIT'],
    [{...base, mode: 'binding', literalKind: undefined, value: undefined}, 'MINIAPP_PROPERTY_INVALID_EDIT'],
    [edit(before, mode, literal('unsupported')), 'MINIAPP_PROPERTY_INVALID_VALUE'],
    [edit(before, title, literal(42)), 'MINIAPP_PROPERTY_INVALID_VALUE'],
    [edit(before, property(before, 'count'), literal(Infinity)), 'MINIAPP_PROPERTY_INVALID_VALUE'],
    [edit(before, title, {mode: 'binding', candidateID: 'execute()'}), 'MINIAPP_PROPERTY_UNSUPPORTED_BINDING']
  ]) {
    assert.equal((await f.query(source, {visualPropertyInsertionEdit: request})).visualPropertyInsertionEdit.code, code);
  }
  for (const other of [{visualEdit: {}}, {visualBindingEdit: {}}])
    await assert.rejects(f.query(source, {...other, visualPropertyInsertionEdit: base}), /one visual edit/);
  await assert.rejects(f.query(source, {includeVisualPropertyInsertion: 'true'}), /insertion request.*boolean/);
});

test('insertion reauthenticates source revision, exact bytes, SDK and still-missing property identity', async t => {
  const f = await fixture(t), source = prefix + 'const note = "é"; const view = <Label/>;';
  const before = await f.query(source), target = property(before, 'title'), request = edit(before, target, literal('x'));
  for (const [change, code] of [
    [{version: 10}, 'MINIAPP_PROPERTY_STALE_SOURCE'],
    [{sourceSHA256: digest(source.normalize('NFD'))}, 'MINIAPP_PROPERTY_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'MINIAPP_PROPERTY_STALE_SDK'],
    [{appleTypesSHA256: '0'.repeat(64)}, 'MINIAPP_PROPERTY_STALE_SDK'],
    [{propertyID: '0'.repeat(64)}, 'MINIAPP_PROPERTY_UNSUPPORTED_TARGET']
  ])
    assert.equal((await f.query(source, {visualPropertyInsertionEdit: {...request, ...change}})).visualPropertyInsertionEdit.code, code);
  const changed = source.replace('<Label/>', '<Label title="now present"/>');
  const current = await f.query(changed);
  assert.ok(!current.visualPropertyInsertion.bindings.properties.some(value => value.name === 'title'));
  assert.equal((await f.query(changed, {visualPropertyInsertionEdit: request})).visualPropertyInsertionEdit.code,
    'MINIAPP_PROPERTY_STALE_SOURCE');
});

test('zero-span proposals preserve unrelated shifted diagnostics and reject a new identical error at another span', async t => {
  const f = await fixture(t);
  const source = prefix + 'const emoji = "😀"; const view = <Label/>; const unrelated: number = "existing error";';
  const before = await f.query(source), target = property(before, 'title');
  const accepted = await f.query(source, {visualPropertyInsertionEdit: edit(before, target, literal('next'))});
  proposal(accepted);
  assert.deepEqual(accepted.diagnostics, before.diagnostics);
  assert.ok(accepted.diagnostics.some(value => value.code === 'TS2322'));

  const annotated = prefix + [
    '// @ts-expect-error',
    'const alreadyUnused = 1;',
    '// @ts-expect-error',
    'const view = <Required/>;'
  ].join('\n');
  const extra = {position: annotated.indexOf('<Required') + 2};
  const initial = await f.query(annotated, extra), missing = property(initial, 'title');
  assert.equal(initial.diagnostics.filter(value => value.code === 'TS2578').length, 1);
  const rejected = await f.query(annotated, {...extra, visualPropertyInsertionEdit: edit(initial, missing, literal('fixes required'))});
  assert.equal(rejected.visualPropertyInsertionEdit.code, 'MINIAPP_PROPERTY_NEW_DIAGNOSTICS');
  assert.match(rejected.visualPropertyInsertionEdit.message, /Unused '@ts-expect-error'/);
  assert.deepEqual(rejected.diagnostics, initial.diagnostics);
});

test('insertion restores original source and snapshot generation when original proposal analysis fails', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Label/>;';
  const before = await f.query(source), target = property(before, 'title');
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
          if (current() !== source) { threw = true; throw new Error('deliberate original insertion diagnostic failure'); }
          return program.getSemanticDiagnostics(...args);
        };
      }});
    }});
  }};
  await assert.rejects(f.query(source, {visualPropertyInsertionEdit: edit(before, target, literal('value'))}, instrumented),
    /deliberate original insertion diagnostic failure/);
  assert.equal(threw, true);
  assert.equal(restored, source);
  assert.equal(restoredVersion, '9:binding-2');
  assert.equal(await fs.readFile(sourceFile, 'utf8'), 'export const originalSavedSource = true;\n');
});

test('missing-property enumeration is opt-in, absent from outline, and unavailable for NativeScript', async t => {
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
  const source = prefix + 'const view = <Label/>;';
  const disabled = await f.query(source, {includeVisualPropertyInsertion: false, includeComponentOutline: true}, instrumented);
  assert.equal(Object.hasOwn(disabled, 'visualPropertyInsertion'), false);
  assert.equal(disabled.componentOutline.nodes.length, 1);
  assert.equal(scopes, 0);
  property(await f.query(source, {}, instrumented), 'title');
  assert.ok(scopes > 0);
  const ns = await fixture(t, 'nativescript');
  const unsupported = await ns.query("import {Layout} from '@property-insertion/components'; const layout = new Layout(); layout.text = 'original';");
  assert.equal(unsupported.visualPropertyInsertion.status, 'unsupported');
  assert.equal(unsupported.visualPropertyInsertion.reasonCode, 'EXPO_ONLY');
});
