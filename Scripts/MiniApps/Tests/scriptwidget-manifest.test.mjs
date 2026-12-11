import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {spawnSync} from 'node:child_process';
import {generateScriptWidgetManifest} from '../generate-scriptwidget-manifest.mjs';
import {validateScriptWidgetManifest} from '../scriptwidget/manifest-validation.mjs';
import {runMiniAppOperation, readMiniAppSDK} from '../../../AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const compilerLocation = process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript';
const ts = (await import(compilerLocation)).default;
const schema = JSON.parse(await fs.readFile(path.join(root, 'Scripts/MiniApps/scriptwidget/widget-manifest.schema.json')));
const original = () => ({
  formatVersion: 2, id: 'test.focus-controls', name: 'Focus controls', version: '1.0.0',
  runtimeVersion: '1.0', minimumRuntimeVersion: '1.6', entry: 'main.jsx',
  supportedFamilies: ['systemSmall'], permissions: ['storage'], networkDomains: [],
  actions: [{id: 'toggle-focus', title: 'Focus', systemImage: 'moon', function: 'toggleFocus'}],
  controls: [{id: 'focus', type: 'toggle', title: 'Focus', systemImage: 'moon',
    actionID: 'TOGGLE-FOCUS', stateKey: 'focus.enabled'}]
});
const validate = manifest => validateScriptWidgetManifest({
  text: JSON.stringify(manifest, null, 2), entry: 'main.jsx', compiler: ts, schema, exists: async name => name === 'main.jsx'
});

async function fixture(t) {
  const temporary = await fs.mkdtemp(path.join(process.env.HANLIN_AUTHORING_TMP ?? os.tmpdir(), 'scriptwidget-controls-'));
  t.after(() => fs.rm(temporary, {recursive: true, force: true}));
  const sdk = path.join(temporary, 'sdk'), project = path.join(temporary, 'project');
  await fs.mkdir(project);
  await fs.mkdir(sdk);
  await fs.cp(path.join(root, 'Scripts/MiniApps/scriptwidget'), path.join(sdk, 'scriptwidget'), {recursive: true});
  await fs.writeFile(path.join(sdk, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {scriptwidget: {
      toolingRoot: 'scriptwidget', tsconfigPath: 'scriptwidget/tsconfig.json',
      packageVersions: {'everettjf/scriptwidget': schema['x-original-contract'].sources[0].commit},
      docs: ['docs/miniapp-sdk/SCRIPTWIDGET_CONTROLS.md'],
      packageManifestSchemaPath: 'scriptwidget/widget-manifest.schema.json',
      packageManifestValidatorPath: 'scriptwidget/manifest-validation.mjs'
    }}
  }));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({
    name: 'Focus controls', version: '1.0.0', kind: 'widget', widgetEngine: 'scriptwidget',
    hanlinRuntime: 'scripting-jsc', entry: 'main.jsx',
    hanlinWidget: {abiVersion: 1, sourceFormat: 'jsx', families: ['systemSmall'], actions: []}
  }));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({
    schemaVersion: 1, engine: 'scriptwidget', entry: 'main.jsx', resources: ['data']
  }));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, checkJs: false, skipLibCheck: false},
    include: ['*.jsx', '*.ts']
  }));
  const manifest = {...original(), preview: 'images/preview.png'};
  const manifestText = JSON.stringify(manifest, null, 4) + '\n\n';
  await fs.writeFile(path.join(project, 'widget.json'), manifestText);
  await fs.mkdir(path.join(project, 'images'));
  await fs.writeFile(path.join(project, 'images/preview.png'), Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6uCYAAAAASUVORK5CYII=', 'base64'));
  await fs.mkdir(path.join(project, 'data'));
  await fs.writeFile(path.join(project, 'data/config.json'), '{"actual":"resource"}\n');
  await fs.writeFile(path.join(project, 'main.jsx'), [
    '// @ts-check',
    '/** @type {(string | undefined)[]} */',
    'const controlValues = [$widget["action-source"], $widget["action-id"], $widget["control-id"], $widget["control-value"], $widget["action-value"]];',
    '/** @type {string[]} */',
    'const controlEnvironment = [$getenv("action-source"), $getenv("control-id"), $getenv("control-value"), $getenv("action-value")];',
    'function toggleFocus() {',
    '  const enabled = $getenv("control-value");',
    '  $storage.setString("focus.enabled", enabled);',
    '}',
    '$render(<vstack><text>{$storage.getString("focus.enabled") ?? "false"}</text></vstack>);', ''
  ].join('\n'));
  const run = (operation, extra = {}) => runMiniAppOperation({
    operation, projectRoot: project, ...extra
  }, {sdkRoot: sdk, compiler: ts});
  return {temporary, sdk, project, run, manifestText};
}

test('manifest declarations/schema match the installed original source and provenance', async () => {
  const result = await generateScriptWidgetManifest({root, check: true});
  assert.equal(result.runtimeVersion, '1.0');
  assert.equal(result.nativeRuntimeVersion, '1.10');
  assert.ok(schema.$defs.WidgetPackagePermission.enum.includes('storage'));
  assert.equal(schema.$defs.WidgetPackageManifest.additionalProperties, false);
  assert.deepEqual(schema.$defs.WidgetPackageControlType.enum, ['button', 'toggle']);
});

test('genuine action references, legacy controls and nullable optional fields validate', async () => {
  const manifest = original();
  manifest.controls.push({id: 'legacy', type: 'button', title: 'Legacy', systemImage: 'play',
    action: 'legacyAction', actionID: null, stateKey: null});
  const result = await validate(manifest);
  assert.deepEqual(result.diagnostics, []);
});

test('installed network declarations preserve the generated wildcard and reject malformed hosts', async () => {
  for (const domain of ['*', 'example.com', '*.example.com', 'api.example.com']) {
    const manifest = {...original(), permissions: ['storage', 'network'], networkDomains: [domain]};
    assert.deepEqual((await validate(manifest)).diagnostics, [], domain);
  }
  for (const domain of ['Example.com', 'https://example.com', 'example.com/path', 'example.com:443',
    '.example.com', 'example.com.', 'api*.example.com', 'bad host', '']) {
    const manifest = {...original(), permissions: ['storage', 'network'], networkDomains: [domain]};
    const issue = (await validate(manifest)).diagnostics.find(item => item.originalCode === 'invalid_network_domain');
    assert.ok(issue, domain);
    assert.equal(issue.jsonPath, '/networkDomains/0');
    assert.ok(issue.line > 0 && issue.column > 0);
  }
  assert.ok((await validate({...original(), networkDomains: ['*']})).diagnostics
    .some(item => item.originalCode === 'undeclared_network'));
  assert.ok((await validate({...original(), permissions: ['storage', 'network']})).diagnostics
    .some(item => item.originalCode === 'missing_network_domains'));
});

test('deep original package paths preserve traversal and NAME_MAX boundaries', async () => {
  const entry = Array.from({length: 40}, (_, index) => 'nested' + index).join('/') + '/main.jsx';
  const manifest = {...original(), entry, preview: entry.replace('main.jsx', 'preview.png')};
  const run = value => validateScriptWidgetManifest({text: JSON.stringify(value), entry: value.entry,
    compiler: ts, schema, exists: async name => name === value.entry});
  assert.deepEqual((await run(manifest)).diagnostics, []);
  for (const invalid of [entry + '/../escape.jsx', '/' + entry, 'a//main.jsx',
    'x'.repeat(256) + '/main.jsx', 'a/\\bad/main.jsx']) {
    assert.ok((await run({...manifest, entry: invalid})).diagnostics.some(item => item.originalCode === 'invalid_entry'), invalid);
  }
});

test('original semantic and JSON shape errors include precise manifest locations', async () => {
  const cases = [
    ['missing_control_action', m => { m.controls[0].actionID = 'missing'; }],
    ['ambiguous_control_action', m => { m.controls[0].action = 'toggleFocus'; }],
    ['invalid_control_state', m => { delete m.controls[0].stateKey; }],
    ['control_storage', m => { m.permissions = []; }],
    ['button_control_state', m => { m.controls[0].type = 'button'; }],
    ['duplicate_controls', m => { m.controls.push({...m.controls[0], id: 'FOCUS'}); }],
    ['duplicate_actions', m => { m.actions.push({...m.actions[0], id: 'TOGGLE-FOCUS'}); }],
    ['unknown_manifest_field', m => { m.controls[0].inventedHandler = 'ignored'; }],
    ['unknown_manifest_field', m => { m.$schema = 'unsupported-in-original-widget.json'; }],
    ['invalid_manifest_field', m => { m.controls[0].type = 'slider'; }],
    ['invalid_entry_type', m => { m.entry = 'main.tsx'; }],
    ['entry_mismatch', m => { m.entry = 'other.jsx'; }],
    ['invalid_control_action', m => { delete m.controls[0].actionID; m.controls[0].action = 'not.a.function'; }]
  ];
  for (const [code, mutate] of cases) {
    const manifest = original(); mutate(manifest);
    const result = await validate(manifest);
    const diagnostic = result.diagnostics.find(item => item.originalCode === code);
    assert.ok(diagnostic, code + ': ' + JSON.stringify(result.diagnostics));
    assert.equal(diagnostic.file, 'widget.json');
    assert.ok(diagnostic.line > 0 && diagnostic.column > 0 && diagnostic.jsonPath);
  }
  const malformed = await validateScriptWidgetManifest({text: '{\n"controls": [}', entry: 'main.jsx', compiler: ts, schema});
  assert.equal(malformed.diagnostics[0].originalCode, 'invalid_manifest_json');
  assert.ok(malformed.diagnostics[0].line >= 2);
});

test('build keeps exact root widget.json, original JSX, declared assets and preview in a real archive', async t => {
  const f = await fixture(t);
  const archive = path.join(f.temporary, 'controls.zip');
  const cli = spawnSync(process.execPath, [path.join(root, 'Scripts/MiniApps/miniapp.mjs'), 'build',
    '--sdk', f.sdk, '--project', f.project, '--archive', archive], {
    encoding: 'utf8', env: {...process.env, HANLIN_AUTHORING_TYPESCRIPT: compilerLocation}
  });
  assert.equal(cli.status, 0, cli.stdout + cli.stderr);
  const result = JSON.parse(cli.stdout);
  assert.equal(result.succeeded, true);
  assert.equal(result.typecheck.checkJs, true);
  assert.equal(result.typecheck.strict, true);
  assert.equal(result.typecheck.skipLibCheck, false);
  const stage = result.preparedPackagePath;
  assert.equal(await fs.readFile(path.join(stage, 'widget.json'), 'utf8'), f.manifestText);
  assert.equal(await fs.readFile(path.join(stage, 'source/widget.json'), 'utf8'), f.manifestText);
  assert.deepEqual(await fs.readFile(path.join(stage, 'images/preview.png')),
    await fs.readFile(path.join(f.project, 'images/preview.png')));
  const listing = spawnSync('python3', ['-c',
    'import json,sys,zipfile; z=zipfile.ZipFile(sys.argv[1]); print(json.dumps(z.namelist()))', archive], {encoding: 'utf8'});
  assert.equal(listing.status, 0, listing.stderr);
  for (const name of ['widget.json', 'main.jsx', 'source/widget.json', 'data/config.json', 'images/preview.png'])
    assert.ok(JSON.parse(listing.stdout).includes(name), name);
  const author = JSON.parse(await fs.readFile(path.join(stage, 'hanlin.authoring.json')));
  assert.ok(author.compiledHashes['widget.json']);
  const check = await f.run('validate', {projectRoot: stage});
  assert.equal(check.succeeded, true, JSON.stringify(check));
  const sdk = await readMiniAppSDK(f.sdk, {engine: 'scriptwidget'});
  assert.equal(sdk.selectedEngine.packageManifestSchemaPath, 'scriptwidget/widget-manifest.schema.json');
});

test('original JSX semantic errors use the actual TypeScript compiler even with checkJs disabled in project config', async t => {
  const f = await fixture(t);
  await fs.appendFile(path.join(f.project, 'main.jsx'), '\n/** @type {number} */\nconst wrong = "wrong";\n');
  const result = await f.run('build');
  const error = result.diagnostics.find(item => item.code === 'TS2322');
  assert.ok(error, JSON.stringify(result));
  assert.equal(error.file, 'main.jsx');
  assert.ok(error.line >= 8);
  assert.equal(result.preparedPackagePath, undefined);
});

test('manifest declarations reject incorrect control shapes in the authoring type environment', async t => {
  const f = await fixture(t);
  await fs.writeFile(path.join(f.project, 'contract.ts'), [
    'const manifest: WidgetPackageManifest = ' + JSON.stringify(original()) + ';',
    'const broken: WidgetPackageControl = {id:"x", type:"toggle", title:"X", systemImage:"moon", actionID:"toggle-focus"};',
    ''
  ].join('\n'));
  const result = await f.run('validate');
  assert.equal(result.succeeded, false);
  assert.ok(result.diagnostics.some(item => item.file === 'contract.ts' && item.line === 2 && item.code === 'TS2322'), JSON.stringify(result));
  assert.ok(!result.diagnostics.some(item => item.file === 'contract.ts' && item.line === 1), JSON.stringify(result));
});


test('changed original semantic rules cannot silently publish a stale authoring validator', async t => {
  const temporary = await fs.mkdtemp(path.join(process.env.HANLIN_AUTHORING_TMP ?? os.tmpdir(), 'scriptwidget-manifest-drift-'));
  t.after(() => fs.rm(temporary, {recursive: true, force: true}));
  const relative = 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common';
  const network = 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFetch.swift';
  const paths = [relative + '/ScriptMetadata.swift', relative + '/ScriptWidgetPackage.swift', network];
  for (const name of paths) {
    await fs.mkdir(path.dirname(path.join(temporary, name)), {recursive: true});
    await fs.copyFile(path.join(root, name), path.join(temporary, name));
  }
  const metadata = await fs.readFile(path.join(root, paths[0]), 'utf8');
  assert.ok(metadata.includes('actions.count > 16'));
  await fs.writeFile(path.join(temporary, paths[0]), metadata.replace('actions.count > 16', 'actions.count > 17'));
  await assert.rejects(generateScriptWidgetManifest({root: temporary}), /manifest validation changed/);
  await fs.writeFile(path.join(temporary, paths[0]), metadata);
  const policy = await fs.readFile(path.join(root, network), 'utf8');
  assert.ok(policy.includes('if value == "*" { return true }'));
  await fs.writeFile(path.join(temporary, network), policy.replace('if value == "*" { return true }', 'if value == "*" { return false }'));
  await assert.rejects(generateScriptWidgetManifest({root: temporary}), /manifest validation changed/);
});

const settingsManifest = () => ({
  ...original(), minimumRuntimeVersion: '1.10', permissions: ['storage', 'calendar', 'bluetooth'],
  settings: [
    {key: 'enabled', type: 'toggle', title: 'Enabled', default: true},
    {key: 'layout', type: 'choice', title: 'Layout', options: [{value: 'small', title: 'Small'}, {value: 'large', title: 'Large'}], default: 'large'},
    {key: 'message', type: 'text', title: 'Message', default: 'שלום', maxLength: 4, placeholder: 'Text'},
    {key: 'amount', type: 'number', title: 'Amount', min: 0, max: 2, step: 0.5, default: 1.5},
    {key: 'day', type: 'date', title: 'Date', default: '2000-02-29'},
    {key: 'tint', type: 'color', title: 'Color', default: '#AABBCC'},
    {key: 'place', type: 'place', title: 'Place'},
    {key: 'calendar', type: 'calendar', title: 'Calendar'}
  ]
});

test('original Settings 1.0 and Bluetooth manifests work through the existing authoring route', async t => {
  const manifest = settingsManifest();
  assert.deepEqual((await validate(manifest)).diagnostics, []);
  assert.deepEqual((await validate({...manifest, settings: null})).diagnostics, []);
  const canonicalChoice = settingsManifest();
  canonicalChoice.settings[1].options = [{value: '\u00E9', title: 'Lowercase'}, {value: '\u00C9', title: 'Uppercase'}];
  canonicalChoice.settings[1].default = 'e\u0301';
  const originalChoiceBytes = JSON.stringify(canonicalChoice);
  const canonicalResult = await validate(canonicalChoice);
  assert.deepEqual(canonicalResult.diagnostics, []);
  assert.equal(JSON.stringify(canonicalResult.manifest), originalChoiceBytes);
  const boundary = {...manifest, settings: Array.from({length: 24}, (_, index) => ({
    key: 'setting' + index, type: 'text', title: 'T'.repeat(40), maxLength: 500,
    placeholder: 'P'.repeat(80), default: 'ש'.repeat(500)
  }))};
  assert.deepEqual((await validate(boundary)).diagnostics, []);
  const f = await fixture(t);
  await fs.writeFile(path.join(f.project, 'widget.json'), JSON.stringify(manifest));
  await fs.writeFile(path.join(f.project, 'settings.ts'), [
    'const manifest: WidgetPackageManifest = ' + JSON.stringify(manifest) + ';',
    'const absentDefault: WidgetPackageSetting = {key: "optional", type: "toggle", title: "Optional", default: null};',
    'const value: ScriptWidgetSettingValue | undefined = $settings.message;',
    'void [manifest, absentDefault, value];',
    ''
  ].join('\n'));
  const result = await f.run('validate');
  assert.equal(result.succeeded, true, JSON.stringify(result));
  assert.ok(schema.$defs.WidgetPackagePermission.enum.includes('bluetooth'));
  assert.deepEqual(schema.$defs.WidgetPackageSetting.type, 'object');
  assert.deepEqual(schema.$defs.WidgetSettingValue.type, ['boolean', 'number', 'string']);
});

test('original settings validation rejects invalid defaults, bounds, fields and permission versions', async t => {
  const cases = [
    ['settings version', m => { m.minimumRuntimeVersion = '1.6'; m.permissions = ['storage', 'calendar']; }, 'settings_runtime'],
    ['Bluetooth version', m => { m.minimumRuntimeVersion = '1.8'; }, 'bluetooth_runtime'],
    ['empty settings', m => { m.settings = []; }, 'empty_settings'],
    ['too many settings', m => { m.settings = Array.from({length: 25}, (_, i) => ({key: 'setting' + i, type: 'toggle', title: 'Enabled'})); }, 'too_many_settings'],
    ['invalid key', m => { m.settings[0].key = '_enabled'; }, 'invalid_setting_key'],
    ['case-insensitive keys', m => { m.settings[0].key = 'fooBar'; m.settings[1].key = 'foobar'; }, 'duplicate_settings'],
    ['unknown kind', m => { m.settings[0].type = 'secret'; }, 'invalid_setting_type'],
    ['blank title', m => { m.settings[0].title = '\t \u00A0'; }, 'invalid_setting_title'],
    ['long title', m => { m.settings[0].title = 'T'.repeat(41); }, 'invalid_setting_title'],
    ['toggle default', m => { m.settings[0].default = 'true'; }, 'invalid_setting_default'],
    ['kind-specific fields', m => { m.settings[0].max = 1; }, 'invalid_setting_field'],
    ['empty options', m => { m.settings[1].options = []; }, 'invalid_setting_options'],
    ['too many options', m => { m.settings[1].options = Array.from({length: 17}, (_, i) => ({value: String(i), title: String(i)})); delete m.settings[1].default; }, 'invalid_setting_options'],
    ['duplicate option', m => { m.settings[1].options[1].value = 'small'; }, 'invalid_setting_options'],
    ['canonically equivalent options', m => { m.settings[1].options = [{value: '\u00E9', title: 'First'}, {value: 'e\u0301', title: 'Second'}]; delete m.settings[1].default; }, 'invalid_setting_options'],
    ['control character option', m => { m.settings[1].options[0].value = 'bad\u007F'; }, 'invalid_setting_options'],
    ['unknown choice default', m => { m.settings[1].default = 'missing'; }, 'invalid_setting_default'],
    ['fractional text bound', m => { m.settings[2].maxLength = 4.5; }, 'invalid_setting_length'],
    ['large text bound', m => { m.settings[2].maxLength = 501; }, 'invalid_setting_length'],
    ['long text default', m => { m.settings[2].default += '!'; }, 'invalid_setting_default'],
    ['long placeholder', m => { m.settings[2].placeholder = 'P'.repeat(81); }, 'invalid_setting_placeholder'],
    ['number range', m => { m.settings[3].max = 0; }, 'invalid_setting_range'],
    ['number step', m => { m.settings[3].step = 0; }, 'invalid_setting_range'],
    ['number default', m => { m.settings[3].default = false; }, 'invalid_setting_default'],
    ['invalid date', m => { m.settings[4].default = '2001-02-29'; }, 'invalid_setting_default'],
    ['out-of-range date', m => { m.settings[4].default = '1800-01-01'; }, 'invalid_setting_default'],
    ['lowercase color', m => { m.settings[5].default = '#aabbcc'; }, 'invalid_setting_default'],
    ['place default', m => { m.settings[6].default = 'Home'; }, 'invalid_setting_field'],
    ['calendar permission', m => { m.permissions = ['storage', 'bluetooth']; }, 'setting_calendar_permission'],
    ['unknown setting field', m => { m.settings[0].unknown = true; }, 'unknown_manifest_field'],
    ['non-scalar default', m => { m.settings[0].default = {}; }, 'invalid_manifest_field'],
    ['unknown option field', m => { m.settings[1].options[0].unknown = true; }, 'unknown_manifest_field']
  ];
  for (const [name, mutate, code] of cases) await t.test(name, async () => {
    const manifest = settingsManifest();
    mutate(manifest);
    const result = await validate(manifest);
    const issue = result.diagnostics.find(item => item.originalCode === code);
    assert.ok(issue, name + ': ' + JSON.stringify(result));
    assert.ok(issue.line > 0 && issue.column > 0 && issue.jsonPath.startsWith('/'), name);
  });
});

test('new original Settings semantic changes still stop manifest generation', async t => {
  const temporary = await fs.mkdtemp(path.join(process.env.HANLIN_AUTHORING_TMP ?? os.tmpdir(), 'scriptwidget-settings-contract-'));
  t.after(() => fs.rm(temporary, {recursive: true, force: true}));
  const common = 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common';
  const paths = [common + '/ScriptMetadata.swift', common + '/ScriptWidgetPackage.swift',
    'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFetch.swift'];
  for (const name of paths) {
    await fs.mkdir(path.dirname(path.join(temporary, name)), {recursive: true});
    await fs.copyFile(path.join(root, name), path.join(temporary, name));
  }
  const file = path.join(temporary, paths[0]), source = await fs.readFile(file, 'utf8');
  for (const [before, after] of [
    ['static let maximumSettings = 24', 'static let maximumSettings = 25'],
    ['case number(Double)', 'case number(Int)'],
    ['static let runtimeVersion = "1.7"', 'static let runtimeVersion = "1.8"']
  ]) {
    assert.ok(source.includes(before));
    await fs.writeFile(file, source.replace(before, after));
    await assert.rejects(generateScriptWidgetManifest({root: temporary}), /manifest validation changed/);
  }
});
