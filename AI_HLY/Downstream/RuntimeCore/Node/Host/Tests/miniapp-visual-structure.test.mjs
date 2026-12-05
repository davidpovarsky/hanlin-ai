import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import os from 'node:os';
import path from 'node:path';
import {inspectMiniAppSource} from '../miniapp-authoring.mjs';

const compiler = createRequire(import.meta.url)(process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript');
const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
const saved = 'export const originalSavedSource = true;\n';
const prefix = "import {Stack, Leaf, StrictParent, VoidParent, AnyParent, UnknownParent} from '@hanlin/expo-ui';\n";

// Declaration fixtures are consumed by the complete ORIGINAL authoring service.
// No project code is evaluated and no replacement parser/catalog is used.
async function fixture(t, engine = 'expo') {
  // Observe the canonical compiler path, including macOS /tmp and /var aliases.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-structure-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const name = '@hanlin/expo-ui', version = '1.0.0-fixture';
  const pkg = path.join(sdkRoot, 'tooling/node_modules', name);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name, version, types: 'index.d.ts',
    exports: {'.': './index.d.ts'}}));
  await fs.writeFile(path.join(pkg, 'index.d.ts'), [
    'declare global { namespace JSX { interface Element { readonly originalElement: unique symbol; }',
    'interface IntrinsicAttributes {} interface ElementChildrenAttribute { children: {}; } } }',
    'export type ChildNode = JSX.Element | string | number | boolean | null | undefined | ChildNode[];',
    'export declare function Stack(props: {children?: ChildNode; label?: string}): JSX.Element;',
    'export declare function Leaf(props: {label?: string; onAction?: () => void}): JSX.Element;',
    'export declare function StrictParent(props: {children: JSX.Element; label?: string}): JSX.Element;',
    'export declare function VoidParent(props: {label?: string}): JSX.Element;',
    'export declare function AnyParent(props: {children?: any}): JSX.Element;',
    'export declare function UnknownParent(props: {children?: unknown}): JSX.Element;'
  ].join('\n'));
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[name]: version}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({
    name: 'Structure fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine
  }));
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'structure-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve', module: 'ESNext', moduleResolution: 'Bundler'},
    files: [file]
  }));
  await fs.writeFile(path.join(project, file), saved);
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, position: Math.max(0, source.indexOf('<Stack') + 2),
    version: 17, includeVisualStructure: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {root, project, sdkRoot, file, query};
}

function structure(response) {
  assert.equal(response.visualStructure?.status, 'supported', JSON.stringify(response.visualStructure));
  return response.visualStructure;
}
function request(response, childID, action) {
  const snapshot = structure(response), row = snapshot.rows.find(value => value.id === childID);
  assert.equal(row?.kind, 'component');
  const neighborID = action === 'move-up' ? row.previousID : action === 'move-down' ? row.nextID : undefined;
  return {schemaVersion: 1, version: snapshot.context.version, sourceSHA256: snapshot.context.sourceSHA256,
    manifestSHA256: snapshot.context.manifestSHA256, appleTypesSHA256: snapshot.context.appleTypesSHA256,
    structureID: snapshot.id, parentID: snapshot.parentID, childID, action, ...(neighborID ? {neighborID} : {})};
}
function proposal(response) {
  assert.equal(response.visualStructureEdit?.status, 'proposed', JSON.stringify(response.visualStructureEdit));
  const result = response.visualStructureEdit;
  assert.equal(result.sourceSHA256, digest(result.source));
  return result;
}
function exactSpan(before, change) {
  assert.equal(before.slice(change.start, change.start + change.length), change.expectedText);
  assert.equal(change.source, before.slice(0, change.start) + change.replacement + before.slice(change.start + change.length));
}

test('structure is opt-in and shares exactly one original canonical outline per explicit request', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack><Leaf label="A"/><Leaf label="B"/></Stack>;';
  let tagReads = 0, scopes = 0, services = 0, roots;
  const observed = {...compiler, createLanguageService(host) {
    services += 1; roots = host.getScriptFileNames();
    const service = compiler.createLanguageService(host);
    return new Proxy(service, {get(actual, key) {
      if (key !== 'getProgram') return Reflect.get(actual, key);
      return () => new Proxy(actual.getProgram(), {get(program, member) {
        if (member !== 'getTypeChecker') return Reflect.get(program, member);
        return () => new Proxy(program.getTypeChecker(), {get(checker, name) {
          if (name === 'getSymbolsInScope') return (...args) => { scopes += 1; return checker.getSymbolsInScope(...args); };
          if (name !== 'getSymbolAtLocation') return Reflect.get(checker, name);
          return node => {
            if (node.getSourceFile().fileName === path.join(f.project, f.file)
              && (compiler.isJsxOpeningElement(node.parent) || compiler.isJsxSelfClosingElement(node.parent))) tagReads += 1;
            return checker.getSymbolAtLocation(node);
          };
        }});
      }});
    }});
  }};
  const ordinary = await f.query(source, {includeVisualStructure: false}, observed);
  assert.equal(Object.hasOwn(ordinary, 'visualStructure'), false);
  assert.equal(Object.hasOwn(ordinary, 'componentOutline'), false);
  assert.equal(tagReads, 1);
  tagReads = 0;
  const only = await f.query(source, {}, observed), onlyReads = tagReads;
  assert.equal(onlyReads, 4);
  tagReads = 0;
  const both = await f.query(source, {includeComponentOutline: true}, observed);
  assert.equal(tagReads, onlyReads, 'navigation and structure must not traverse two outlines');
  assert.equal(services, 3, 'one original language service per actual request');
  assert.equal(scopes, 0, 'structure never enumerates optional values or handlers');
  assert.equal(roots.some(name => name.endsWith('/@hanlin/expo-ui/index.d.ts')), false);
  assert.deepEqual(structure(both).outline, both.componentOutline);
  assert.deepEqual(structure(only).rows.map(row => row.id), structure(both).rows.map(row => row.id));
});

test('move up and down preserve exact Unicode child bytes, bindings, separators and surrounding source', async t => {
  const f = await fixture(t);
  const first = '<Leaf label="e\u0301 שלום 😀" onAction={handler}/>';
  const second = '<Stack label="nested"><Leaf label="B" /></Stack>';
  const separator = '\r\n\t  ';
  const source = prefix + 'const handler = () => {};\r\nconst view = <Stack label="parent">\r\n  '
    + first + separator + second + '\r\n</Stack>;\nconst tail = "kept";';
  const initial = await f.query(source), rows = structure(initial).rows;
  assert.equal(rows.length, 2);
  const moved = proposal(await f.query(source, {visualStructureEdit: request(initial, rows[1].id, 'move-up')}));
  exactSpan(source, moved);
  assert.equal(moved.expectedText, first + separator + second);
  assert.equal(moved.replacement, second + separator + first);
  assert.equal(moved.caret, source.indexOf(first) + 1);
  assert.equal(moved.source.includes('const handler = () => {};\r\n'), true);
  const refreshed = await f.query(moved.source), nextRows = structure(refreshed).rows;
  const returned = proposal(await f.query(moved.source,
    {visualStructureEdit: request(refreshed, nextRows[0].id, 'move-down')}));
  assert.equal(returned.source, source);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('removal deletes only the authenticated direct child and never evaluates or saves project source', async t => {
  const f = await fixture(t), nested = '<Stack label="remove"><Leaf label="nested 😀"/></Stack>';
  const source = prefix + 'const neverEvaluate = (() => { throw new Error("source was evaluated"); })();\n'
    + 'const view = <Stack>\n  ' + nested + '\n  <Leaf label="keep"/>\n</Stack>;\n';
  const initial = await f.query(source), snapshot = structure(initial), target = snapshot.rows[0];
  const accepted = proposal(await f.query(source, {visualStructureEdit: request(initial, target.id, 'remove')}));
  exactSpan(source, accepted);
  assert.equal(accepted.expectedText, nested); assert.equal(accepted.replacement, '');
  assert.equal(accepted.source, source.replace(nested, ''));
  assert.equal(accepted.caret, snapshot.outline.nodes.find(node => node.id === snapshot.parentID).selectionStart);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('comments, dynamic expressions, fragments, text and unverified components are visible direct-child barriers', async t => {
  const f = await fixture(t);
  const source = prefix + 'const flag = true; const Local = (props: {children?: unknown}) => null as unknown as JSX.Element;\n'
    + 'const view = <Stack><Leaf label="first"/>{/* keep comment */}<Leaf label="second"/>'
    + '{flag && <Leaf label="dynamic"/>}text<><Leaf label="fragment"/></>'
    + '<Local><Leaf label="local"/></Local><Leaf label="last"/></Stack>;';
  const initial = await f.query(source), snapshot = structure(initial);
  assert.deepEqual(snapshot.rows.filter(row => row.kind === 'barrier').map(row => row.reasonCode),
    ['COMMENT_CHILD', 'DYNAMIC_CHILD', 'TEXT_CHILD', 'FRAGMENT_CHILD', 'UNVERIFIED_CHILD']);
  assert.deepEqual(snapshot.rows.filter(row => row.kind === 'component').map(row => row.expectedText),
    ['<Leaf label="first"/>', '<Leaf label="second"/>', '<Leaf label="last"/>']);
  for (const row of snapshot.rows.filter(row => row.kind === 'component')) {
    assert.equal(row.previousID, undefined); assert.equal(row.nextID, undefined);
  }
  const descendant = snapshot.outline.nodes.find(node => node.start === source.indexOf('<Leaf label="local"'));
  assert.ok(descendant); assert.equal(descendant.parentID, snapshot.parentID);
  assert.equal(snapshot.rows.some(row => row.id === descendant.id), false, 'navigational flattening grants no structural authority');
  const first = snapshot.rows[0], last = snapshot.rows.at(-1);
  const blocked = await f.query(source, {visualStructureEdit: {...request(initial, first.id, 'move-down'), neighborID: last.id}});
  assert.equal(blocked.visualStructureEdit.code, 'MINIAPP_STRUCTURE_BLOCKED_MOVE');
});

test('ambiguous, incomplete, void and unresolved original parents do not expose structural actions', async t => {
  const f = await fixture(t);
  const cases = [
    'const view = <Stack {...{label:"spread"}}><Leaf/></Stack>;',
    'const view = <Stack label="a" label="b"><Leaf/></Stack>;',
    'const view = <Stack children={<Leaf/>}><Leaf/></Stack>;',
    'const view = <Stack><Leaf/>',
    'const view = <VoidParent/>;',
    'const view = <AnyParent><Leaf/></AnyParent>;',
    'const view = <UnknownParent><Leaf/></UnknownParent>;'
  ];
  for (const code of cases) {
    const source = prefix + code, position = source.indexOf('<') + 1;
    const result = await f.query(source, {position});
    assert.equal(result.visualStructure.status, 'unsupported', code);
    assert.deepEqual(result.visualStructure.rows, []);
  }
});

test('empty parents and direct-child boundaries remain truthful while each existing child can be removed', async t => {
  const f = await fixture(t);
  for (const jsx of ['<Stack/>', '<Stack>\n\t</Stack>']) {
    const result = structure(await f.query(prefix + 'const view = ' + jsx + ';'));
    assert.deepEqual(result.rows, []);
    assert.equal(result.slot.kind, jsx === '<Stack/>' ? 'self-closing' : 'children');
  }
  const source = prefix + 'const view = <Stack><Leaf label="only"/></Stack>;', initial = await f.query(source);
  const row = structure(initial).rows[0];
  assert.equal(row.previousID, undefined); assert.equal(row.nextID, undefined);
  const removed = proposal(await f.query(source, {visualStructureEdit: request(initial, row.id, 'remove')}));
  assert.equal(removed.source, prefix + 'const view = <Stack></Stack>;');
});

test('source, SDK, canonical identities, action and adjacent-neighbor request guards reject stale or forged edits', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack><Leaf label="A"/><Leaf label="B"/></Stack>;';
  const initial = await f.query(source), rows = structure(initial).rows, original = request(initial, rows[0].id, 'move-down');
  const mutations = [
    [{version: 16}, 'MINIAPP_STRUCTURE_STALE_SOURCE'],
    [{sourceSHA256: '0'.repeat(64)}, 'MINIAPP_STRUCTURE_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'MINIAPP_STRUCTURE_STALE_SDK'],
    [{appleTypesSHA256: '0'.repeat(64)}, 'MINIAPP_STRUCTURE_STALE_SDK'],
    [{structureID: '0'.repeat(64)}, 'MINIAPP_STRUCTURE_UNSUPPORTED_TARGET'],
    [{parentID: rows[0].id}, 'MINIAPP_STRUCTURE_UNSUPPORTED_TARGET'],
    [{childID: '0'.repeat(64)}, 'MINIAPP_STRUCTURE_UNSUPPORTED_TARGET'],
    [{neighborID: rows[0].id}, 'MINIAPP_STRUCTURE_BLOCKED_MOVE'],
    [{action: 'duplicate'}, 'MINIAPP_STRUCTURE_INVALID_EDIT'],
    [{injectedSource: 'arbitrary code'}, 'MINIAPP_STRUCTURE_INVALID_EDIT']
  ];
  for (const [patch, code] of mutations) {
    const result = await f.query(source, {visualStructureEdit: {...original, ...patch}});
    assert.equal(result.visualStructureEdit.code, code, JSON.stringify(patch));
    assert.equal(result.visualStructureEdit.source, undefined);
  }
});

test('the original compiler rejects removal of a required last child and identical-source swaps are not reported as edits', async t => {
  const f = await fixture(t);
  const required = prefix + 'const view = <StrictParent><Leaf label="required"/></StrictParent>;',
    extra = {position: required.indexOf('<StrictParent') + 1};
  const initial = await f.query(required, extra);
  const result = await f.query(required, {...extra,
    visualStructureEdit: request(initial, structure(initial).rows[0].id, 'remove')});
  assert.equal(result.visualStructureEdit.code, 'MINIAPP_STRUCTURE_NEW_DIAGNOSTICS');
  assert.match(result.visualStructureEdit.message, /children/);
  assert.deepEqual(result.diagnostics, initial.diagnostics);
  const identical = prefix + 'const view = <Stack><Leaf/><Leaf/></Stack>;', same = await f.query(identical);
  const swapped = await f.query(identical,
    {visualStructureEdit: request(same, structure(same).rows[0].id, 'move-down')});
  assert.equal(swapped.visualStructureEdit.code, 'MINIAPP_STRUCTURE_NO_CHANGE');
});

test('whole-program diagnostics preserve shifted identical errors and reject a newly duplicated unused directive', async t => {
  const f = await fixture(t);
  const source = 'const before: number = "existing";\n' + prefix
    + 'const view = <Stack><Leaf label="remove"/><Leaf label="keep"/></Stack>;\nconst after: number = "existing";';
  const initial = await f.query(source);
  const accepted = await f.query(source,
    {visualStructureEdit: request(initial, structure(initial).rows[0].id, 'remove')});
  proposal(accepted);
  assert.deepEqual(accepted.diagnostics, initial.diagnostics);
  assert.equal(accepted.diagnostics.filter(value => value.code === 'TS2322').length, 2);
  const annotated = '// @ts-expect-error\nconst alreadyUnused = 1;\n' + prefix
    + '// @ts-expect-error\nconst view = <Stack><Leaf label={42}/></Stack>;';
  const original = await f.query(annotated);
  assert.equal(original.diagnostics.filter(value => value.code === 'TS2578').length, 1);
  const rejected = await f.query(annotated,
    {visualStructureEdit: request(original, structure(original).rows[0].id, 'remove')});
  assert.equal(rejected.visualStructureEdit.code, 'MINIAPP_STRUCTURE_NEW_DIAGNOSTICS');
  assert.match(rejected.visualStructureEdit.message, /Unused '@ts-expect-error'/);
  assert.deepEqual(rejected.diagnostics, original.diagnostics);
});

test('the same original service restores its opening source and revision after a proposal or compiler exception', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack><Leaf label="A"/><Leaf label="B"/></Stack>;',
    initial = await f.query(source), input = request(initial, structure(initial).rows[1].id, 'move-up');
  const file = path.join(f.project, f.file);
  for (const fail of [false, true]) {
    let restored, revision, changedSnapshots = 0, services = 0, threw = false;
    const observed = {...compiler, createLanguageService(host) {
      services += 1;
      const service = compiler.createLanguageService(host);
      const current = () => { const snapshot = host.getScriptSnapshot(file); return snapshot.getText(0, snapshot.getLength()); };
      return new Proxy(service, {get(actual, key) {
        if (key === 'dispose') return () => { restored = current(); revision = host.getScriptVersion(file); actual.dispose(); };
        if (key !== 'getProgram') return Reflect.get(actual, key);
        return () => new Proxy(actual.getProgram(), {get(program, name) {
          if (name !== 'getSemanticDiagnostics') return Reflect.get(program, name);
          return (...args) => {
            if (current() !== source) {
              changedSnapshots += 1;
              if (fail) { threw = true; throw new Error('deliberate original structure diagnostic failure'); }
            }
            return program.getSemanticDiagnostics(...args);
          };
        }});
      }});
    }};
    if (fail) await assert.rejects(f.query(source, {visualStructureEdit: input}, observed), /deliberate original structure diagnostic failure/);
    else proposal(await f.query(source, {visualStructureEdit: input}, observed));
    assert.equal(services, 1); assert.ok(changedSnapshots > 0); assert.equal(threw, fail);
    assert.equal(restored, source); assert.match(revision, /^17:binding-[24]$/);
    assert.equal(await fs.readFile(file, 'utf8'), saved);
  }
});

test('existing alias and namespace components retain original identities when reordered without import changes', async t => {
  const f = await fixture(t);
  for (const [imports, name] of [
    ["import {Stack, Leaf as Renamed} from '@hanlin/expo-ui';", 'Renamed'],
    ["import {Stack} from '@hanlin/expo-ui'; import * as UI from '@hanlin/expo-ui';", 'UI.Leaf']
  ]) {
    const source = imports + '\nconst view = <Stack><' + name + ' label="first"/><' + name + ' label="second"/></Stack>;',
      initial = await f.query(source), rows = structure(initial).rows;
    assert.equal(rows[0].name, name); assert.equal(rows[1].name, name);
    for (const row of rows) assert.equal(structure(initial).outline.nodes.find(node => node.id === row.id).packageName, '@hanlin/expo-ui');
    const result = proposal(await f.query(source, {visualStructureEdit: request(initial, rows[1].id, 'move-up')}));
    assert.equal(result.source.slice(0, imports.length), imports);
    assert.ok(result.source.indexOf('label="second"') < result.source.indexOf('label="first"'));
  }
});

test('request exclusivity and original runtime boundaries remain enforced before any structural action', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Stack/>';
  for (const includeVisualStructure of [null, 1, 'yes', {}])
    await assert.rejects(f.query(source, {includeVisualStructure}), /must be a boolean/);
  for (const other of ['visualEdit', 'visualBindingEdit', 'visualPropertyInsertionEdit', 'visualCompositionEdit'])
    await assert.rejects(f.query(source, {[other]: {}, visualStructureEdit: {}}), /one visual edit/);
  const ns = await fixture(t, 'nativescript');
  const unsupported = await ns.query('export const unchanged = true;', {position: 0});
  assert.equal(unsupported.visualStructure.status, 'unsupported');
  assert.equal(unsupported.visualStructure.reasonCode, 'UNSUPPORTED_ENGINE');
  assert.equal(await fs.readFile(path.join(ns.project, ns.file), 'utf8'), saved);
});
