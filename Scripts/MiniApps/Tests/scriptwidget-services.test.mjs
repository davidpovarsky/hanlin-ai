import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp, readFile, writeFile, rm, cp} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {generateScriptWidgetServiceTypes} from '../generate-scriptwidget-service-types.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const sdk = path.join(root, 'Scripts/MiniApps/scriptwidget');
const compilerPath = process.env.HANLIN_AUTHORING_TYPESCRIPT;
assert.ok(compilerPath, 'Set HANLIN_AUTHORING_TYPESCRIPT to the original installed TypeScript compiler.');
const ts = (await import(compilerPath.startsWith('file:') ? compilerPath : pathToFileURL(compilerPath).href)).default;
async function diagnostics(source, declarationsRoot = sdk) {
  const definitions = ['components.d.ts', 'host-globals.d.ts'].map(name => path.join(declarationsRoot, name));
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-native-types-'));
  try {
    const file = path.join(temporary, 'consumer.tsx');
    await writeFile(file, source);
    const program = ts.createProgram([...definitions, file], {
      strict: true, skipLibCheck: false, noEmit: true, target: ts.ScriptTarget.ES2023,
      module: ts.ModuleKind.ESNext, moduleResolution: ts.ModuleResolutionKind.Bundler,
      jsx: ts.JsxEmit.Preserve, lib: ['lib.es2023.d.ts'], types: []
    });
    return ts.getPreEmitDiagnostics(program).map(item => ({
      code: item.code, message: ts.flattenDiagnosticMessageText(item.messageText, '\n'),
      file: item.file?.fileName, line: item.file && item.start !== undefined ? item.file.getLineAndCharacterOfPosition(item.start).line + 1 : undefined
    }));
  } finally { await rm(temporary, {recursive: true, force: true}); }
}

test('generated API inventory agrees with actual installed native exports and original catalog provenance', async () => {
  const result = await generateScriptWidgetServiceTypes({root, check: true});
  assert.equal(result.nativeObjects, 25);
  assert.equal(result.nativeMethods, 125);
  assert.equal(result.globals, 43);
  const manifest = JSON.parse(await readFile(path.join(sdk, 'native-api.json'), 'utf8'));
  const methods = manifest.bindings.flatMap(binding => binding.methods.map(method => binding.global + '.' + method.name));
  const errors = await diagnostics(methods.map(method => 'void ' + method + ';').join('\n'));
  assert.deepEqual(errors, []);
  assert.ok(manifest.sources.every(file => /^[a-f0-9]{64}$/.test(file.sha256)));
});

test('real TypeScript accepts typed original services, nullable results, native await and JSX', async () => {
  const errors = await diagnostics(`
async function widget() {
  const weather = await $weather.forecast({latitude: 31.8, longitude: 35.2, hours: 6});
  const temperature: number = weather.hours[0].temperatureC;
  const place: string = (await $maps.search({query: "park", latitude: 31.8, longitude: 35.2}))[0].name;
  const status: string = (await $notifications.schedule({key: "daily", title: "Title", body: "Body", daily: {hour: 9, minute: 0}})).status;
  const events = await $calendar.events({calendarIDs: ["calendar"]});
  const allDay: boolean = events.items[0].allDay;
  const completedAt: string | null = (await $reminders.items()).items[0].completedAt;
  const image: string = (await $photos.items({limit: 1})).items[0].image;
  const metric: number | null = (await $health.dailyStatistics({metric: "steps"})).items[0].value;
  const energy: number | null = (await $health.workouts()).items[0].energyKcal;
  const title: string | null = (await $music.current()).title;
  const username: string | null = (await $services.profile("github")).username;
  const document = await $icloud.readJSON("shared");
  await $icloud.writeJSON("shared", {value: 1}, document.revision);
  const object: ScriptWidgetJSONObject | ScriptWidgetJSON[] = await $documents.readJSON("document");
  const body: string = await $fetch("https://example.com");
  const chained: void = $http.get("https://example.com").then(value => value.length, reason => String(reason));
  $storage.set("snapshot", {temperature, place});
  $storage.compareAndSetJSON("value", {}, {number: 1});
  const xml: string = $xml.parse("<root>text</root>").text;
  $render(<vstack><text>{temperature}</text><text>{place}</text></vstack>);
}
void widget;
`);
  assert.deepEqual(errors, []);
});

test('real TypeScript reports wrong native options, nullable results, unsupported Promise APIs and missing methods', async () => {
  const cases = [
    ['$weather.forecast({latitude: "north", longitude: 35});', 2322],
    ['$notifications.schedule({key: "daily", title: "Title", body: "Body"});', 2345],
    ['$home.setPower({id: "lamp", on: "yes"});', 2322],
    ['$calendar.events({calenderIDs: ["typo"]});', 2561],
    ['$health.dailyStatistics({metric: "cpu"});', 2322],
    ['$http.get("https://example.com").catch(() => {});', 2339],
    ['console.warn("not an original export");', 2339],
    ['async function weatherNullability() { const precipitation: number = (await $weather.forecast({latitude: 0, longitude: 0})).hours[0].precipitationMM; }', 2322],
    ['$services.profile("imaginary-provider");', 2345],
    ['$icloud.writeJSON("doc", {value: 1}, 42);', 2345],
    ['async function invalid() { const title: string = (await $music.current()).title; }', 2322],
    ['$reminders.setCompleted({requestID: "id", listID: "list", id: "reminder", completed: "yes"});', 2322],
  ];
  const errors = await diagnostics(cases.map(([source]) => source).join('\n'));
  for (let index = 0; index < cases.length; index++)
    assert.ok(errors.some(item => item.code === cases[index][1] && item.line === index + 1),
      'Missing expected real diagnostic for line ' + (index + 1) + ': ' + JSON.stringify(errors));
  assert.equal(errors.length, cases.length);
});

test('a new original native method cannot silently receive a fabricated result schema', async () => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-api-drift-'));
  try {
    for (const relative of ['Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift',
      'Scripts/MiniApps/native-presentations.d.ts',
      'Scripts/MiniApps/scriptwidget']) {
      await cp(path.join(root, relative), path.join(temporary, relative), {recursive: true});
    }
    const file = path.join(temporary, 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeWeather.swift');
    const source = await readFile(file, 'utf8');
    await writeFile(file, source.replace('static func forecast(', 'static func newlyAddedNativeOperation() -> ScriptWidgetRuntimePromise\n    static func forecast('));
    await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output: path.join(temporary, 'generated')}),
      /Missing original native result schema: \$weather.newlyAddedNativeOperation/);
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('actual presentation bindings preserve native context, regions, action values and diagnostics', async () => {
  const source = `
const context = $getenv("presentation");
if (context) { const text: string = context.inputText; const kind: "snippet" | "share" | "translationUI" | "keyboard" | "notificationUI" = context.kind; }
const supportedKinds: ScriptWidgetPresentationContext["kind"][] = ["snippet", "share", "translationUI", "keyboard", "notificationUI"];
void supportedKinds;
if ($widget.presentation) { const replacementAllowed: boolean = $widget.presentation.allowsReplacement; }
$presentation.expandSheet();
$presentation.finish("Selected replacement");
$presentation.finish(null);
$component("Caption", (props: {text: string}) => <text>{props.text}</text>);
$dynamic_island({minimal: <text>Ready</text>, expanded: {leading: <text>Leading</text>}});
$render(<button onClick="search" actionParameters={{query: "שלום"}}><text>Search</text></button>);
const event: ScriptWidgetActionEvent<{query: string}> = {parameters: {query: "שלום"}, value: true};
`;
  assert.deepEqual(await diagnostics(source), []);
  const errors = await diagnostics([
    '$dynamic_island({minimal: "not an element"});',
    '$presentation.finish(42);',
    '$render(<button actionParameters={{run: () => 1}}>Invalid</button>);',
    'const contextKind = $getenv("presentation").kind;',
    'const unsupportedPresentationKind: ScriptWidgetPresentationContext["kind"] = "unsupported";'
  ].join('\n'));
  assert.ok(errors.some(item => item.code === 2322 && item.line === 1));
  assert.ok(errors.some(item => item.code === 2345 && item.line === 2));
  assert.ok(errors.some(item => item.code === 2322 && item.line === 3));
  assert.ok(errors.some(item => item.code === 2339 && item.line === 4));
  assert.ok(errors.some(item => item.code === 2322 && item.line === 5));
  assert.equal(errors.length, 5);
});


test('freshly generated action parameters retain the real JSON typing contract', async () => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-action-types-'));
  try {
    const generated = path.join(temporary, 'scriptwidget');
    await cp(sdk, generated, {recursive: true});
    await generateScriptWidgetServiceTypes({root, output: generated});
    assert.deepEqual(await diagnostics(
      '$render(<button onClick="select" actionParameters={{text: "שלום", count: 1, selected: true, values: [null]}}><text>Select</text></button>);',
      generated), []);
    const errors = await diagnostics(
      '$render(<button actionParameters={{run: () => 1}}>Invalid</button>);', generated);
    assert.equal(errors.length, 1);
    assert.equal(errors[0].code, 2322);
    assert.equal(await readFile(path.join(generated, 'original-api.d.ts'), 'utf8'),
      await readFile(path.join(sdk, 'original-api.d.ts'), 'utf8'));
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('native action parameter bindings reject conversion, payload and registration drift', async () => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-action-drift-'));
  try {
    for (const relative of ['Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift',
      'Scripts/MiniApps/native-presentations.d.ts',
      'Scripts/MiniApps/scriptwidget']) {
      await cp(path.join(root, relative), path.join(temporary, relative), {recursive: true});
    }
    const host = path.join(temporary,
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetRuntime.swift');
    const original = await readFile(host, 'utf8');
    for (const [before, after] of [
      ['let nativeActionParameters = try HanlinWidgetJSON.object(actionParameters)', 'let nativeActionParameters = NSNull()'],
      ['["parameters": nativeActionParameters]', '["discardedParameters": nativeActionParameters]'],
      ['forKeyedSubscript: "__hanlinEvent" as NSString', 'forKeyedSubscript: "__unboundActionEvent" as NSString'],
    ]) {
      assert.ok(original.includes(before));
      await writeFile(host, original.replace(before, after));
      await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output: path.join(temporary, 'generated')}),
        /Native action parameter binding changed/);
    }
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('the original compiler checks explicit snippet results in both original engine surfaces', async () => {
  const effectModule = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  const valid = await diagnostics([
    'import type {NativePresentationEffect, NativePresentationContext} from ' + effectModule + ';',
    'const context: NativePresentationContext = {kind: "share", sessionID: "exact-id", inputText: "", parameters: null, allowsReplacement: false};',
    'void context;',
    '$presentation.setResult({label: "שלום", selected: [true, null, 3]});',
    '$presentation.setResult(null);',
    'const effect: NativePresentationEffect = {output: {confirmed: true, items: []}};',
    'void effect;'
  ].join('\n'));
  assert.deepEqual(valid, []);
  const invalid = await diagnostics([
    'import type {NativePresentationEffect} from ' + effectModule + ';',
    '$presentation.setResult(undefined);',
    '$presentation.setResult(() => 1);',
    'const effect: NativePresentationEffect = {output: {callback: () => 1}};',
    'void effect;'
  ].join('\n'));
  assert.equal(invalid.length, 3);
  assert.ok(invalid.every(item => item.code === 2345 || item.code === 2322));
});

test('generated original context and public native context agree for Share without widening to arbitrary surfaces', async () => {
  const effectModule = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  assert.deepEqual(await diagnostics([
    'import type {NativePresentationContext, NativePresentationKind} from ' + effectModule + ';',
    'declare const original: ScriptWidgetPresentationContext;',
    'declare const publicContext: NativePresentationContext;',
    'const publicFromOriginal: NativePresentationContext = original;',
    'const originalFromPublic: ScriptWidgetPresentationContext = publicContext;',
    'const nativeKind: NativePresentationKind = original.kind;',
    'const originalKind: ScriptWidgetPresentationKind = publicContext.kind;',
    'const context = $getenv("presentation");',
    'if (context && context.kind === "share") { const share: "share" = context.kind; $presentation.setResult({session: context.sessionID}); }',
    'if ($widget.presentation?.kind === "share") { const share: "share" = $widget.presentation.kind; }',
    'void [publicFromOriginal, originalFromPublic, nativeKind, originalKind];'
  ].join('\n')), []);
  const errors = await diagnostics([
    'const foreground: ScriptWidgetPresentationKind = "foreground";',
    '$presentation.setResult(new Date());',
    '$presentation.setResult(1n);'
  ].join('\n'));
  assert.equal(errors.length, 3);
  assert.ok(errors.some(item => item.code === 2322 && item.line === 1));
  assert.ok(errors.filter(item => item.code === 2345).length === 2);
});

test('new native surface kinds cannot silently leave exported authoring declarations stale', async () => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-surface-drift-'));
  try {
    for (const relative of ['Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift',
      'Scripts/MiniApps/native-presentations.d.ts',
      'Scripts/MiniApps/scriptwidget']) {
      await cp(path.join(root, relative), path.join(temporary, relative), {recursive: true});
    }
    const file = path.join(temporary, 'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift');
    const source = await readFile(file, 'utf8');
    assert.ok(source.includes('case snippet, share, translationUI, keyboard, notificationUI'));
    await writeFile(file, source.replace('case snippet, share, translationUI, keyboard, notificationUI',
      'case snippet, share, translationUI, keyboard, notificationUI, futureSurface'));
    await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output: path.join(temporary, 'generated')}),
      /Public NativePresentationKind differs from the original native surface kinds/);
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('published ScriptWidget native selection example passes the original strict TypeScript compiler', async () => {
  const guide = await readFile(path.join(root, 'docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md'), 'utf8');
  const marker = '<!-- miniapp-snippet: native.selection.scriptwidget -->\n' + String.fromCharCode(96).repeat(3) + 'tsx\n';
  const start = guide.indexOf(marker);
  assert.ok(start >= 0);
  const end = guide.indexOf('\n' + String.fromCharCode(96).repeat(3), start + marker.length);
  assert.ok(end >= 0);
  assert.deepEqual(await diagnostics(guide.slice(start + marker.length, end)), []);
});

test('OpenUI declarations preserve legacy widget typing and narrow the original shared manifest', async () => {
  const module = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  const errors = await diagnostics([
    'import type {NativePresentationDefinition, OpenUIPresentationDefinition, NativePresentationDeclaration, NativePresentationManifest} from ' + module + ';',
    'const legacy: NativePresentationDefinition = {engine: "scriptwidget", sourcePath: "native/panel.tsx", sourceFormat: "tsx"};',
    'const explicitWidget: NativePresentationDefinition = {...legacy, contentType: "widget"};',
    'const rich: OpenUIPresentationDefinition = {contentType: "openUI", sourcePath: "native/form.openui", profileID: "hanlin.standard", profileVersion: 1, resultStateKey: "$result"};',
    'const plainFormKey: OpenUIPresentationDefinition = {...rich, resultStateKey: "contact"};',
    'const manifest: NativePresentationManifest = {entrypoints: [{id: "form", kind: "appIntent", sourcePath: "bundle.js", exportedSymbol: "EditContact"}], nativePresentations: {form: rich, legacy: explicitWidget}};',
    'function inspect(value: NativePresentationDeclaration) { if (value.contentType === "openUI") { const profile: string = value.profileID; const key: string = value.resultStateKey; void [profile, key]; } else { const engine: "expo" | "scriptwidget" = value.engine; void engine; } }',
    'inspect(legacy); inspect(rich); void [manifest, plainFormKey];'
  ].join('\n'));
  assert.deepEqual(errors, []);
});

test('OpenUI manifest typing rejects ambiguous engines and incomplete or unknown declarations', async () => {
  const module = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  const cases = [
    '{contentType: "openUI", sourcePath: "form.openui", profileID: "hanlin.standard", profileVersion: 1}',
    '{contentType: "openUI", sourcePath: "form.openui", profileID: "hanlin.standard", profileVersion: "1", resultStateKey: "$result"}',
    '{contentType: "openUI", sourcePath: "form.openui", profileID: "hanlin.standard", profileVersion: 1, resultStateKey: "$result", engine: "scriptwidget"}',
    '{contentType: null, sourcePath: "panel.tsx", engine: "scriptwidget", sourceFormat: "tsx"}',
    '{contentType: "futureRenderer", sourcePath: "panel.tsx", engine: "scriptwidget", sourceFormat: "tsx"}'
  ];
  for (const value of cases) {
    const errors = await diagnostics('import type {NativePresentationDeclaration} from ' + module + ';\nconst declaration: NativePresentationDeclaration = ' + value + ';\nvoid declaration;');
    assert.ok(errors.length > 0, 'Invalid authored declaration must be rejected: ' + value);
    assert.ok(errors.every(error => [2322, 2353, 2741].includes(error.code)), JSON.stringify(errors));
  }
});

test('OpenUI documentation metadata is accepted by the original strict TypeScript compiler', async () => {
  const guide = await readFile(path.join(root, 'docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md'), 'utf8');
  const marker = '<!-- miniapp-snippet: native.openui.declaration -->\n' + String.fromCharCode(96).repeat(3) + 'json\n';
  const start = guide.indexOf(marker);
  assert.ok(start >= 0);
  assert.equal(guide.indexOf(marker, start + marker.length), -1);
  const end = guide.indexOf('\n' + String.fromCharCode(96).repeat(3), start + marker.length);
  assert.ok(end >= 0);
  const literal = guide.slice(start + marker.length, end);
  const declaration = JSON.parse(literal);
  assert.equal(declaration.contentType, 'openUI');
  assert.equal(declaration.resultStateKey, '$result');
  const module = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  assert.deepEqual(await diagnostics('import type {OpenUIPresentationDefinition} from ' + module + ';\nconst declaration: OpenUIPresentationDefinition = ' + literal + ';\nvoid declaration;'), []);
});

test('file JSON reads preserve native undefined results', async t => {
  await t.test('undefined is handled while object fields retain their original JSON type', async () => {
    const errors = await diagnostics([
      'const absent: ReturnType<typeof $file.readJSON> = undefined;',
      'const object: ReturnType<typeof $file.readJSON> = {title: "שלום", nested: [null, true, 3]};',
      'const value = $file.readJSON("array.json");',
      'if (value !== undefined) { const member: ScriptWidgetJSON = value.title; void member; }',
      'void [absent, object];'
    ].join('\n'));
    assert.deepEqual(errors, [], 'The native absent return must be handled as undefined: ' + JSON.stringify(errors));
  });
  await t.test('unguarded object use receives the original strict compiler diagnostics', async () => {
    const errors = await diagnostics([
      'const object: ScriptWidgetJSONObject = $file.readJSON("array.json");',
      'const value = $file.readJSON("array.json");',
      'const member: ScriptWidgetJSON = value.title;'
    ].join('\n'));
    assert.equal(errors.length, 2, JSON.stringify(errors));
    assert.ok(errors.some(error => error.code === 2322 && error.line === 1), JSON.stringify(errors));
    assert.ok(errors.some(error => error.code === 18048 && error.line === 3), JSON.stringify(errors));
  });
  await t.test('JSON null and arrays are not substituted for the native dictionary result', async () => {
    const errors = await diagnostics([
      'const nullValue: ReturnType<typeof $file.readJSON> = null;',
      'const arrayValue: ReturnType<typeof $file.readJSON> = [];'
    ].join('\n'));
    assert.equal(errors.length, 2, JSON.stringify(errors));
    for (const line of [1, 2])
      assert.ok(errors.some(error => error.code === 2322 && error.line === line), JSON.stringify(errors));
  });
});

test('unrefined optional synchronous native results require an explicit result schema', async t => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-optional-result-drift-'));
  try {
    for (const relative of ['Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift',
      'Scripts/MiniApps/native-presentations.d.ts',
      'Scripts/MiniApps/scriptwidget']) {
      await cp(path.join(root, relative), path.join(temporary, relative), {recursive: true});
    }
    const file = path.join(temporary, 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeWeather.swift');
    const source = await readFile(file, 'utf8');
    const output = path.join(temporary, 'Scripts/MiniApps/scriptwidget');
    for (const swiftType of ['String?', 'String!', '[String]?', '[AnyHashable: Any]!']) {
      await t.test(swiftType + ' cannot become a non-optional result', async () => {
        await writeFile(file, source.replace('static func forecast(',
          'static func newlyAddedNativeResult() -> ' + swiftType + '\n    static func forecast('));
        await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output}),
          /Missing original native optional result schema: \$weather\.newlyAddedNativeResult/);
      });
    }
    await t.test('non-optional primitives retain the original fallback', async () => {
      await writeFile(file, source.replace('static func forecast(',
        'static func newlyAddedNativeResult() -> String\n    static func forecast('));
      await generateScriptWidgetServiceTypes({root: temporary, output});
      assert.deepEqual(await diagnostics(
        'const result: string = $weather.newlyAddedNativeResult();\nvoid result;', output), []);
    });
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('runtime 1.10 exports preserve native settings, audio nullability and catalog availability', async () => {
  assert.deepEqual(await diagnostics([
    'async function currentAPIs() {',
    '  const settings: ScriptWidgetSettings = {enabled: true, amount: 1.5, label: "שלום", date: null, place: {name: "Home", latitude: 31.8, longitude: 35.2}, missing: undefined};',
    '  const value: ScriptWidgetSettingValue | undefined = $settings.place;',
    '  if (value !== null && typeof value === "object") { const latitude: number = value.latitude; void latitude; }',
    '  const absent: ReturnType<typeof $system.audioOutput> = null;',
    '  const unknown: ReturnType<typeof $system.audioOutput> = {name: "Speakers", kind: "speaker", volume: null, muted: null};',
    '  const output = $system.audioOutput();',
    '  if (output) { const volume: number | null = output.volume; const muted: boolean | null = output.muted; void [volume, muted]; }',
    '  const devices = await $bluetooth.devices();',
    '  const status: "ok" = devices.status;',
    '  const level: number = devices.items[0].battery.level;',
    '  const charging: boolean | null = devices.items[0].charging;',
    '  const available: boolean = $bluetooth.isAvailable();',
    '  const permission: string = $bluetooth.authorizationStatus();',
    '  const cpu: number = $system.cpuUsage();',
    '  const network: number = $system.networkThroughput().receivedBytesPerSecond;',
    '  const supported: boolean = $system.supports("audioOutput");',
    '  const futureName: boolean = $system.supports("future-api");',
    '  void [settings, absent, unknown, status, level, charging, available, permission, cpu, network, supported, futureName];',
    '}',
    'void currentAPIs;'
  ].join('\n')), []);
  const manifest = JSON.parse(await readFile(path.join(sdk, 'native-api.json'), 'utf8'));
  const {dataAPICatalog} = await import(pathToFileURL(path.join(sdk, 'upstream/dataAPICatalog.js')).href);
  const method = id => {
    const [global, name] = id.split('.');
    return manifest.bindings.find(item => item.global === global)?.methods.find(item => item.name === name);
  };
  for (const id of ['$bluetooth.isAvailable', '$bluetooth.authorizationStatus', '$bluetooth.devices',
    '$system.cpuUsage', '$system.networkThroughput', '$system.audioOutput', '$system.supports']) {
    const original = dataAPICatalog.find(item => item.id === id);
    assert.ok(original, id);
    assert.deepEqual(method(id)?.availability, Object.fromEntries(['platforms', 'minimumRuntimeVersion', 'authorization', 'operation']
      .filter(key => original[key] !== undefined).map(key => [key, original[key]])), id);
  }
  for (const id of ['$bluetooth.devices', '$system.cpuUsage', '$system.networkThroughput'])
    assert.deepEqual(method(id).availability.platforms, ['macos'], id);
  assert.equal(method('$bluetooth.devices').availability.minimumRuntimeVersion, '1.9');
  assert.equal(method('$system.audioOutput').availability.minimumRuntimeVersion, '1.10');
  assert.equal(method('$system.audioOutput').availability.operation, 'read');
  assert.ok(manifest.globals.includes('$settings'));
  assert.ok(!manifest.globals.includes('$settings_resolve'));
  assert.deepEqual(manifest.valueBindings.map(({global, returnType, readOnly, lazy, minimumRuntimeVersion}) =>
    ({global, returnType, readOnly, lazy, minimumRuntimeVersion})), [
    {global: '$settings', returnType: 'ScriptWidgetSettings', readOnly: true, lazy: true, minimumRuntimeVersion: '1.7'}
  ]);
});

test('runtime 1.10 types reject settings mutation, fabricated device fields and unchecked audio', async () => {
  const cases = [
    ['$settings.enabled = false;', [2542]],
    ['const place = $settings.place; if (place !== null && typeof place === "object") place.latitude = 0;', [2540]],
    ['const output: ScriptWidgetAudioOutput = $system.audioOutput();', [2322]],
    ['const volume: number = $system.audioOutput()!.volume;', [2322]],
    ['const muted: boolean = $system.audioOutput()!.muted;', [2322]],
    ['const devices: ScriptWidgetBluetoothDevices = {status: "ok", items: [{name: "Mouse", kind: "mouse", battery: {level: 0.5}, charging: "unknown"}]};', [2322]],
    ['const devices2: ScriptWidgetBluetoothDevices = {status: "ok", items: [{name: "Headphones", kind: "headphones", battery: {left: 0.5}, charging: null}]};', [2353]],
    ['$system.setVolume(0.5);', [2339]],
    ['$bluetooth.connect("device");', [2339]],
    ['$settings_resolve();', [2304]]
  ];
  const errors = await diagnostics(cases.map(([source]) => source).join('\n'));
  for (const [index, [, codes]] of cases.entries())
    assert.ok(errors.some(error => error.line === index + 1 && codes.includes(error.code)),
      'Missing real compiler diagnostic for line ' + (index + 1) + ': ' + JSON.stringify(errors));
  assert.equal(errors.length, cases.length, JSON.stringify(errors));
});

test('settings declarations reject drift in the original lazy readonly resolver', async t => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), 'scriptwidget-settings-drift-'));
  try {
    for (const relative of ['Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget',
      'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift',
      'Scripts/MiniApps/native-presentations.d.ts',
      'Scripts/MiniApps/scriptwidget'])
      await cp(path.join(root, relative), path.join(temporary, relative), {recursive: true});
    const file = path.join(temporary, 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetRuntime.swift');
    const source = await readFile(file, 'utf8');
    for (const [name, before, after] of [
      ['lazy caching', 'if (cached === undefined)', 'if (true)'],
      ['root freezing', 'cached = Object.freeze(values);', 'cached = values;'],
      ['place freezing', 'Object.freeze(values[key])', 'values[key]'],
      ['immutable global', 'configurable: false, enumerable: false, get()', 'configurable: true, enumerable: false, get()'],
      ['saved value resolution', 'WidgetPackageSettings.resolve(declarations, saved: saved)', 'WidgetPackageSettings.resolve(declarations, saved: nil)'],
      ['private resolver removal', 'delete globalThis.$settings_resolve;', 'void globalThis.$settings_resolve;']
    ]) {
      await t.test(name, async () => {
        assert.ok(source.includes(before), name);
        await writeFile(file, source.replace(before, after));
        await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output: path.join(temporary, 'generated')}),
          /Original settings value or read-only lazy binding changed/);
      });
    }
    await writeFile(file, source);
    const metadataFile = path.join(temporary, 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptMetadata.swift');
    const metadata = await readFile(metadataFile, 'utf8');
    assert.ok(metadata.includes('case number(Double)'));
    await writeFile(metadataFile, metadata.replace('case number(Double)', 'case number(Int)'));
    await assert.rejects(generateScriptWidgetServiceTypes({root: temporary, output: path.join(temporary, 'generated')}),
      /Original settings value or read-only lazy binding changed/);
  } finally { await rm(temporary, {recursive: true, force: true}); }
});

test('the original compiler checks both exact contextual snippet result examples from the public guide', async () => {
  const guide = await readFile(path.join(root, 'docs/miniapp-sdk/SCRIPTWIDGET_AUTHORING.md'), 'utf8');
  function fragment(id) {
    const marker = '<!-- miniapp-snippet: ' + id + ' -->\n~~~ts\n';
    const start = guide.indexOf(marker);
    assert.ok(start >= 0, 'Missing labelled guide fragment: ' + id);
    assert.equal(guide.indexOf(marker, start + marker.length), -1);
    const end = guide.indexOf('\n~~~', start + marker.length);
    assert.ok(end > start, 'Missing closing guide fence: ' + id);
    return guide.slice(start + marker.length, end + 1);
  }
  const result = fragment('widget.snippet-result');
  const effect = fragment('widget.expo-result-effect');
  const effectModule = JSON.stringify(path.join(root, 'Scripts/MiniApps/native-presentations.d.ts'));
  // Supply only the callback's typed inputs/return context; retain the guide body verbatim.
  const callback = body => [
    'import type {NativePresentationPropsEffect, WidgetActionJSON} from ' + effectModule + ';',
    'function select(props: Record<string, WidgetActionJSON>, value: WidgetActionJSON): NativePresentationPropsEffect & {selected: WidgetActionJSON} {',
    body,
    '}'
  ].join('\n');
  assert.deepEqual(await diagnostics(result), []);
  assert.deepEqual(await diagnostics(callback(effect)), []);

  const invalidResult = result.replace('accepted: true', 'accepted: () => true');
  assert.notEqual(invalidResult, result);
  const resultErrors = await diagnostics(invalidResult);
  assert.equal(resultErrors.length, 1, JSON.stringify(resultErrors));
  assert.ok(resultErrors.every(item => item.code === 2345 || item.code === 2322));

  const invalidEffect = effect.replace('output: { selected: value }', 'output: { selected: () => value }');
  assert.notEqual(invalidEffect, effect);
  const effectErrors = await diagnostics(callback(invalidEffect));
  assert.equal(effectErrors.length, 1, JSON.stringify(effectErrors));
  assert.ok(effectErrors.every(item => item.code === 2345 || item.code === 2322));
});
