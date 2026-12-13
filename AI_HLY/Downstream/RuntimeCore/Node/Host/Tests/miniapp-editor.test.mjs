import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {createRequire} from 'node:module';
import {inspectMiniAppSource, runMiniAppOperation} from '../miniapp-authoring.mjs';

const require = createRequire(import.meta.url);
const compiler = require(process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript');

async function fixture(run) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-editor-query-'));
  const project = path.join(root, 'project');
  const sdkRoot = path.join(root, 'sdk');
  await fs.mkdir(project); await fs.mkdir(path.join(sdkRoot, 'tooling'), {recursive: true});
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {nativescript: {toolingRoot: 'tooling', packageVersions: {}}}
  }));
  const write = (name, value) => fs.writeFile(path.join(project, name),
    typeof value === 'string' ? value : JSON.stringify(value));
  await write('script.json', {name: 'Editor query', version: '1.0.0', hanlinRuntime: 'hanlin-nativescript'});
  await write('hanlin.authoring.json', {schemaVersion: 1, engine: 'nativescript', entry: 'index.ts'});
  await write('tsconfig.json', {compilerOptions: {strict: true, target: 'ES2022'}, files: ['index.ts']});
  await write('index.ts', 'export const saved = true;\n');
  const query = (source, position = source.length, extra = {}) => inspectMiniAppSource({
    projectRoot: project, engine: 'nativescript', file: 'index.ts', source, position, version: 7, ...extra
  }, {sdkRoot, compiler});
  try { await run({query, project, root, sdkRoot}); }
  finally { await fs.rm(root, {recursive: true, force: true}); }
}

test('original TypeScript supplies member completion and declaration documentation', () => fixture(async ({query}) => {
  const source = '/** Personal greeting. */\nconst person = {\n/** The display name. */\nname: "David", age: 21};\nperson.';
  const result = await query(source, source.length, {completionName: 'name'});
  assert.equal(result.compilerVersion, compiler.version);
  assert.equal(result.version, 7);
  assert.ok(result.completions.some(item => item.name === 'name'));
  assert.ok(result.completions.some(item => item.name === 'age'));
  assert.match(result.display, /name: string/);
  assert.match(result.documentation, /display name/);
}));

test('original TypeScript provides active parameter hints and UTF-16 positions', () => fixture(async ({query}) => {
  const source = '/** Format a greeting. */\nfunction greet(name: string, count: number) { return name.repeat(count); }\nconst unicode = "😀שלום";\ngreet("D", ';
  const result = await query(source);
  assert.match(result.signature, /name: string, count: number/);
  assert.equal(result.argumentIndex, 1);
  assert.match(result.documentation, /Format a greeting/);
}));

test('unsaved overlay diagnostics use canonical strict compiler and never rewrite source', () => fixture(async ({query, project}) => {
  const source = 'const value: number = "wrong";';
  const result = await query(source);
  assert.ok(result.diagnostics.some(item => item.code === 'TS2322' && item.file === 'index.ts' && item.line === 1));
  assert.equal(await fs.readFile(path.join(project, 'index.ts'), 'utf8'), 'export const saved = true;\n');
}));

test('editor refuses cursor and project path escapes, including symlinks', () => fixture(async ({query, project, root}) => {
  await assert.rejects(query('x', 2), /cursor position/);
  await assert.rejects(query('x', -1), /cursor position/);
  await fs.writeFile(path.join(root, 'outside.ts'), 'const secret = 1;');
  await assert.rejects(query('x', 1, {file: '../outside.ts'}), /leaves/);
  await fs.symlink(path.join(root, 'outside.ts'), path.join(project, 'link.ts'));
  await assert.rejects(query('x', 1, {file: 'link.ts'}), /outside/);
}));


const appleDeclarationFixture = [
  'export interface HanlinAppleOperationMap { "fixture.lookup": {parameters: {query: string}; result: {count: number; title: string}}; }',
  'export type HanlinAppleOperationID = keyof HanlinAppleOperationMap;',
  "export type HanlinAppleParameters<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['parameters'];",
  "export type HanlinAppleResult<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['result'];",
  'export interface HanlinAppleCapabilityQuery { text?: string; }',
].join('\n');

test('original runtime editor completes catalog operation IDs, parameters and results', () => fixture(async ({query, project}) => {
  const prefix = "import {apple} from 'hanlin:runtime';\n";
  const names = await query(prefix + "apple.invoke('", undefined,
    {runtimeKind: 'typeScript', appleDeclarations: appleDeclarationFixture});
  assert.ok(names.completions.some(value => value.name === 'fixture.lookup'), JSON.stringify(names));
  const result = await query(prefix + "const value = await apple.invoke('fixture.lookup', {query: 'x'});\nvalue.", undefined,
    {runtimeKind: 'typeScript', appleDeclarations: appleDeclarationFixture});
  assert.ok(result.completions.some(value => value.name === 'count'));
  assert.ok(result.completions.some(value => value.name === 'title'));
  assert.equal(await fs.readFile(path.join(project, 'index.ts'), 'utf8'), 'export const saved = true;\n');
  await assert.rejects(fs.stat(path.join(project, '.hanlin-authoring')), {code: 'ENOENT'});
}));

test('original MiniApp facade receives generated native parameter and result help', () => fixture(async ({query, sdkRoot}) => {
  const pkg = path.join(sdkRoot, 'tooling/node_modules/@hanlin/host-services');
  await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name: '@hanlin/host-services', version: '1.0.0', types: 'index.d.ts'}));
  await fs.writeFile(path.join(pkg, 'apple-services.d.ts'), 'export interface AppleNativeServices { invoke<T = unknown>(operationID: string, parameters?: Record<string, unknown>): Promise<T>; }');
  await fs.writeFile(path.join(pkg, 'index.d.ts'), "import type {AppleNativeServices} from './apple-services'; export type {AppleNativeServices} from './apple-services'; export declare function createHostServices(): {apple: AppleNativeServices};");
  const source = "import {createHostServices} from '@hanlin/host-services';\nconst value = await createHostServices().apple.invoke('fixture.lookup', {query: 'x'});\nvalue.";
  const result = await query(source, undefined, {appleDeclarations: appleDeclarationFixture});
  assert.ok(result.completions.some(value => value.name === 'count'), JSON.stringify(result));
  assert.ok(result.completions.some(value => value.name === 'title'));
}));

test('same source revision receives fresh completions when native catalog bytes change', () => fixture(async ({query}) => {
  const source = "import {apple} from 'hanlin:runtime';\nconst value = await apple.invoke('fixture.lookup', {query: 'x'});\nvalue.";
  const first = await query(source, undefined, {runtimeKind: 'typeScript', appleDeclarations: appleDeclarationFixture});
  const changed = await query(source, undefined, {runtimeKind: 'typeScript',
    appleDeclarations: appleDeclarationFixture.replace('count: number', 'updatedCount: number')});
  assert.notEqual(first.appleTypesSHA256, changed.appleTypesSHA256);
  assert.ok(changed.completions.some(value => value.name === 'updatedCount'));
  assert.ok(!changed.completions.some(value => value.name === 'count'));
}));

test('JavaScriptCore completion follows the existing synchronous Apple global', () => fixture(async ({query}) => {
  const source = "const value = apple.invoke('fixture.lookup', {query: 'x'});\nvalue.";
  const result = await query(source, undefined, {runtimeKind: 'javaScriptCore', appleDeclarations: appleDeclarationFixture});
  assert.ok(result.completions.some(value => value.name === 'count'), JSON.stringify(result));
  assert.ok(!result.completions.some(value => value.name === 'then'));
  await assert.rejects(query(source, undefined, {runtimeKind: 'inventedRuntime'}), /original editor/);
}));


// Type-only fixtures exercise the ORIGINAL compiler and authoring pipeline.
// They are not substitutes for upstream SDK/native component acceptance.
async function visualFixture(t, engine = 'expo') {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-visual-editor-'));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const pkgName = engine === 'expo' ? '@fixture/ui' : '@fixture/native';
  const pkgRoot = path.join(sdkRoot, 'tooling/node_modules', pkgName);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkgRoot, {recursive: true});
  const declaration = engine === 'expo' ? [
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {} } }',
    'export interface LabelProps {',
    '/** Visible text from the original fixture declaration. */ title: string;',
    'lines?: number; enabled?: boolean; alignment?: "leading" | "trailing";',
    'onAction?: () => void; anything?: any; unknownValue?: unknown; object?: {value: number};',
    '}',
    'export declare function Label(props: LabelProps): JSX.Element;'
  ].join('\n') : [
    'export declare class StackLayout {',
    '/** Padding from the original fixture declaration. */ padding: number;',
    'text: string; enabled: boolean; alignment: "leading" | "trailing";',
    'readonly locked: number; get getterOnly(): number;',
    'anything: any; unknownValue: unknown; object: {value: number};',
    '}'
  ].join('\n');
  await fs.writeFile(path.join(pkgRoot, 'package.json'), JSON.stringify({name: pkgName, version: '1.0.0-fixture', types: 'index.d.ts'}));
  await fs.writeFile(path.join(pkgRoot, 'index.d.ts'), declaration);
  const manifest = {schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[pkgName]: '1.0.0-fixture'}}}};
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify(manifest));
  const file = engine === 'expo' ? 'index.tsx' : 'index.ts';
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'visual-editor-fixture', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({name: 'Visual fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine}));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({schemaVersion: 1, engine, entry: file}));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, skipLibCheck: false, jsx: 'preserve', target: 'ES2022', lib: ['ES2022'],
      module: 'ESNext', moduleResolution: 'Bundler'}, files: [file]
  }));
  await fs.writeFile(path.join(project, file), 'export const saved = true;\n');
  const prefix = engine === 'expo' ? "import {Label} from '@fixture/ui';\n"
    : "import {StackLayout} from '@fixture/native';\nconst layout = new StackLayout();\n";
  const query = (source, position, extra = {}) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, position, version: 11, ...extra
  }, {sdkRoot, compiler});
  const validate = source => fs.writeFile(path.join(project, file), source).then(() =>
    runMiniAppOperation({operation: 'validate', engine, projectRoot: project}, {sdkRoot, compiler}));
  return {root, project, sdkRoot, pkgRoot, file, manifest, prefix, query, validate, declaration};
}

function visualEdit(inspection, property, value, overrides = {}) {
  return {schemaVersion: 1, version: inspection.version, sourceSHA256: inspection.visual.sourceSHA256,
    manifestSHA256: inspection.manifestSHA256, appleTypesSHA256: inspection.appleTypesSHA256,
    propertyID: property.id, literalKind: property.literalKind, value, ...overrides};
}

test('visual Expo literals come from the original checker and exact SDK declaration', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const element = <Label title="A&amp;B" lines={2} enabled={true} alignment="leading"/>;';
  const result = await f.query(source, source.indexOf('title='));
  assert.equal(result.visual?.status, 'supported', JSON.stringify(result));
  assert.equal(result.visual.selection.kind, 'expo-jsx');
  assert.equal(result.visual.selection.name, 'Label');
  assert.equal(result.visual.selection.provenance.packageName, '@fixture/ui');
  assert.equal(result.visual.selection.provenance.packageVersion, '1.0.0-fixture');
  assert.match(result.visual.selection.provenance.sha256, /^[0-9a-f]{64}$/);
  const title = result.visual.properties.find(value => value.name === 'title');
  assert.equal(title.value, 'A&B');
  assert.equal(title.expectedText, '"A&amp;B"');
  assert.match(title.documentation, /original fixture declaration/);
  assert.deepEqual(result.visual.properties.find(value => value.name === 'alignment').choices, ['leading', 'trailing']);
  assert.equal(result.visual.properties.find(value => value.name === 'enabled').value, true);
  assert.equal(result.diagnostics.length, 0, JSON.stringify(result.diagnostics));
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const saved = true;\n');
});

test('visual Expo proposal preserves UTF-16 surroundings and validates through the original compiler', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const prefix = "😀שלום";\nconst element = <Label title={"before\\nvalue"} lines={2}/>;\nexport const keep = 42;\n';
  const inspected = await f.query(source, source.indexOf('title='));
  const property = inspected.visual?.properties.find(value => value.name === 'title');
  assert.ok(property, JSON.stringify(inspected));
  assert.equal(property.value, 'before\nvalue');
  const value = 'שלום 😀 "ציטוט"\nשורה חדשה';
  const result = await f.query(source, property.start, {visualEdit: visualEdit(inspected, property, value)});
  assert.equal(result.visualEdit?.status, 'proposed', JSON.stringify(result));
  const edit = result.visualEdit;
  assert.equal(source.slice(edit.start, edit.start + edit.length), edit.expectedText);
  assert.equal(edit.source.slice(0, edit.start), source.slice(0, edit.start));
  assert.equal(edit.source.slice(edit.start + edit.replacement.length), source.slice(edit.start + edit.length));
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const saved = true;\n');
  const rechecked = await f.query(edit.source, edit.start, {version: 12});
  assert.equal(rechecked.visual.properties.find(value => value.name === 'title').value, value);
  const report = await f.validate(edit.source);
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.deepEqual(report.diagnostics, []);
});

test('visual NativeScript assignment uses its actual class and round-trips a numeric setter', async t => {
  const f = await visualFixture(t, 'nativescript');
  const source = f.prefix + 'const unicode = "😀שלום";\nlayout.padding = -12;\nexport const keep = "unchanged";\n';
  const result = await f.query(source, source.indexOf('-12'));
  assert.equal(result.visual?.status, 'supported', JSON.stringify(result));
  assert.equal(result.visual.selection.kind, 'nativescript-property');
  assert.equal(result.visual.selection.name, 'StackLayout');
  const property = result.visual.properties[0];
  assert.equal(property.name, 'padding'); assert.equal(property.value, -12);
  assert.equal(property.provenance.packageName, '@fixture/native');
  assert.match(property.documentation, /Padding/);
  const edited = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 24.5)});
  assert.equal(edited.visualEdit?.status, 'proposed', JSON.stringify(edited));
  assert.match(edited.visualEdit.source, /layout\.padding = 24\.5;/);
  assert.match(edited.visualEdit.source, /export const keep = "unchanged";/);
  const report = await f.validate(edited.visualEdit.source);
  assert.equal(report.succeeded, true, JSON.stringify(report));
});

test('visual original literal enum rejects values that are absent from its declaration', async t => {
  const f = await visualFixture(t, 'nativescript');
  const source = f.prefix + 'layout.alignment = "leading";';
  const result = await f.query(source, source.indexOf('"leading"'));
  const property = result.visual?.properties[0]; assert.ok(property, JSON.stringify(result));
  assert.deepEqual(property.choices, ['leading', 'trailing']);
  const invalid = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 'middle')});
  assert.equal(invalid.visualEdit.status, 'rejected');
  assert.equal(invalid.visualEdit.code, 'MINIAPP_VISUAL_INVALID_VALUE');
  assert.equal(invalid.visualEdit.source, undefined);
  const wrongKind = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 24)});
  assert.equal(wrongKind.visualEdit.code, 'MINIAPP_VISUAL_INVALID_VALUE');
  const valid = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 'trailing')});
  assert.equal(valid.visualEdit.status, 'proposed');
  assert.equal((await f.validate(valid.visualEdit.source)).succeeded, true);
});

test('visual edit rejects stale source versions and equal-version changed bytes', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const element = <Label title="original"/>;';
  const result = await f.query(source, source.indexOf('title='));
  const property = result.visual?.properties[0]; assert.ok(property, JSON.stringify(result));
  const request = visualEdit(result, property, 'edited');
  const version = await f.query(source, property.start, {version: 12, visualEdit: request});
  assert.equal(version.visualEdit.code, 'MINIAPP_VISUAL_STALE_SOURCE');
  const changed = await f.query(source.replace('original', 'changed!'), property.start, {visualEdit: request});
  assert.equal(changed.visualEdit.code, 'MINIAPP_VISUAL_STALE_SOURCE');
  assert.equal(changed.visualEdit.source, undefined);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), 'export const saved = true;\n');
});

test('visual edit rejects changed original SDK and native declaration identities', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const element = <Label title="original"/>;';
  const result = await f.query(source, source.indexOf('title='));
  const property = result.visual?.properties[0]; assert.ok(property, JSON.stringify(result));
  await fs.writeFile(path.join(f.sdkRoot, 'miniapp-sdk.json'), JSON.stringify({...f.manifest, revision: 2}));
  const sdkChanged = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 'edited')});
  assert.equal(sdkChanged.visualEdit.code, 'MINIAPP_VISUAL_STALE_SDK');
  await fs.writeFile(path.join(f.sdkRoot, 'miniapp-sdk.json'), JSON.stringify(f.manifest));
  const appleChanged = await f.query(source, property.start,
    {appleDeclarations: appleDeclarationFixture, visualEdit: visualEdit(result, property, 'edited')});
  assert.equal(appleChanged.visualEdit.code, 'MINIAPP_VISUAL_STALE_SDK');
});

test('visual JSX spreads and dynamic callbacks never authorize literal rewrites', async t => {
  const f = await visualFixture(t);
  const spread = f.prefix + 'const props = {title: "spread"}; const element = <Label {...props} lines={2}/>;';
  const result = await f.query(spread, spread.indexOf('lines='));
  assert.equal(result.visual?.status, 'unsupported', JSON.stringify(result));
  assert.equal(result.visual.reasonCode, 'JSX_SPREAD');
  assert.deepEqual(result.visual.properties, []);
  const dynamic = f.prefix + 'function getTitle() {return "dynamic";} const element = <Label title={getTitle()} lines={2} onAction={() => {}} anything={3} unknownValue={4}/>;';
  const checked = await f.query(dynamic, dynamic.indexOf('title='));
  assert.deepEqual(checked.visual.properties.map(value => value.name), ['lines']);
  for (const name of ['title', 'onAction', 'anything', 'unknownValue'])
    assert.ok(checked.visual.unsupportedProperties.some(value => value.name === name), name);
});

test('visual NativeScript readonly and nonliteral properties remain explicit unsupported nodes', async t => {
  const f = await visualFixture(t, 'nativescript');
  for (const [statement, reason] of [
    ['layout.locked = 3;', 'READ_ONLY_PROPERTY'],
    ['layout.getterOnly = 3;', 'READ_ONLY_PROPERTY'],
    ['layout.padding = Math.random();', 'DYNAMIC_EXPRESSION'],
    ['layout.anything = 3;', 'UNSUPPORTED_PROPERTY_TYPE'],
    ['layout.unknownValue = 3;', 'UNSUPPORTED_PROPERTY_TYPE']
  ]) {
    const source = f.prefix + statement;
    const result = await f.query(source, source.indexOf(' = ', f.prefix.length) + 3);
    assert.equal(result.visual?.status, 'unsupported', JSON.stringify(result));
    assert.ok(result.visual.unsupportedProperties.some(value => value.reasonCode === reason), JSON.stringify(result.visual));
  }
});

test('visual local components cannot impersonate this engine original SDK declarations', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'function Local(props: {title: string}): JSX.Element {return {};} const element = <Local title="text"/>;';
  const result = await f.query(source, source.lastIndexOf('title='));
  assert.equal(result.visual?.status, 'unsupported', JSON.stringify(result));
  assert.equal(result.visual.reasonCode, 'UNVERIFIED_COMPONENT');
  assert.deepEqual(result.visual.properties, []);
});

test('visual implicit boolean insertion is AST-bounded and validates without rewriting its neighbors', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const element = <Label title="text" enabled lines={2}/>;';
  const result = await f.query(source, source.indexOf('enabled'));
  const property = result.visual?.properties.find(value => value.name === 'enabled'); assert.ok(property, JSON.stringify(result));
  assert.equal(property.value, true); assert.equal(property.length, 0); assert.equal(property.expectedText, '');
  const edited = await f.query(source, property.start, {visualEdit: visualEdit(result, property, false)});
  assert.equal(edited.visualEdit.status, 'proposed');
  assert.equal(edited.visualEdit.source, source.slice(0, property.start) + edited.visualEdit.replacement + source.slice(property.start));
  assert.match(edited.visualEdit.source, /enabled=\{false\} lines=\{2\}/);
  assert.equal((await f.validate(edited.visualEdit.source)).succeeded, true);
});

test('visual requests cannot supply their own spans or nonfinite numeric values', async t => {
  const f = await visualFixture(t, 'nativescript');
  const source = f.prefix + 'layout.padding = 24;';
  const result = await f.query(source, source.indexOf('24'));
  const property = result.visual?.properties[0]; assert.ok(property, JSON.stringify(result));
  const range = await f.query(source, property.start,
    {visualEdit: visualEdit(result, property, 25, {start: 0})});
  assert.equal(range.visualEdit.code, 'MINIAPP_VISUAL_INVALID_EDIT');
  const target = await f.query(source, property.start,
    {visualEdit: visualEdit(result, property, 25, {propertyID: 'invented'})});
  assert.equal(target.visualEdit.code, 'MINIAPP_VISUAL_UNSUPPORTED_TARGET');
  const infinity = await f.query(source, property.start,
    {visualEdit: visualEdit(result, property, Infinity)});
  assert.equal(infinity.visualEdit.code, 'MINIAPP_VISUAL_INVALID_VALUE');
  assert.equal(infinity.visualEdit.source, undefined);
});

test('visual declaration revision changes retire old property identities without a fabricated edit', async t => {
  const f = await visualFixture(t);
  const source = f.prefix + 'const element = <Label title="original"/>;';
  const result = await f.query(source, source.indexOf('title='));
  const property = result.visual?.properties[0]; assert.ok(property, JSON.stringify(result));
  await fs.writeFile(path.join(f.pkgRoot, 'index.d.ts'), f.declaration.replace('Visible text', 'Updated original text'));
  const changed = await f.query(source, property.start, {visualEdit: visualEdit(result, property, 'edited')});
  assert.notEqual(changed.visual.properties[0].provenance.sha256, property.provenance.sha256);
  assert.equal(changed.visualEdit.code, 'MINIAPP_VISUAL_UNSUPPORTED_TARGET');
  assert.equal(changed.visualEdit.source, undefined);
});

test('visual declaration symlinks outside the original SDK never expose editable provenance', async t => {
  const f = await visualFixture(t);
  const external = path.join(f.root, 'external.d.ts');
  await fs.writeFile(external, f.declaration);
  await fs.rm(path.join(f.pkgRoot, 'index.d.ts'));
  await fs.symlink(external, path.join(f.pkgRoot, 'index.d.ts'));
  const source = f.prefix + 'const element = <Label title="original"/>;';
  const result = await f.query(source, source.indexOf('title='));
  assert.equal(result.visual?.status, 'unsupported', JSON.stringify(result));
  assert.equal(result.visual.reasonCode, 'UNVERIFIED_COMPONENT');
  assert.deepEqual(result.visual.properties, []);
});

for (const scenario of [
  {name: 'both missing'},
  {name: 'empty', packageVersion: '', manifestVersion: ''},
  {name: 'whitespace', packageVersion: ' \t ', manifestVersion: ' \t '},
  {name: 'padded', packageVersion: ' 1.0.0-fixture ', manifestVersion: ' 1.0.0-fixture '},
  {name: 'missing manifest entry', packageVersion: '1.0.0-fixture'},
  {name: 'inherited manifest entry', packageVersion: '1.0.0-fixture', inheritedManifest: true},
  {name: 'inherited package field', manifestVersion: '1.0.0-fixture', inheritedPackage: true}
]) {
  test('visual provenance rejects ' + scenario.name + ' version authority', async t => {
    const f = await visualFixture(t);
    const packagePath = path.join(f.pkgRoot, 'package.json');
    const pkg = JSON.parse(await fs.readFile(packagePath, 'utf8'));
    delete pkg.version;
    delete f.manifest.engines.expo.packageVersions[pkg.name];
    if (scenario.packageVersion !== undefined) pkg.version = scenario.packageVersion;
    if (scenario.manifestVersion !== undefined)
      f.manifest.engines.expo.packageVersions[pkg.name] = scenario.manifestVersion;
    await fs.writeFile(packagePath, JSON.stringify(pkg));
    await fs.writeFile(path.join(f.sdkRoot, 'miniapp-sdk.json'), JSON.stringify(f.manifest));
    const inheritedKey = scenario.inheritedManifest ? pkg.name : scenario.inheritedPackage ? 'version' : undefined;
    const previous = inheritedKey ? Object.getOwnPropertyDescriptor(Object.prototype, inheritedKey) : undefined;
    // These tests are sequential. Keep the inherited value nonenumerable and
    // restore it even on a failed assertion; no host/prototype mutation escapes.
    if (inheritedKey) {
      assert.equal(previous, undefined);
      Object.defineProperty(Object.prototype, inheritedKey, {value: '1.0.0-fixture', writable: true, configurable: true});
    }
    try {
      const source = f.prefix + 'const element = <Label title="original"/>;';
      const result = await f.query(source, source.indexOf('title='));
      assert.equal(result.visual?.status, 'unsupported', JSON.stringify(result.visual));
      assert.equal(result.visual.reasonCode, 'UNVERIFIED_COMPONENT');
      assert.deepEqual(result.visual.properties, []);
      assert.equal(result.visual.selection, undefined);
    } finally {
      if (inheritedKey) {
        if (previous) Object.defineProperty(Object.prototype, inheritedKey, previous);
        else delete Object.prototype[inheritedKey];
      }
    }
  });
}
