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

// Explicit type-only SDK fixture. Queries use the complete ORIGINAL language
// service and visual-property authority; these are not native/UI product passes.
async function fixture(t, engine = 'expo', queryCompiler = compiler) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-component-outline-'));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const packageName = '@outline/components';
  const pkg = path.join(sdkRoot, 'tooling/node_modules', packageName);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name: packageName, version: '1.0.0-fixture', types: 'index.d.ts'}));
  await fs.writeFile(path.join(pkg, 'index.d.ts'), engine === 'expo' ? [
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {} } }',
    'export declare function Group(props: {title?: string; children?: unknown}): JSX.Element;',
    'export declare function Label(props: {title?: string; count?: number; onAction?: () => void}): JSX.Element;'
  ].join('\n') : [
    'export declare class StackLayout { padding: number; text: string; readonly readOnly: number; onAction: () => void; }'
  ].join('\n'));
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[packageName]: '1.0.0-fixture'}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({name: 'Outline fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine}));
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'outline-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve'}, files: [file]}));
  await fs.writeFile(path.join(project, file), 'export const savedSource = true;\n');
  const query = (source, extra = {}) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, position: 0, version: 7,
    includeComponentOutline: true, ...extra
  }, {sdkRoot, compiler: queryCompiler});
  return {query, project, sdkRoot, pkg, file};
}
const expo = "import {Group, Label} from '@outline/components';\n";

test('outline navigates nested original components without evaluating source', async t => {
  const f = await fixture(t);
  const source = expo + 'globalThis.mustNeverRun();\nconst view = <Group title="Root"><Label title="שלום"/><Group><Label count={2}/></Group></Group>;';
  const result = await f.query(source), outline = result.componentOutline;
  assert.equal(outline?.status, 'supported');
  assert.equal(outline.sourceSHA256, digest(source));
  assert.deepEqual(outline.nodes.map(n => n.name), ['Group', 'Label', 'Group', 'Label']);
  assert.equal(outline.nodes[0].parentID, undefined);
  assert.equal(outline.nodes[1].parentID, outline.nodes[0].id);
  assert.equal(outline.nodes[2].parentID, outline.nodes[0].id);
  assert.equal(outline.nodes[3].parentID, outline.nodes[2].id);
  for (const node of outline.nodes) {
    assert.equal(node.packageName, '@outline/components');
    assert.match(node.id, /^[0-9a-f]{64}$/);
    assert.equal(source[node.start], '<');
    assert.equal(source.slice(node.selectionStart, node.selectionStart + node.name.length), node.name);
    const selected = await f.query(source, {position: node.selectionStart, includeComponentOutline: false});
    assert.equal(selected.visual.selection.start, node.start);
    assert.equal(selected.visual.selection.length, node.length);
    assert.equal(selected.visual.properties.length, node.editablePropertyCount);
  }
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const savedSource = true;\n');
});

test('outline retains verified descendants when a local wrapper is not from the SDK', async t => {
  const f = await fixture(t);
  const source = expo + 'function Local(props: {children?: unknown}) { return null; }\nconst view = <Local><Label title="kept"/></Local>;';
  const outline = (await f.query(source)).componentOutline;
  assert.deepEqual(outline.nodes.map(n => n.name), ['Label']);
  assert.equal(outline.nodes[0].parentID, undefined);
  assert.equal(outline.unsupportedNodeCount, 1);
});

test('outline delegates spread and callback eligibility to original visual authority', async t => {
  const f = await fixture(t);
  const source = expo + 'const props = {title:"spread"}; const view = <Group {...props}><Label onAction={() => {}}/></Group>;';
  const outline = (await f.query(source)).componentOutline;
  assert.equal(outline.nodes.length, 1);
  assert.equal(outline.nodes[0].name, 'Label');
  assert.equal(outline.nodes[0].parentID, undefined);
  assert.equal(outline.nodes[0].editablePropertyCount, 0);
  assert.equal(outline.nodes[0].unsupportedPropertyCount, 1);
  assert.equal(outline.unsupportedNodeCount, 1);
});

test('outline NativeScript assignments preserve original read-only properties', async t => {
  const f = await fixture(t, 'nativescript');
  const source = "import {StackLayout} from '@outline/components';\nconst layout = new StackLayout();\nlayout.padding = 8;\nlayout.readOnly = 1;\nlayout.text = 'ערך';";
  const outline = (await f.query(source)).componentOutline;
  assert.deepEqual(outline.nodes.map(n => n.kind), ['nativescript-property', 'nativescript-property', 'nativescript-property']);
  assert.deepEqual(outline.nodes.map(n => n.editablePropertyCount), [1, 0, 1]);
  assert.deepEqual(outline.nodes.map(n => n.parentID), [undefined, undefined, undefined]);
  assert.equal(outline.nodes[1].unsupportedPropertyCount, 1);
});

test('outline source IDs and caret ranges preserve exact Unicode bytes and UTF-16', async t => {
  const f = await fixture(t);
  const first = expo + 'const emoji = "😀"; const view = <Label title="é"/>;';
  const second = first.replace('é', 'e\u0301');
  const a = (await f.query(first)).componentOutline;
  const b = (await f.query(second)).componentOutline;
  assert.notEqual(a.sourceSHA256, b.sourceSHA256);
  assert.notEqual(a.nodes[0].id, b.nodes[0].id);
  assert.equal(a.nodes[0].selectionStart, first.indexOf('Label title'));
  assert.equal(a.nodes[0].start, first.indexOf('<Label'));
  assert.equal(a.nodes[0].length, '<Label title="é"/>'.length);
});

test('outline does not accept absent SDK package-version provenance', async t => {
  const f = await fixture(t);
  const manifest = path.join(f.sdkRoot, 'miniapp-sdk.json');
  const changed = JSON.parse(await fs.readFile(manifest, 'utf8'));
  changed.engines.expo.packageVersions = {};
  await fs.writeFile(manifest, JSON.stringify(changed));
  const outline = (await f.query(expo + 'const view = <Label title="blocked"/>;')).componentOutline;
  assert.equal(outline.status, 'supported');
  assert.equal(outline.nodes.length, 0);
  assert.equal(outline.unsupportedNodeCount, 1);
});

test('outline is opt-in and runtime source never claims MiniApp component support', async t => {
  const f = await fixture(t, 'nativescript');
  const source = 'const value = 1;';
  const omitted = await f.query(source, {includeComponentOutline: undefined});
  assert.equal(Object.hasOwn(omitted, 'componentOutline'), false);
  const disabled = await f.query(source, {includeComponentOutline: false});
  assert.equal(Object.hasOwn(disabled, 'componentOutline'), false);
  const runtime = await f.query(source, {runtimeKind: 'typeScript'});
  assert.equal(runtime.componentOutline.status, 'unsupported');
  assert.equal(runtime.componentOutline.reasonCode, 'UNSUPPORTED_ENGINE');
  assert.deepEqual(runtime.componentOutline.nodes, []);
});

test('outline rejects malformed opt-in instead of silently treating it as a request', async t => {
  const f = await fixture(t);
  await assert.rejects(f.query(expo, {includeComponentOutline: 'true'}), /component outline/i);
});

test('outline authenticates every repeated component and records query cost', async t => {
  const f = await fixture(t);
  const source = expo + 'const view = <Group>' + Array.from({length: 40}, (_, i) => '<Label count={' + i + '}/>').join('') + '</Group>;';
  const start = performance.now();
  const outline = (await f.query(source)).componentOutline;
  const elapsed = performance.now() - start;
  assert.equal(outline.nodes.length, 41);
  assert.equal(new Set(outline.nodes.map(n => n.id)).size, 41);
  assert.ok(outline.nodes.slice(1).every(n => n.parentID === outline.nodes[0].id && n.editablePropertyCount === 1));
  t.diagnostic(JSON.stringify({componentCount: 41, elapsedMilliseconds: elapsed, compiler: compiler.version}));
});


test('outline omits incomplete original inspections while preserving valid descendants', async t => {
  let failures = 0;
  // Deliberate compiler-failure injection AFTER the original program has
  // authenticated the SDK component. No parser, declaration, or selection is
  // replaced: this reaches inspectVisualMiniApp's real exception handler.
  const faultCompiler = {
    ...compiler,
    createLanguageService(...arguments_) {
      const service = compiler.createLanguageService(...arguments_);
      const originalGetProgram = service.getProgram.bind(service);
      let injected = false;
      service.getProgram = (...arguments_) => {
        const program = originalGetProgram(...arguments_);
        if (program && !injected) {
          injected = true;
          const checker = program.getTypeChecker();
          const originalContextualType = checker.getContextualType.bind(checker);
          checker.getContextualType = (node, ...arguments_) => {
            if (compiler.isJsxAttributes(node) && node.parent.tagName?.getText() === 'Group') {
              failures += 1;
              throw new Error('Injected contextual type failure after SDK identity');
            }
            return originalContextualType(node, ...arguments_);
          };
        }
        return program;
      };
      return service;
    }
  };
  const f = await fixture(t, 'expo', faultCompiler);
  const source = expo + 'const view = <Group title="failed"><Label title="kept"/></Group>;';
  const failed = await f.query(source, {
    position: source.indexOf('Group title'), includeComponentOutline: false
  });
  assert.equal(failed.visual.reasonCode, 'INSPECTION_FAILED');
  assert.equal(failed.visual.selection.name, 'Group');
  const outline = (await f.query(source)).componentOutline;
  assert.equal(failures, 2);
  assert.deepEqual(outline.nodes.map(n => n.name), ['Label']);
  assert.equal(outline.nodes[0].parentID, undefined);
  assert.equal(outline.nodes[0].editablePropertyCount, 1);
  assert.equal(outline.unsupportedNodeCount, 1);
});
