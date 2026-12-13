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
const prefix = "import {Stack} from '@hanlin/expo-ui';\n";
const saved = 'export const originalSavedSource = true;\n';

// Public SDK declaration fixtures are consumed by the complete ORIGINAL
// language service. Authored project code is never evaluated by these tests.
async function fixture(t, engine = 'expo', {mixedChildren = false, publicExports = false} = {}) {
  // Observe the canonical compiler path, including macOS /tmp and /var aliases.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-composition-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const versions = {'@hanlin/expo-ui': '1.0.0-fixture', '@composition/parent': '1.0.0-fixture'};
  await fs.mkdir(project, {recursive: true});
  const declarations = [
    'declare global { namespace JSX { interface Element { readonly originalElement: unique symbol; }',
    'interface IntrinsicAttributes {} interface ElementChildrenAttribute { children: {}; } } }',
    'export declare function Stack(props: {children?: '
      + (mixedChildren ? 'JSX.Element | string | undefined | (JSX.Element | string | undefined)[]'
        : 'JSX.Element | JSX.Element[] | string') + '; label?: string}): JSX.Element;',
    'export declare function Child(props: {title: string; count?: number}): JSX.Element;',
    'export declare function Leaf(props: {label?: string}): JSX.Element;',
    'export declare function HandlerChild(props: {onAction: (value: number) => void; data: {title: string}}): JSX.Element;',
    'export declare function ContentChild(props: {children: string}): JSX.Element;',
    'export declare function StrictChild(props: {children: JSX.Element}): JSX.Element;',
    'export declare function UnknownChild(props: {data: any}): JSX.Element;',
    'export declare function VoidParent(props: {label?: string}): JSX.Element;',
    'export declare function TextParent(props: {children?: string}): JSX.Element;',
    'export declare function Generic<T>(props: {value: T}): JSX.Element;',
    'export declare function Overloaded(props: {a: string}): JSX.Element;',
    'export declare function Overloaded(props: {b: number}): JSX.Element;',
    'export declare function helper(): void;',
    'export declare class ConstructorOnly { title: string; }',
    'export declare function importedHandler(value: number): void;'
  ].join('\n');
  for (const [name, version] of Object.entries(versions)) {
    const pkg = path.join(sdkRoot, 'tooling/node_modules', name);
    await fs.mkdir(pkg, {recursive: true});
    await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name, version, types: 'index.d.ts',
      ...(publicExports && name === '@hanlin/expo-ui' ? {exports: {'.': './index.d.ts'}} : {})}));
    await fs.writeFile(path.join(pkg, 'index.d.ts'), name === '@hanlin/expo-ui' ? declarations
      : 'export declare function Parent(props: {children?: JSX.Element | JSX.Element[]}): JSX.Element;');
  }
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: versions}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({
    name: 'Composition fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine
  }));
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'composition-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve',
      ...(publicExports ? {module: 'ESNext', moduleResolution: 'Bundler'} : {})}, files: [file]
  }));
  await fs.writeFile(path.join(project, file), saved);
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, position: Math.max(0, source.lastIndexOf('<Stack') + 2),
    version: 9, includeVisualComposition: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {root, project, sdkRoot, file, query};
}

function component(response, name) {
  const snapshot = response.visualComposition;
  assert.equal(snapshot?.status, 'supported', JSON.stringify(snapshot));
  const value = snapshot.components.find(item => item.name === name);
  assert.ok(value, 'Missing original SDK component: ' + name);
  return value;
}
async function select(f, source, name = 'Child', extra = {}, selectedCompiler = compiler) {
  const response = await f.query(source, extra, selectedCompiler);
  const selected = component(response, name);
  const detailed = await f.query(source, {...extra, compositionComponentID: selected.id}, selectedCompiler);
  return {response, selected, detailed};
}
const detail = response => {
  assert.equal(response.visualComposition?.detail?.status, 'supported', JSON.stringify(response.visualComposition?.detail));
  return response.visualComposition.detail;
};
function request(response, values = {}, content) {
  const snapshot = response.visualComposition, selected = detail(response);
  return {schemaVersion: 1, version: snapshot.context.version, sourceSHA256: snapshot.context.sourceSHA256,
    manifestSHA256: snapshot.context.manifestSHA256, appleTypesSHA256: snapshot.context.appleTypesSHA256,
    componentID: selected.componentID, detailID: selected.id,
    inputs: selected.fields.bindings.properties.map(property => ({propertyID: property.id,
      ...(values[property.name] ?? {mode: 'literal', literalKind: 'string', value: 'new'})})),
    ...(content !== undefined ? {content} : {})};
}
const literal = value => ({mode: 'literal', literalKind: typeof value, value});
const proposal = response => {
  assert.equal(response.visualCompositionEdit?.status, 'proposed', JSON.stringify(response.visualCompositionEdit));
  const value = response.visualCompositionEdit;
  assert.equal(value.sourceSHA256, digest(value.source));
  return value;
};

test('catalog and import enumeration are opt-in and use original public JSX exports only', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack/>;';
  let scopes = 0, roots;
  const observed = {...compiler, createLanguageService(host) {
    roots = host.getScriptFileNames();
    const service = compiler.createLanguageService(host);
    return new Proxy(service, {get(actual, member) {
      if (member !== 'getProgram') return Reflect.get(actual, member);
      return () => new Proxy(actual.getProgram(), {get(program, key) {
        if (key !== 'getTypeChecker') return Reflect.get(program, key);
        return () => new Proxy(program.getTypeChecker(), {get(checker, name) {
          if (name !== 'getSymbolsInScope') return Reflect.get(checker, name);
          return (...args) => { scopes += 1; return checker.getSymbolsInScope(...args); };
        }});
      }});
    }});
  }};
  const disabled = await f.query(source, {includeVisualComposition: false, includeComponentOutline: true}, observed);
  assert.equal(Object.hasOwn(disabled, 'visualComposition'), false);
  assert.equal(disabled.componentOutline.nodes.length, 1);
  assert.equal(scopes, 0);
  assert.equal(roots.some(name => name.endsWith('/@hanlin/expo-ui/index.d.ts')), false);
  const enabled = await f.query(source, {}, observed);
  assert.equal(roots.some(name => name.endsWith('/@hanlin/expo-ui/index.d.ts')), true);
  const names = enabled.visualComposition.components.map(value => value.name);
  for (const name of ['Stack', 'Child', 'Leaf', 'HandlerChild', 'ContentChild']) assert.ok(names.includes(name));
  for (const name of ['Generic', 'Overloaded', 'helper', 'ConstructorOnly', 'importedHandler']) assert.ok(!names.includes(name));
  assert.equal(scopes, 0, 'catalog alone does not enumerate named property values');
  assert.equal(enabled.visualComposition.catalog.moduleName, '@hanlin/expo-ui');
});

test('original import producer and JSX factory compose a typed Unicode child without writing the project', async t => {
  const f = await fixture(t);
  const source = prefix + 'const emoji = "😀 e\u0301";\r\nconst view = <Stack label="keep" />;';
  const {detailed} = await select(f, source);
  const selected = detail(detailed);
  assert.equal(selected.importOperation, 'TypeScript.codefix.createImportAdder.addImportFromExportedSymbol');
  assert.ok(selected.imports.length > 0);
  assert.deepEqual(selected.fields.bindings.properties.map(value => value.name), ['title']);
  const input = request(detailed, {title: literal('שלום "child"\n😀')});
  const result = await f.query(source, {visualCompositionEdit: input});
  const accepted = proposal(result);
  assert.equal(accepted.childChange.kind, 'self-closing');
  assert.equal(accepted.childChange.expectedText, '/>');
  assert.equal(accepted.childChange.closingText, '</Stack>');
  assert.ok(accepted.source.includes('label="keep" >'));
  assert.ok(accepted.source.includes('<Child title={'));
  assert.ok(accepted.source.includes('const emoji = "😀 e\u0301";\r\n'));
  assert.equal(accepted.source.slice(accepted.caret - 1, accepted.caret + 5), '<Child');
  assert.deepEqual(result.diagnostics, detailed.diagnostics);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('existing aliases and namespaces preserve nested children and require no import mutation', async t => {
  // Mixed JSX children include empty comment expressions. The initial restricted
  // fixture produced a real relocated TS2322 and was correctly rejected.
  const f = await fixture(t, 'expo', {mixedChildren: true});
  for (const [imports, name] of [
    ["import {Stack, Child as Renamed} from '@hanlin/expo-ui';", 'Renamed'],
    ["import {Stack} from '@hanlin/expo-ui'; import * as UI from '@hanlin/expo-ui';", 'UI.Child']
  ]) {
    const source = imports + '\nconst view = <Stack>kept {/* comment 😀 */}<Stack /></Stack>;';
    const extra = {position: source.indexOf('<Stack>') + 2};
    const {detailed} = await select(f, source, 'Child', extra);
    assert.equal(detail(detailed).localName, name);
    assert.deepEqual(detail(detailed).imports, []);
    const accepted = proposal(await f.query(source, {...extra, visualCompositionEdit: request(detailed)}));
    assert.equal(accepted.childChange.kind, 'children');
    assert.ok(accepted.source.includes('kept {/* comment 😀 */}<Stack />'));
    assert.equal(accepted.source.replace(accepted.replacement, ''), source);
    assert.ok(accepted.source.includes('<' + name + ' title={"new"}'));
    assert.ok(accepted.childChange.replacement.includes('/>'));
  }
});

test('original import actions can add a public SDK module and can edit imports following the selected parent', async t => {
  // Model the retained original @hanlin/expo-ui export map and Bundler mode.
  // No host path alias or substitute import producer supplies the import.
  const f = await fixture(t, 'expo', {publicExports: true});
  for (const [source, marker] of [
    ["import {Parent} from '@composition/parent';\nconst view = <Parent/>;", '<Parent'],
    ["const view = <Stack/>;\nimport {Stack} from '@hanlin/expo-ui';", '<Stack']
  ]) {
    const extra = {position: source.indexOf(marker) + 2};
    const {detailed} = await select(f, source, 'Child', extra);
    const accepted = proposal(await f.query(source, {...extra, visualCompositionEdit: request(detailed)}));
    assert.ok(accepted.source.includes('@hanlin/expo-ui'));
    assert.equal(accepted.source.slice(accepted.caret - 1, accepted.caret + 5), '<Child');
    assert.deepEqual(accepted.imports, detail(detailed).imports);
  }
});

test('required handlers and objects use safe original bindings including imported project values', async t => {
  const f = await fixture(t);
  await fs.writeFile(path.join(f.project, 'state.ts'), 'export const data: {title: string} = {title: "saved"};\n');
  const source = prefix + [
    "import {data} from './state';",
    "import {importedHandler} from '@hanlin/expo-ui';",
    "import type {importedHandler as typeOnlyHandler} from '@hanlin/expo-ui';",
    'const unsafe: any = {}; const unknown: unknown = {};',
    'function wrong(value: string): void {}',
    'const view = <Stack/>;',
    'const future = {title: "later"};'
  ].join('\n');
  const {detailed} = await select(f, source, 'HandlerChild');
  const properties = detail(detailed).fields.bindings.properties;
  const data = properties.find(value => value.name === 'data');
  const handler = properties.find(value => value.name === 'onAction');
  assert.deepEqual(data.candidates.map(value => value.name), ['data']);
  assert.deepEqual(handler.candidates.map(value => value.name), ['importedHandler']);
  const input = request(detailed, {data: {mode: 'binding', candidateID: data.candidates[0].id},
    onAction: {mode: 'binding', candidateID: handler.candidates[0].id}});
  const accepted = proposal(await f.query(source, {visualCompositionEdit: input}));
  assert.ok(accepted.source.includes('data={data}'));
  assert.ok(accepted.source.includes('onAction={importedHandler}'));
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('required text children are explicit and unsupported required values remain unavailable', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack/>;';
  const {detailed} = await select(f, source, 'ContentChild');
  assert.equal(detail(detailed).content.required, true);
  const missing = await f.query(source, {visualCompositionEdit: request(detailed)});
  assert.equal(missing.visualCompositionEdit.code, 'MINIAPP_COMPOSITION_REQUIRED_CHILDREN');
  const accepted = proposal(await f.query(source, {visualCompositionEdit: request(detailed, {}, 'שלום <child> 😀')}));
  assert.ok(accepted.source.includes('<ContentChild>{"'));
  assert.ok(accepted.source.includes('</ContentChild>'));
  const catalog = await f.query(source);
  for (const name of ['StrictChild', 'UnknownChild']) {
    const response = await f.query(source, {compositionComponentID: component(catalog, name).id});
    assert.equal(response.visualComposition.detail.status, 'unsupported');
    assert.equal(response.visualComposition.detail.reasonCode, 'UNSUPPORTED_REQUIRED_VALUE');
  }
});

test('void, explicit, spread, duplicate, incomplete and foreign parents cannot accept a child edit', async t => {
  const f = await fixture(t);
  for (const [source, marker, reason] of [
    [prefix + 'const view = <Stack children="explicit"/>;', '<Stack', 'EXPLICIT_CHILDREN_PROPERTY'],
    [prefix + 'const values = {}; const view = <Stack {...values}/>;', '<Stack', 'JSX_SPREAD'],
    [prefix + 'const view = <Stack label="a" label="b"/>;', '<Stack', 'DUPLICATE_ATTRIBUTE'],
    [prefix + 'const view = <Stack', '<Stack', 'INCOMPLETE_JSX'],
    ["import {VoidParent} from '@hanlin/expo-ui'; const view = <VoidParent/>;", '<VoidParent', 'NO_TYPED_CHILD_SLOT'],
    ["import {TextParent} from '@hanlin/expo-ui'; const view = <TextParent/>;", '<TextParent', 'INCOMPATIBLE_CHILD_SLOT'],
    [prefix + 'function Local(props: {children?: JSX.Element}) {return <Stack/>;} const view = <Local/>;', '<Local', 'UNVERIFIED_COMPONENT']
  ]) {
    const response = await f.query(source, {position: source.lastIndexOf(marker) + 2});
    assert.equal(response.visualComposition.status, 'unsupported', source);
    assert.equal(response.visualComposition.reasonCode, reason, source);
    assert.deepEqual(response.visualComposition.components, []);
  }
});

test('name collisions, type-only imports and foreign original import edits cannot introduce unrelated code', async t => {
  const f = await fixture(t);
  for (const declaration of ['const Child = 1;', "import type {Child} from '@hanlin/expo-ui';"]) {
    const source = prefix + declaration + '\nconst view = <Stack/>;';
    const {detailed} = await select(f, source);
    assert.equal(detailed.visualComposition.detail.reasonCode, 'COMPONENT_NAME_CONFLICT');
  }
  const source = prefix + 'const view = <Stack/>;';
  const catalog = await f.query(source), selected = component(catalog, 'Child');
  for (const changes of [
    [{fileName: path.join(f.project, 'Other.tsx'), textChanges: [{span: {start: 0, length: 0}, newText: "import {Child} from '@hanlin/expo-ui';\n"}]}],
    [{fileName: path.join(f.project, f.file), textChanges: [{span: {start: source.indexOf('const view'), length: 0}, newText: 'execute();\n'}]}],
    [{fileName: path.join(f.project, f.file), textChanges: [{span: {start: 0, length: 0}, newText: "import {Child} from '/foreign/components';\n"}]}],
    [{fileName: path.join(f.project, f.file), textChanges: [{span: {start: 0, length: 0}, newText: "import {Child} from './foreign';\n"}]}]
  ]) {
    // All original service/checker/factory operations stay intact. Only the
    // returned import action is corrupted to exercise its exact trust boundary.
    const damaged = {...compiler, textChanges: {...compiler.textChanges,
      ChangeTracker: {...compiler.textChanges.ChangeTracker, with: () => changes}}};
    const response = await f.query(source, {compositionComponentID: selected.id}, damaged);
    assert.equal(response.visualComposition.detail.reasonCode, 'UNSUPPORTED_IMPORT_EDIT');
  }
});

test('composition rejects malformed, stale and incomplete requests before proposing source', async t => {
  const f = await fixture(t), source = prefix + 'const note = "é"; const view = <Stack/>;';
  const {detailed} = await select(f, source);
  const initial = request(detailed);
  for (const [changes, code] of [
    [{replacement: 'execute()'}, 'MINIAPP_COMPOSITION_INVALID_EDIT'],
    [{version: 10}, 'MINIAPP_COMPOSITION_STALE_SOURCE'],
    [{sourceSHA256: digest(source.normalize('NFD'))}, 'MINIAPP_COMPOSITION_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'MINIAPP_COMPOSITION_STALE_SDK'],
    [{appleTypesSHA256: '0'.repeat(64)}, 'MINIAPP_COMPOSITION_STALE_SDK'],
    [{detailID: '0'.repeat(64)}, 'MINIAPP_COMPOSITION_UNSUPPORTED_TARGET'],
    [{inputs: []}, 'MINIAPP_COMPOSITION_REQUIRED_VALUES'],
    [{inputs: [initial.inputs[0], initial.inputs[0]]}, 'MINIAPP_COMPOSITION_REQUIRED_VALUES'],
    [{inputs: [{...initial.inputs[0], literalKind: 'number', value: 42}]}, 'MINIAPP_COMPOSITION_INVALID_VALUE'],
    [{inputs: [{propertyID: initial.inputs[0].propertyID, mode: 'binding', candidateID: 'execute()'}]}, 'MINIAPP_COMPOSITION_INVALID_VALUE'],
    [{content: 'not allowed'}, 'MINIAPP_COMPOSITION_REQUIRED_CHILDREN']
  ]) {
    const response = await f.query(source, {visualCompositionEdit: {...initial, ...changes}});
    assert.equal(response.visualCompositionEdit.code, code);
  }
  for (const other of [{visualEdit: {}}, {visualBindingEdit: {}}, {visualPropertyInsertionEdit: {}}])
    await assert.rejects(f.query(source, {...other, visualCompositionEdit: initial}), /one visual edit/);
  await assert.rejects(f.query(source, {includeVisualComposition: 'true'}), /composition request.*boolean/);
  await assert.rejects(f.query(source, {compositionComponentID: 'Child'}), /identity/);
});

test('combined import and child edits preserve shifted diagnostics and reject newly unused expect-error directives', async t => {
  const f = await fixture(t);
  const source = 'const before: number = "existing";\n' + prefix + 'const view = <Stack/>;\nconst after: number = "existing";';
  const {detailed} = await select(f, source);
  const response = await f.query(source, {visualCompositionEdit: request(detailed)});
  proposal(response);
  assert.deepEqual(response.diagnostics, detailed.diagnostics);
  assert.equal(response.diagnostics.filter(value => value.code === 'TS2322').length, 2);

  const annotated = [
    '// @ts-expect-error',
    'const alreadyUnused = 1;',
    "import {StrictChild, Child} from '@hanlin/expo-ui';",
    '// @ts-expect-error',
    'const view = <StrictChild/>;'
  ].join('\n');
  const extra = {position: annotated.indexOf('<StrictChild') + 2};
  const {detailed: original} = await select(f, annotated, 'Child', extra);
  assert.equal(original.diagnostics.filter(value => value.code === 'TS2578').length, 1);
  const checked = await f.query(annotated, {...extra, visualCompositionEdit: request(original)});
  assert.equal(checked.visualCompositionEdit.code, 'MINIAPP_COMPOSITION_NEW_DIAGNOSTICS');
  assert.match(checked.visualCompositionEdit.message, /Unused '@ts-expect-error'/);
  assert.deepEqual(checked.diagnostics, original.diagnostics);
});

test('temporary import and proposal programs restore source and versions on success and compiler failure', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack/>;';
  const {detailed} = await select(f, source), initial = request(detailed);
  const sourceFile = path.join(f.project, f.file);
  for (const fail of [false, true]) {
    let restored, version, threw = false, snapshots = 0;
    const observed = {...compiler, createLanguageService(host) {
      const service = compiler.createLanguageService(host);
      const current = () => { const value = host.getScriptSnapshot(sourceFile); return value.getText(0, value.getLength()); };
      return new Proxy(service, {get(actual, key) {
        if (key === 'dispose') return () => { restored = current(); version = host.getScriptVersion(sourceFile); actual.dispose(); };
        if (key !== 'getProgram') return Reflect.get(actual, key);
        return () => new Proxy(actual.getProgram(), {get(program, name) {
          if (name !== 'getSemanticDiagnostics') return Reflect.get(program, name);
          return (...args) => {
            if (current() !== source) {
              snapshots += 1;
              if (fail && current().includes('<Child')) {
                threw = true; throw new Error('deliberate original composition diagnostic failure');
              }
            }
            return program.getSemanticDiagnostics(...args);
          };
        }});
      }});
    }};
    if (fail) await assert.rejects(f.query(source, {visualCompositionEdit: initial}, observed), /deliberate original composition diagnostic failure/);
    else proposal(await f.query(source, {visualCompositionEdit: initial}, observed));
    assert.ok(snapshots > 0);
    assert.equal(threw, fail);
    assert.equal(restored, source);
    assert.match(version, /^9:binding-[2468]$/);
    assert.equal(await fs.readFile(sourceFile, 'utf8'), saved);
  }
});

test('composition remains unavailable for non-JSX original runtimes without creating a substitute runtime', async t => {
  const f = await fixture(t, 'nativescript');
  const response = await f.query('export const value = "unchanged";', {position: 0});
  assert.equal(response.visualComposition.status, 'unsupported');
  assert.equal(response.visualComposition.reasonCode, 'UNSUPPORTED_ENGINE');
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});
