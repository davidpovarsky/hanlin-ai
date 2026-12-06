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
const hash = value => createHash('sha256').update(value).digest('hex');
const scalar = value => ({kind: 'scalar', scalar: value});
const record = entries => ({kind: 'record', members: Object.entries(entries).map(([name, value]) => ({name, value}))});
const array = items => ({kind: 'array', items});
const lengthValue = (unit, value) => record({unit: scalar(unit), value: scalar(value)});
const prefix = "import {Layout, Dip} from '@native-values/components';\nconst layout = new Layout();\n";
const saved = 'export const saved = "untouched";\n';

// Declaration fixtures consumed by the COMPLETE original authoring service.
// They are not shipped SDK/runtime replacements and authored code is never run.
async function fixture(t, engine = 'nativescript') {
  // Match the original compiler's canonical project path on macOS.
  const root = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-native-values-')));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const project = path.join(root, 'project'), sdkRoot = path.join(root, 'sdk');
  const name = '@native-values/components', pkg = path.join(sdkRoot, 'tooling/node_modules', name);
  const foreign = path.join(sdkRoot, 'tooling/node_modules/@foreign/data');
  await fs.mkdir(project, {recursive: true}); await fs.mkdir(pkg, {recursive: true}); await fs.mkdir(foreign, {recursive: true});
  await fs.writeFile(path.join(pkg, 'package.json'), JSON.stringify({name, version: '1.0.0-fixture', types: 'index.d.ts'}));
  await fs.writeFile(path.join(foreign, 'package.json'), JSON.stringify({name: '@foreign/data', version: '1.0.0-foreign', types: 'index.d.ts'}));
  await fs.writeFile(path.join(foreign, 'index.d.ts'), 'export interface Foreign { value: number; }\n');
  const declarations = [
    'import type {Foreign} from "@foreign/data";',
    'declare global { namespace JSX { interface Element {} interface IntrinsicAttributes {} } }',
    '/** Logical device-independent points. */ export type Dip = {readonly unit: "dip"; readonly value: number; note?: string};',
    '/** Physical pixels. */ export type Px = {readonly unit: "px"; readonly value: number; note?: string};',
    '/** Normalized fraction: 0.5 means 50 percent. */ export type PercentageRatio = number;',
    '/** Explicit percent record. */ export type Percent = {readonly unit: "%"; readonly value: PercentageRatio; note?: string};',
    'export type Length = number | "auto" | "initial" | "inherit" | "unset" | "revert" | "revert-layer" | "min-content" | "max-content" | "fit-content" | `\${number}px` | `\${number}%` | Dip | Px | Percent;',
    'export interface Point { label: string; amount: number; enabled?: boolean; }',
    'export declare class Color { red: number; }',
    'interface NestedOpaque { color: Color; }',
    'interface NestedForeign { data: Foreign; }',
    'interface Recursive { next: Recursive; }',
    'interface Wide {' + Array.from({length: 65}, (_, i) => 'p' + i + ': number;').join('') + '}',
    ...Array.from({length: 10}, (_, i) => 'interface Depth' + i + ' { next: ' + (i === 9 ? 'number' : 'Depth' + (i + 1)) + '; }'),
    ...Array.from({length: 45}, (_, i) => 'type Variant' + i + ' = {kind: "v' + i + '"; value: number};'),
    'export declare class Layout {',
    '  width: Length; height: Length; readonly readOnly: Length; get getOnly(): Length; private hidden: Length; protected guarded: Length;',
    '  points: Point[]; opaque: Color; nestedOpaque: NestedOpaque; foreign: Foreign; nestedForeign: NestedForeign;',
    '  recursive: Recursive; wide: Wide; deep: Depth0; indexed: {[key: string]: number}; tuple: [number, number]; unresolved: {value: unknown};',
    '  ambiguous: {value: number; unit?: "dip"} | {value: number; unit?: "px"};',
    '  nine: ' + Array.from({length: 9}, (_, i) => 'Variant' + i).join(' | ') + ';',
    '  many: ' + Array.from({length: 45}, (_, i) => 'Variant' + i).join(' | ') + ';',
    '}',
    'export declare function Chart(props: {data?: Point[]}): JSX.Element;'
  ].join('\n');
  await fs.writeFile(path.join(pkg, 'index.d.ts'), declarations);
  await fs.writeFile(path.join(sdkRoot, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {toolingRoot: 'tooling', packageVersions: {[name]: '1.0.0-fixture'}}}
  }));
  const file = engine === 'expo' ? 'App.tsx' : 'index.ts';
  for (const [name, content] of [
    ['hanlin.authoring.json', {schemaVersion: 1, engine, entry: file}],
    ['script.json', {name: 'Native value fixture', version: '1.0.0', hanlinRuntime: 'hanlin-' + engine}],
    ['package.json', {name: 'native-values-fixture', version: '1.0.0'}],
    ['tsconfig.json', {compilerOptions: {strict: true, target: 'ES2022', jsx: 'preserve'}, files: [file]}]
  ]) await fs.writeFile(path.join(project, name), JSON.stringify(content));
  await fs.writeFile(path.join(project, file), saved);
  const query = (source, extra = {}, selectedCompiler = compiler) => inspectMiniAppSource({
    projectRoot: project, engine, file, source, version: 23,
    position: engine === 'expo' ? source.lastIndexOf('<Chart') + 2 : source.lastIndexOf('layout.') + 2,
    includeVisualStructuredValues: true, ...extra
  }, {sdkRoot, compiler: selectedCompiler});
  return {query, project, sdkRoot, pkg, file};
}
function property(result) {
  const snapshot = result.visualNativeValues;
  assert.equal(snapshot?.status, 'supported', JSON.stringify(snapshot));
  assert.ok(snapshot.property, JSON.stringify(snapshot));
  return snapshot.property;
}
function branch(target, unit) {
  const result = target.branches.find(value => value.schema.fields?.some(field => field.name === 'unit' && field.schema.choices.includes(unit)));
  assert.ok(result, 'missing original unit ' + unit);
  return result;
}
function request(result, target, alternative, value) {
  const context = result.visualNativeValues.context;
  return {schemaVersion: 1, version: context.version, sourceSHA256: context.sourceSHA256,
    manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256,
    propertyID: target.id, branchID: alternative.id, value};
}
async function apply(f, source, before, target, alternative, value, extra = {}, selectedCompiler = compiler) {
  return f.query(source, {...extra, visualStructuredValuesEdit: request(before, target, alternative, value)}, selectedCompiler);
}
function accepted(response) {
  assert.equal(response.visualNativeValuesEdit?.status, 'proposed', JSON.stringify(response.visualNativeValuesEdit));
  return response.visualNativeValuesEdit;
}
function noTarget(result, code) {
  assert.equal(result.visualNativeValues?.property, undefined);
  assert.equal(result.visualNativeValues?.reasonCode, code, JSON.stringify(result.visualNativeValues));
}

test('original NativeScript unions expose all three length records despite many scalar and template arms', async t => {
  const f = await fixture(t), source = prefix + 'layout.width = {unit:"dip",value:8};';
  const result = await f.query(source), target = property(result);
  assert.equal(result.visualStructuredValues.status, 'unsupported');
  assert.equal(result.visualStructuredValues.reasonCode, 'EXPO_ONLY');
  assert.equal(target.branches.length, 3);
  assert.equal(target.opening.kind, 'branch');
  assert.equal(target.opening.branchID, branch(target, 'dip').id);
  assert.deepEqual(target.opening.value, lengthValue('dip', 8));
  assert.ok(result.visualNativeValues.unsupportedTypes.length > 8);
  assert.ok(result.visualNativeValues.unsupportedTypes.some(value => value.type.includes('${number}%')));
  assert.deepEqual(result.visualNativeValues.limits, structuredValueLimits);
  assert.deepEqual(result.visualNativeValues.context.properties, [], 'no binding candidate enumeration');
  assert.equal(target.provenance.packageName, '@native-values/components');
  const declaredSHA = hash(await fs.readFile(path.join(f.pkg, 'index.d.ts')));
  for (const alternative of target.branches) {
    assert.equal(alternative.provenance.sha256, declaredSHA);
    assert.equal(alternative.schema.fields.find(field => field.name === 'value').required, true);
  }
  assert.match(branch(target, '%').documentation, /0.5 means 50 percent/);
  assert.match(branch(target, '%').documentation, /PercentageRatio/);
  const legacyEdit = request(result, target, branch(target, 'dip'), lengthValue('dip', 9));
  delete legacyEdit.branchID;
  const legacyResponse = await f.query(source, {visualStructuredValuesEdit: legacyEdit});
  assert.equal(legacyResponse.visualStructuredValuesEdit.code, 'STRUCTURED_UNSUPPORTED_TARGET');
  assert.equal(legacyResponse.visualNativeValuesEdit.code, 'NATIVE_VALUES_INVALID_EDIT');
});

test('explicit alternative edits preserve Unicode and every byte outside the authenticated RHS', async t => {
  const f = await fixture(t), source = prefix + '// שלום 😀 e\u0301\r\nlayout.width = {value:8,unit:"dip"};\r\nconst tail = 42;';
  const before = await f.query(source), target = property(before), px = branch(target, 'px');
  const value = record({unit: scalar('px'), value: scalar(12.5), note: scalar('שלום 😀 e\u0301\n"quoted"')});
  const result = await apply(f, source, before, target, px, value), proposal = accepted(result);
  assert.equal(proposal.branchID, px.id);
  assert.deepEqual(proposal.value, value);
  assert.equal(proposal.expectedText, target.expectedText);
  assert.equal(proposal.source, source.slice(0, target.start) + proposal.replacement + source.slice(target.start + target.length));
  assert.equal(proposal.sourceSHA256, hash(proposal.source));
  const reopened = property(await f.query(proposal.source));
  assert.deepEqual(reopened.opening.value, value);
  assert.equal(reopened.opening.branchID, branch(reopened, 'px').id);
  assert.deepEqual(result.diagnostics, before.diagnostics);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('an original scalar opening permits only an explicit complete alternative and carries no number implicitly', async t => {
  const f = await fixture(t), source = prefix + 'layout.width = 0.5;';
  const before = await f.query(source), target = property(before), percent = branch(target, '%');
  assert.equal(target.opening.kind, 'scalar');
  assert.deepEqual(target.opening.value, scalar(0.5));
  assert.equal(target.opening.branchID, undefined);
  assert.equal((await apply(f, source, before, target, percent, record({unit: scalar('%')}))).visualNativeValuesEdit.code,
    'NATIVE_VALUES_INVALID_VALUE');
  const proposal = accepted(await apply(f, source, before, target, percent, lengthValue('%', 0.25)));
  assert.deepEqual(property(await f.query(proposal.source)).opening.value, lengthValue('%', 0.25));
  noTarget(await f.query(prefix + 'layout.width = "12%";'), 'READ_ONLY_EXPRESSION');
});

test('declared homogeneous arrays reuse the original ordered value policy and factory', async t => {
  const f = await fixture(t), source = prefix + 'layout.points = [{amount:1,label:"old"}];';
  const before = await f.query(source), target = property(before), alternative = target.branches[0];
  assert.equal(alternative.schema.kind, 'array');
  assert.deepEqual(target.opening.value.items[0].members.map(value => value.name), ['amount', 'label']);
  const value = array([record({label: scalar('חדש 😀'), amount: scalar(2), enabled: scalar(false)}), record({label: scalar(''), amount: scalar(-1)})]);
  const proposal = accepted(await apply(f, source, before, target, alternative, value));
  assert.deepEqual(property(await f.query(proposal.source)).opening.value, value);
});

test('original writable property and receiver authorities reject readonly private getter and foreign targets', async t => {
  const f = await fixture(t);
  for (const name of ['readOnly', 'getOnly', 'hidden', 'guarded'])
    noTarget(await f.query(prefix + 'layout.' + name + ' = {unit:"dip",value:1};'), 'READ_ONLY_PROPERTY');
  const local = 'class Local { width: {unit:"dip";value:number} = {unit:"dip",value:1}; } const layout = new Local(); layout.width={unit:"dip",value:2};';
  noTarget(await f.query(local), 'UNVERIFIED_COMPONENT');
  for (const [name, expression] of [['foreign', '{value:1}'], ['nestedForeign', '{data:{value:1}}']]) {
    const result = await f.query(prefix + 'layout.' + name + ' = ' + expression + ';');
    assert.equal(result.visualNativeValues.property, undefined);
    assert.ok(result.visualNativeValues.reasonCode);
  }
});

test('bindings calls shorthand spreads accessors computed keys and ambiguous literal openings remain read-only', async t => {
  const f = await fixture(t);
  for (const [setup, expression] of [
    ['const existing:Dip={unit:"dip",value:1};', 'existing'],
    ['function existing():Dip{return {unit:"dip",value:1};}', 'existing()'],
    ['const value=1;', '{unit:"dip",value}'],
    ['const extra={value:1};', '{unit:"dip",...extra}'],
    ['', '{unit:"dip",get value(){return 1;}}'],
    ['', '{unit:"dip",["value"]:1}'],
    ['', '{unit:"dip",value:1,value:2}'],
    ['', '{unit:"dip",value:-0}']
  ]) noTarget(await f.query(prefix + setup + 'layout.width = ' + expression + ';'), 'READ_ONLY_EXPRESSION');
  noTarget(await f.query(prefix + 'layout.ambiguous = {value:1};'), 'AMBIGUOUS_OPENING');
  const incomplete = prefix + 'layout.width = {unit:"dip",value:';
  assert.equal((await f.query(incomplete)).visualNativeValues.property, undefined);
});

test('runtime class objects and unsupported original record shapes never become constructor surrogates', async t => {
  const f = await fixture(t);
  for (const [name, expression] of [
    ['opaque', '{red:1}'], ['nestedOpaque', '{color:{red:1}}'], ['recursive', '{}'],
    ['wide', '{}'], ['deep', '{}'], ['indexed', '{key:1}'], ['tuple', '[1,2]'], ['unresolved', '{value:1}']
  ]) {
    const result = await f.query(prefix + 'layout.' + name + ' = ' + expression + ';');
    assert.equal(result.visualNativeValues.property, undefined, name);
    assert.ok(result.visualNativeValues.reasonCode, name);
  }
});

test('the original aggregate schema budget allows nine alternatives and visibly rejects exhaustion without truncation', async t => {
  const f = await fixture(t);
  const nine = property(await f.query(prefix + 'layout.nine = {kind:"v0",value:1};'));
  assert.equal(nine.branches.length, 9);
  const exhausted = await f.query(prefix + 'layout.many = {kind:"v0",value:1};');
  noTarget(exhausted, 'TYPE_BUDGET');
  assert.match(exhausted.visualNativeValues.reason, /aggregate schema budget/);
});

test('ordered exact keys and selected schemas reject duplicate unsafe missing and cross-alternative values', async t => {
  const f = await fixture(t), source = prefix + 'layout.width = {unit:"dip",value:1};';
  const before = await f.query(source), target = property(before), dip = branch(target, 'dip');
  const valid = lengthValue('dip', 2);
  for (const value of [
    {...valid, members: [...valid.members, valid.members[0]]},
    {...valid, members: [...valid.members, {name: 'é', value: scalar(1)}, {name: 'e\u0301', value: scalar(2)}]},
    {...valid, members: [...valid.members, {name: '__proto__', value: scalar('no')}]},
    {...valid, members: [...valid.members, {name: 'constructor', value: scalar('no')}]},
    lengthValue('px', 2), record({unit: scalar('dip')}), lengthValue('dip', null), lengthValue('dip', -0),
    lengthValue('dip', Infinity), lengthValue('dip', Number.MAX_SAFE_INTEGER + 1),
    record({unit: scalar('dip'), value: scalar(2), note: scalar('x'.repeat(262144))}),
    {...valid, replacement: 'escape()'}
  ]) assert.equal((await apply(f, source, before, target, dip, value)).visualNativeValuesEdit.code, 'NATIVE_VALUES_INVALID_VALUE');
  assert.equal((await apply(f, source, before, target, dip, target.opening.value)).visualNativeValuesEdit.code, 'NATIVE_VALUES_UNCHANGED');
});

test('Apply reauthenticates exact source SDK target and alternative identities and rejects combined requests', async t => {
  const f = await fixture(t), source = prefix + 'const note="é"; layout.width = {unit:"dip",value:1};';
  const before = await f.query(source), target = property(before), edit = request(before, target, branch(target, 'px'), lengthValue('px', 2));
  for (const [change, code] of [
    [{version: 24}, 'NATIVE_VALUES_STALE_SOURCE'], [{sourceSHA256: hash(source.normalize('NFD'))}, 'NATIVE_VALUES_STALE_SOURCE'],
    [{manifestSHA256: '0'.repeat(64)}, 'NATIVE_VALUES_STALE_SDK'], [{appleTypesSHA256: '0'.repeat(64)}, 'NATIVE_VALUES_STALE_SDK'],
    [{propertyID: '0'.repeat(64)}, 'NATIVE_VALUES_UNSUPPORTED_TARGET'], [{branchID: '0'.repeat(64)}, 'NATIVE_VALUES_UNSUPPORTED_TARGET'],
    [{replacement: 'execute()'}, 'NATIVE_VALUES_INVALID_EDIT']
  ]) assert.equal((await f.query(source, {visualStructuredValuesEdit: {...edit, ...change}})).visualNativeValuesEdit.code, code);
  for (const conflict of [{visualEdit: {}}, {visualBindingEdit: {}}, {visualCompositionEdit: {}}, {visualStructureEdit: {}}, {visualPropertyInsertionEdit: {}}])
    await assert.rejects(f.query(source, {...conflict, visualStructuredValuesEdit: edit}), /one visual edit/);
  await fs.writeFile(path.join(f.pkg, 'package.json'), JSON.stringify({name: '@native-values/components', version: 'unverified', types: 'index.d.ts'}));
  assert.equal((await f.query(source, {visualStructuredValuesEdit: edit})).visualNativeValuesEdit.status, 'rejected');
});

test('original comments and diagnostic multiplicity survive accepted edits and reject newly introduced identical errors', async t => {
  const f = await fixture(t);
  const source = prefix + 'layout.width = {unit:"dip", /* keep value */ value:1};const existing:number="old";';
  const before = await f.query(source), target = property(before), dip = branch(target, 'dip');
  const result = await apply(f, source, before, target, dip, lengthValue('dip', 3)), proposal = accepted(result);
  assert.ok(proposal.replacement.includes('/* keep value */'));
  assert.deepEqual(result.diagnostics, before.diagnostics);
  const added = record({unit: scalar('dip'), value: scalar(3), note: scalar('new field')});
  assert.equal((await apply(f, source, before, target, dip, added)).visualNativeValuesEdit.code, 'NATIVE_VALUES_COMMENT_STRUCTURE');
  const narrowed = prefix + 'const existing:number={} as Dip; layout.width=1;const checked:number=layout.width;';
  const position = narrowed.indexOf('layout.width=') + 2;
  const old = await f.query(narrowed, {position}), property_ = property(old);
  const rejected = await apply(f, narrowed, old, property_, branch(property_, 'dip'), lengthValue('dip', 2), {position});
  assert.equal(rejected.visualNativeValuesEdit.code, 'NATIVE_VALUES_NEW_DIAGNOSTICS');
  assert.deepEqual(rejected.diagnostics, old.diagnostics);
  assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
});

test('the same original service restores exact source and version after accepted failed and cancelled proposal analysis', async t => {
  const f = await fixture(t), source = prefix + 'layout.width={unit:"dip",value:1};';
  const before = await f.query(source), target = property(before), dip = branch(target, 'dip');
  const filename = path.join(f.project, f.file);
  for (const mode of ['accepted', 'failure', 'cancellation']) {
    let restored, version, changed = false, services = 0;
    const instrumented = {...compiler, createLanguageService(host) {
      services++;
      const service = compiler.createLanguageService(host);
      const current = () => { const snapshot = host.getScriptSnapshot(filename); return snapshot.getText(0, snapshot.getLength()); };
      return new Proxy(service, {get(actual, key) {
        if (key === 'dispose') return () => { restored = current(); version = host.getScriptVersion(filename); actual.dispose(); };
        if (key !== 'getProgram') return Reflect.get(actual, key);
        return () => new Proxy(actual.getProgram(), {get(program, name) {
          if (name !== 'getSemanticDiagnostics') return Reflect.get(program, name);
          return (...args) => {
            if (current() !== source) {
              changed = true;
              if (mode !== 'accepted') {
                const error = new Error('original native proposal ' + mode);
                if (mode === 'cancellation') error.name = 'AbortError';
                throw error;
              }
            }
            return program.getSemanticDiagnostics(...args);
          };
        }});
      }});
    }};
    const operation = apply(f, source, before, target, dip, lengthValue('dip', 2), {}, instrumented);
    if (mode === 'accepted') accepted(await operation);
    else await assert.rejects(operation, new RegExp('original native proposal ' + mode));
    assert.equal(services, 1); assert.equal(changed, true); assert.equal(restored, source);
    assert.equal(version, '23:binding-2');
  }
  assert.equal(await fs.readFile(filename, 'utf8'), saved);
});

test('native enumeration is explicitly opt-in and never queries binding candidates or executes authored source', async t => {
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
  const source = prefix + 'globalThis.__hanlinNativeValuesMustNotRun=true;layout.width={unit:"dip",value:1};';
  const ordinary = await f.query(source, {includeVisualStructuredValues: false}, instrumented);
  assert.equal(Object.hasOwn(ordinary, 'visualNativeValues'), false);
  assert.equal(Object.hasOwn(ordinary, 'visualStructuredValues'), false);
  assert.equal(propertyEnumerations, 0); assert.equal(bindingScopes, 0);
  property(await f.query(source, {}, instrumented));
  assert.ok(propertyEnumerations > 0); assert.equal(bindingScopes, 0);
  assert.equal(globalThis.__hanlinNativeValuesMustNotRun, undefined);
  const unsupported = await f.query(source, {runtimeKind: 'typeScript'});
  assert.equal(unsupported.visualNativeValues.status, 'unsupported');
});

test('the affected original Expo consumer retains insertion replacement and ordered values after exact policy extraction', async t => {
  const f = await fixture(t, 'expo'), head = "import {Chart} from '@native-values/components';\n";
  for (const opening of ['<Chart/>', '<Chart data={[{label:"old",amount:1}]}/>']) {
    const source = head + 'const view=' + opening + ';';
    const before = await f.query(source), snapshot = before.visualStructuredValues;
    assert.equal(Object.hasOwn(before, 'visualNativeValues'), false);
    const target = snapshot.properties.find(value => value.name === 'data'); assert.ok(target);
    const value = array([record({label: scalar('שלום 😀'), amount: scalar(2)})]);
    const edit = {schemaVersion: 1, version: snapshot.context.version, sourceSHA256: snapshot.context.sourceSHA256,
      manifestSHA256: snapshot.context.manifestSHA256, appleTypesSHA256: snapshot.context.appleTypesSHA256, propertyID: target.id, value};
    const response = await f.query(source, {visualStructuredValuesEdit: edit}), proposal = response.visualStructuredValuesEdit;
    assert.equal(proposal.status, 'proposed', JSON.stringify(proposal));
    assert.deepEqual((await f.query(proposal.source)).visualStructuredValues.properties.find(value => value.name === 'data').value, value);
    assert.equal(await fs.readFile(path.join(f.project, f.file), 'utf8'), saved);
  }
});
