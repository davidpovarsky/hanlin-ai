import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import os from 'node:os';
import path from 'node:path';
import {inspectMiniAppSource} from '../miniapp-authoring.mjs';
import {structuredValueLimits} from '../miniapp-visual-structured-values.mjs';

const compiler = createRequire(import.meta.url)(process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript');
const hash = text => createHash('sha256').update(text, 'utf8').digest('hex');
const prefix = "import {Chart, Required} from '@structured/components';\n";
const scalar = value => ({kind: 'scalar', scalar: value});
const record = entries => ({kind: 'record', members: Object.entries(entries).map(([name, value]) => ({name, value}))});
const array = items => ({kind: 'array', items});
const point = (x, y) => record({x: scalar(x), y: scalar(y)});
const saved = 'export const savedSource = "unchanged";\n';

// Type-only declarations consumed by the complete ORIGINAL source service.
// These fixtures are not a replacement SDK and never execute authored code.
async function fixture(t, engine = 'expo') {
  // Observe the canonical compiler path, including macOS /tmp and /var aliases.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-structured-values-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const name = '@structured/components', pkg = path.join(sdkRoot, 'tooling/node_modules', name);
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name, version: '1.0.0-fixture', types: 'index.d.ts'}));
  const declarations = [
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {} } }',
    'interface OpaqueColor { readonly opaque: unique symbol; }',
    'interface Point { x: string | number; y: number; color?: string | OpaqueColor; }',
    'interface Config { width?: number; dash?: number[]; mode?: "line" | "bar"; enabled?: boolean; }',
    'interface Recursive { label: string; next?: Recursive; }',
    'interface BadRecursive { next: BadRecursive; }',
    'interface Wide {' + Array.from({length: 65}, (_, i) => 'p' + i + '?: number;').join('') + '}',
    ...Array.from({length: 10}, (_, i) => 'interface Depth' + i + ' { next: ' + (i === 9 ? 'number' : 'Depth' + (i + 1)) + '; }'),
    'export declare function Chart(props: { data?: Point[]; config?: Config; matrix?: number[][];',
    'recursive?: Recursive; badRecursive?: BadRecursive; deep?: Depth0; wide?: Wide;',
    'tuple?: [number, number]; indexed?: {[key: string]: number}; unknownShape?: {value: unknown};',
    'nullable?: Point[] | null; onAction?: () => void; title?: string; children?: unknown; }): JSX.Element;',
    'export declare function Required(props: {data: Point[]}): JSX.Element;',
    'export declare class Layout { text: string; }'
  ].join('\n');
  await fs.writeFile(path.join(pkg, 'index.d.ts'), declarations);
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[name]: '1.0.0-fixture'}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  for (const [name, content] of [
    ['hanlin.authoring.json', {schemaVersion: 1, engine, entry: file}],
    ['script.json', {name: 'Structured values fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine}],
    ['package.json', {name: 'structured-values-fixture', version: '1.0.0'}],
    ['tsconfig.json', {compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve'}, files: [file]}]
  ]) await fs.writeFile(path.join(project, name), JSON.stringify(content));
  await fs.writeFile(path.join(project, file), saved);
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, version: 17,
    position: engine === 'expo' ? source.lastIndexOf('<Chart') + 2 : source.lastIndexOf('layout.text') + 2,
    includeVisualStructuredValues: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {query, project, sdkRoot, pkg, file};
}

function property(response, name) {
  const snapshot = response.visualStructuredValues;
  assert.equal(snapshot?.status, 'supported', JSON.stringify(snapshot));
  const result = snapshot.properties.find(property => property.name === name);
  assert.ok(result, 'missing structured property ' + name + ': ' + JSON.stringify(snapshot.unsupportedProperties));
  return result;
}
function request(response, target, value) {
  const context = response.visualStructuredValues.context;
  return {schemaVersion: 1, version: context.version, sourceSHA256: context.sourceSHA256,
    manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256, propertyID: target.id, value};
}
function accepted(response) {
  assert.equal(response.visualStructuredValuesEdit?.status, 'proposed', JSON.stringify(response.visualStructuredValuesEdit));
  return response.visualStructuredValuesEdit;
}
async function apply(f, source, before, target, value, extra = {}, selectedCompiler = compiler) {
  return f.query(source, {...extra, visualStructuredValuesEdit: request(before, target, value)}, selectedCompiler);
}

test('original schemas expose mixed scalar kinds, optional opaque branches and exact source member order', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Chart data={[{y: 2, x: "שלום 😀 e\\u0301", color: "red"}, {x: 2, y: 3}]} />;';
  const result = await f.query(source), target = property(result, 'data');
  assert.equal(target.mode, 'replace');
  assert.deepEqual(result.visualStructuredValues.limits, structuredValueLimits);
  assert.equal(target.schema.kind, 'array');
  const fields = target.schema.items[0].fields;
  assert.deepEqual(fields.map(field => [field.name, field.required]), [['x', true], ['y', true], ['color', false]]);
  assert.deepEqual(new Set(fields[0].schema.kinds), new Set(['string', 'number']));
  assert.deepEqual(fields[2].schema.kinds, ['string']);
  assert.deepEqual(fields[2].schema.unsupportedBranches, ['OpaqueColor']);
  assert.deepEqual(target.value.items[0].members.map(member => member.name), ['y', 'x', 'color']);
  assert.equal(target.value.items[0].members[1].value.scalar, 'שלום 😀 e\u0301');
  assert.equal(target.provenance.packageName, '@structured/components');
  assert.equal(target.provenance.sha256, hash(await fs.readFile(path.join(f.pkg, 'index.d.ts'))));
  assert.equal(result.visualStructuredValues.context.properties.length, 0, 'authentication must not enumerate binding candidates');
});

test('array record edits preserve number versus string, Unicode and every byte outside the original JSX span', async t => {
  const f = await fixture(t);
  const source = prefix + '// 😀 e\u0301\r\nconst view = <Chart data={[{x:"old",y:1}]} title="keep"/>;\r\nconst tail = 42;';
  const before = await f.query(source), target = property(before, 'data');
  const value = array([point('2', 2.5), point(2, -3), record({x: scalar('שלום 😀\n"quote"'), y: scalar(0), color: scalar('#fff')})]);
  const response = await apply(f, source, before, target, value), proposal = accepted(response);
  assert.deepEqual(proposal.value, value);
  assert.equal(proposal.start, target.start);
  assert.equal(proposal.length, target.length);
  assert.equal(proposal.expectedText, target.expectedText);
  assert.equal(proposal.source, source.slice(0, target.start) + proposal.replacement + source.slice(target.start + target.length));
  assert.equal(proposal.sourceSHA256, hash(proposal.source));
  assert.deepEqual(response.diagnostics, before.diagnostics, 'original source diagnostics must be restored');
  const reopened = await f.query(proposal.source);
  assert.deepEqual(property(reopened, 'data').value, value, 'actual original AST must read the printed values back');
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('missing arrays and records are inserted as one original attribute with explicit typed values', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Chart title="keep">child</Chart>;\n';
  const before = await f.query(source);
  for (const [name, value] of [
    ['data', array([point('A', 4)])],
    ['config', record({width: scalar(2), dash: array([scalar(2), scalar(4)]), mode: scalar('bar'), enabled: scalar(false)})],
    ['matrix', array([array([scalar(1), scalar(2)]), array([])])]
  ]) {
    const target = property(before, name), proposal = accepted(await apply(f, source, before, target, value));
    assert.equal(target.mode, 'insert'); assert.equal(target.length, 0);
    assert.ok(proposal.replacement.startsWith(' ' + name + '={'));
    assert.equal(proposal.source.replace(proposal.replacement, ''), source);
    assert.deepEqual(property(await f.query(proposal.source), name).value, value);
  }
});

test('bound values, calls, spreads, accessors and nonliteral members are preserved as read-only', async t => {
  const f = await fixture(t);
  const bodies = [
    ['const values = [{x:"A",y:1}];', 'values'],
    ['function values() { return [{x:"A",y:1}]; }', 'values()'],
    ['const x = "A";', '[{x,y:1}]'],
    ['const extra = {y:1};', '[{x:"A",...extra}]'],
    ['', '[{x:"A",get y(){return 1;}}]'],
    ['', '[{["x"]:"A",y:1}]'],
    ['', '[{x:"A",x:"B",y:1}]'],
    ['', '[{x:"A",y:-0}]'],
    ['', '[{x:"A",y:9007199254740993}]'],
    ['', '[{x:"A",y:1,color:{opaque:Symbol()}}]']
  ];
  for (const [setup, expression] of bodies) {
    const source = prefix + setup + ' const view = <Chart data={' + expression + '}/>;';
    const response = await f.query(source), snapshot = response.visualStructuredValues;
    assert.equal(snapshot.status, 'supported');
    assert.ok(!snapshot.properties.some(property => property.name === 'data'), expression);
    assert.ok(snapshot.unsupportedProperties.some(property => property.name === 'data' && property.reasonCode === 'READ_ONLY_EXPRESSION'));
  }
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('unsupported original shapes and exact row, depth, member and byte budgets decline visibly', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Chart data={[]}/>;';
  const before = await f.query(source), snapshot = before.visualStructuredValues, data = property(before, 'data');
  for (const name of ['badRecursive', 'deep', 'wide', 'tuple', 'indexed', 'unknownShape', 'nullable'])
    assert.ok(snapshot.unsupportedProperties.some(value => value.name === name && value.reasonCode === 'UNSUPPORTED_STRUCTURED_TYPE'), name);
  const recursive = property(before, 'recursive');
  assert.equal(recursive.schema.fields.find(field => field.name === 'next').schema.kind, 'unsupported');
  const maximum = array(Array.from({length: 128}, (_, i) => point(i, i)));
  accepted(await apply(f, source, before, data, maximum));
  for (const value of [
    array(Array.from({length: 129}, (_, i) => point(i, i))),
    array([point('x'.repeat(262144), 1)])
  ]) assert.equal((await apply(f, source, before, data, value)).visualStructuredValuesEdit.code, 'STRUCTURED_INVALID_VALUE');
  const matrix = property(before, 'matrix');
  const overNodes = array(Array.from({length: 128}, () => array(Array.from({length: 8}, () => scalar(1)))));
  assert.equal((await apply(f, source, before, matrix, overNodes)).visualStructuredValuesEdit.code, 'STRUCTURED_INVALID_VALUE');
  const oversized = prefix + 'const view = <Chart data={[' + Array.from({length: 129}, (_, i) => '{x:' + i + ',y:1}').join(',') + ']}/>;';
  assert.ok(!(await f.query(oversized)).visualStructuredValues.properties.some(value => value.name === 'data'));
});

test('ordered input rejects exact and canonical duplicate keys, prototype names, missing fields and invalid scalar kinds', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Chart data={[]}/>;';
  const before = await f.query(source), target = property(before, 'data');
  const base = point('A', 1);
  const invalid = [
    array([{kind: 'record', members: [...base.members, base.members[0]]}]),
    array([{kind: 'record', members: [...base.members, {name: 'é', value: scalar(1)}, {name: 'e\u0301', value: scalar(2)}]}]),
    array([{kind: 'record', members: [...base.members, {name: '__proto__', value: scalar('no')}]}]),
    array([{kind: 'record', members: [...base.members, {name: 'constructor', value: scalar('no')}]}]),
    array([record({x: scalar('A')})]),
    array([record({x: scalar(true), y: scalar(1)})]),
    array([record({x: scalar('A'), y: scalar(null)})]),
    array([record({x: scalar('A'), y: scalar(-0)})]),
    array([record({x: scalar('A'), y: scalar(Infinity)})]),
    array([record({x: scalar('A'), y: scalar(Number.MAX_SAFE_INTEGER + 1)})]),
    array([record({x: scalar('A'), y: scalar(1), color: record({opaque: scalar(1)})})]),
    {kind: 'array', items: [base], replacement: 'execute()'},
    array([{kind: 'record', members: [{name: 'x', value: scalar('A'), extra: true}, {name: 'y', value: scalar(1)}]}])
  ];
  for (const value of invalid)
    assert.equal((await apply(f, source, before, target, value)).visualStructuredValuesEdit.code, 'STRUCTURED_INVALID_VALUE');
});

test('record enum choices, unchanged values and unknown targets cannot introduce source', async t => {
  const f = await fixture(t), source = prefix + 'const view = <Chart config={{mode:"line",width:2}}/>;';
  const before = await f.query(source), target = property(before, 'config');
  assert.equal((await apply(f, source, before, target, target.value)).visualStructuredValuesEdit.code, 'STRUCTURED_UNCHANGED');
  assert.equal((await apply(f, source, before, target, record({mode: scalar('pie')}))).visualStructuredValuesEdit.code, 'STRUCTURED_INVALID_VALUE');
  const valid = request(before, target, record({mode: scalar('bar')}));
  for (const [edit, code] of [
    [{...valid, replacement: 'escape()'}, 'STRUCTURED_INVALID_EDIT'],
    [{...valid, propertyID: '0'.repeat(64)}, 'STRUCTURED_UNSUPPORTED_TARGET'],
    [{...valid, value: undefined}, 'STRUCTURED_INVALID_VALUE']
  ]) assert.equal((await f.query(source, {visualStructuredValuesEdit: edit})).visualStructuredValuesEdit.code, code);
  for (const conflict of [{visualEdit: {}}, {visualBindingEdit: {}}, {visualCompositionEdit: {}}, {visualStructureEdit: {}}, {visualPropertyInsertionEdit: {}}])
    await assert.rejects(f.query(source, {...conflict, visualStructuredValuesEdit: valid}), /one visual edit/);
  await assert.rejects(f.query(source, {includeVisualStructuredValues: 'true'}), /structured values request.*boolean/);
});

test('exact source revisions and original SDK revisions are reauthenticated at Apply', async t => {
  const f = await fixture(t), source = prefix + 'const note="é";const view=<Chart data={[]}/>;';
  const before = await f.query(source), target = property(before, 'data'), edit = request(before, target, array([point('A', 2)]));
  for (const [change, code] of [
    [{version: 18}, 'STRUCTURED_STALE_SOURCE'],
    [{sourceSHA256: hash(source.normalize('NFD'))}, 'STRUCTURED_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'STRUCTURED_STALE_SDK'],
    [{appleTypesSHA256: '0'.repeat(64)}, 'STRUCTURED_STALE_SDK']
  ]) assert.equal((await f.query(source, {visualStructuredValuesEdit: {...edit, ...change}})).visualStructuredValuesEdit.code, code);
  const changed = source.replace('data={[]}', 'data={existing}');
  assert.equal((await f.query(changed, {visualStructuredValuesEdit: edit})).visualStructuredValuesEdit.code, 'STRUCTURED_STALE_SOURCE');
  await fs.writeFile(path.join(f.pkg, 'package.json'), JSON.stringify({name: '@structured/components', version: 'unverified', types: 'index.d.ts'}));
  assert.equal((await f.query(source)).visualStructuredValues.status, 'unsupported');
});

test('original component authentication rejects spreads, duplicate attributes, incomplete JSX and local components', async t => {
  const f = await fixture(t);
  for (const [body, code, marker] of [
    ['const extra={};const view=<Chart {...extra}/>;', 'JSX_SPREAD', '<Chart'],
    ['const view=<Chart data={[]} data={[]}/>;', 'DUPLICATE_ATTRIBUTE', '<Chart'],
    ['const view=<Chart', 'INCOMPLETE_ELEMENT', '<Chart'],
    ['function Local(props:{data?:unknown}){return <Chart/>;}const view=<Local/>;', 'UNVERIFIED_COMPONENT', '<Local']
  ]) {
    const source = prefix + body, response = await f.query(source, {position: source.lastIndexOf(marker) + 2});
    assert.equal(response.visualStructuredValues.status, 'unsupported');
    assert.equal(response.visualStructuredValues.reasonCode, code);
    assert.deepEqual(response.visualStructuredValues.properties, []);
  }
});

test('original factory keeps comments for value edits and declines structural changes in commented literals', async t => {
  const f = await fixture(t);
  const source = prefix + 'const view = <Chart data={[/* row */ {x:"A", /* keep y */ y:1}]} title="outside"/>;';
  const before = await f.query(source), target = property(before, 'data');
  const value = array([point('B', 2)]);
  const proposal = accepted(await apply(f, source, before, target, value));
  assert.ok(proposal.replacement.includes('/* row */'));
  assert.ok(proposal.replacement.includes('/* keep y */'));
  assert.deepEqual(property(await f.query(proposal.source), 'data').value, value);
  assert.equal((await apply(f, source, before, target, array([]))).visualStructuredValuesEdit.code, 'STRUCTURED_COMMENT_STRUCTURE');
});

test('required structured creation preserves original diagnostic multiplicity and restores source after a proposal', async t => {
  const f = await fixture(t);
  const source = prefix + 'const view=<Required/>;const existing:number="old";';
  const extra = {position: source.indexOf('<Required') + 2};
  const before = await f.query(source, extra), target = property(before, 'data');
  const result = await apply(f, source, before, target, array([point('A', 1)]), extra);
  accepted(result);
  assert.deepEqual(result.diagnostics, before.diagnostics);
  const annotated = prefix + '// @ts-expect-error\nconst unused=1;\n// @ts-expect-error\nconst view=<Required/>;';
  const position = annotated.indexOf('<Required') + 2;
  const initial = await f.query(annotated, {position}), missing = property(initial, 'data');
  const rejected = await apply(f, annotated, initial, missing, array([point(1, 2)]), {position});
  assert.equal(rejected.visualStructuredValuesEdit.code, 'STRUCTURED_NEW_DIAGNOSTICS');
  assert.match(rejected.visualStructuredValuesEdit.message, /Unused '@ts-expect-error'/);
  assert.deepEqual(rejected.diagnostics, initial.diagnostics);
});

test('the same original service restores exact source and revision after proposal-analysis failure', async t => {
  const f = await fixture(t), source = prefix + 'const view=<Chart data={[]}/>;';
  const before = await f.query(source), target = property(before, 'data');
  const filename = path.join(f.project, f.file);
  let restored, restoredVersion, injected = false;
  const instrumented = {...compiler, createLanguageService(host) {
    const service = compiler.createLanguageService(host);
    const current = () => { const snapshot = host.getScriptSnapshot(filename); return snapshot.getText(0, snapshot.getLength()); };
    return new Proxy(service, {get(actual, key) {
      if (key === 'dispose') return () => { restored = current(); restoredVersion = host.getScriptVersion(filename); actual.dispose(); };
      if (key !== 'getProgram') return Reflect.get(actual, key);
      return () => new Proxy(actual.getProgram(), {get(program, name) {
        if (name !== 'getSemanticDiagnostics') return Reflect.get(program, name);
        return (...args) => {
          if (current() !== source) { injected = true; throw new Error('deliberate original structured proposal failure'); }
          return program.getSemanticDiagnostics(...args);
        };
      }});
    }});
  }};
  await assert.rejects(apply(f, source, before, target, array([point('A', 1)]), {}, instrumented),
    /deliberate original structured proposal failure/);
  assert.equal(injected, true);
  assert.equal(restored, source);
  assert.equal(restoredVersion, '17:binding-2');
  assert.equal(await fs.readFile(filename, 'utf8'), saved);
});

test('structured enumeration is opt-in, does not collect bindings and never evaluates the authored source', async t => {
  const f = await fixture(t);
  let propertyEnumerations = 0, bindingScopes = 0;
  const instrumented = {...compiler, createLanguageService(host) {
    const service = compiler.createLanguageService(host);
    return new Proxy(service, {get(actual, key) {
      if (key !== 'getProgram') return Reflect.get(actual, key);
      return () => new Proxy(actual.getProgram(), {get(program, name) {
        if (name !== 'getTypeChecker') return Reflect.get(program, name);
        return () => new Proxy(program.getTypeChecker(), {get(checker, member) {
          if (member === 'getPropertiesOfType') return (...args) => { propertyEnumerations++; return checker.getPropertiesOfType(...args); };
          if (member === 'getSymbolsInScope') return (...args) => { bindingScopes++; return checker.getSymbolsInScope(...args); };
          return Reflect.get(checker, member);
        }});
      }});
    }});
  }};
  const source = prefix + 'globalThis.__hanlinStructuredMustNotRun = true;const view=<Chart data={[]}/>;';
  const disabled = await f.query(source, {includeVisualStructuredValues: false, includeComponentOutline: true}, instrumented);
  assert.equal(Object.hasOwn(disabled, 'visualStructuredValues'), false);
  assert.equal(disabled.componentOutline.nodes.length, 1);
  assert.equal(propertyEnumerations, 0); assert.equal(bindingScopes, 0);
  property(await f.query(source, {}, instrumented), 'data');
  assert.ok(propertyEnumerations > 0); assert.equal(bindingScopes, 0);
  assert.equal(globalThis.__hanlinStructuredMustNotRun, undefined);
  const ns = await fixture(t, 'nativescript');
  const response = await ns.query("import {Layout} from '@structured/components';const layout=new Layout();layout.text='kept';");
  assert.equal(response.visualStructuredValues.status, 'unsupported');
  assert.equal(response.visualStructuredValues.reasonCode, 'EXPO_ONLY');
});
