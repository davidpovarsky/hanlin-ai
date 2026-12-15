import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {createRequire} from 'node:module';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {pathToFileURL} from 'node:url';
import {runInNewContext} from 'node:vm';
import {runMiniAppOperation, readMiniAppSDK} from '../miniapp-authoring.mjs';

const compilerLocation = process.env.HANLIN_AUTHORING_TYPESCRIPT ?? 'typescript';
const ts = (await import(compilerLocation)).default;
const compilerPackage = path.dirname(createRequire(import.meta.url).resolve(
  compilerLocation.startsWith('file:') ? new URL('../package.json', compilerLocation).pathname : 'typescript/package.json'));

async function fixture(t, engine = 'nativescript') {
  const root = await fs.mkdtemp(path.join(process.env.HANLIN_AUTHORING_TMP ?? os.tmpdir(), 'hanlin-authoring-'));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const sdk = path.join(root, 'sdk');
  const project = path.join(root, 'project');
  await fs.mkdir(path.join(sdk, 'original', 'node_modules'), {recursive: true});
  await fs.mkdir(project);
  await fs.symlink(compilerPackage, path.join(sdk, 'original', 'node_modules', 'typescript'), 'dir');
  await fs.writeFile(path.join(sdk, 'original', 'package.json'), JSON.stringify({private: true}));
  await fs.writeFile(path.join(sdk, 'miniapp-sdk.json'), JSON.stringify({
    schemaVersion: 1, engines: {[engine]: {
      toolingRoot: 'original', typescriptPath: 'original/node_modules/typescript/lib/typescript.js',
      packageVersions: {typescript: ts.version, '@nativescript/core': '9.1.0', '@nativescript/ios': '9.1.0'},
      docs: ['guide.md']
    }}
  }));
  await fs.writeFile(path.join(sdk, 'guide.md'), 'Original declarations are available through the SDK.');
  await fs.writeFile(path.join(project, 'package.json'), JSON.stringify({name: 'authoring-test', version: '1.0.0'}));
  await fs.writeFile(path.join(project, 'script.json'), JSON.stringify({
    name: 'Authoring test', version: '1.0.0',
    hanlinRuntime: engine === 'scriptwidget' ? 'scripting-jsc' : 'hanlin-' + engine,
    ...(engine === 'scriptwidget' ? {widgetEngine: 'scriptwidget', hanlinWidget: {abiVersion: 1, sourceFormat: 'tsx', families: ['systemSmall'], actions: []}} : {}),
    entrypoints: [{id: 'share', kind: 'share', sourcePath: 'nativescript/app/bundle.mjs'}]
  }));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({
    schemaVersion: 1, engine, entry: engine === 'scriptwidget' ? 'widget.tsx' : 'index.ts',
    resources: ['data.json']
  }));
  await fs.writeFile(path.join(project, 'data.json'), '{"actual":"resource"}');
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {strict: true, module: 'ESNext', moduleResolution: 'Bundler', target: 'ES2022',
      noEmit: true, skipLibCheck: false}, include: ['*.ts', '*.tsx']
  }));
  const entry = path.join(project, engine === 'scriptwidget' ? 'widget.tsx' : 'index.ts');
  await fs.writeFile(entry, 'export const answer: number = 42;\n');
  const run = (operation, extra = {}) => runMiniAppOperation({operation, engine, projectRoot: project, ...extra}, {sdkRoot: sdk, compiler: ts});
  return {root, sdk, project, entry, run};
}

test('real TypeScript reports semantic errors with original source locations', async t => {
  const f = await fixture(t);
  await fs.writeFile(f.entry, 'export const good: number = 1;\nexport const bad: number = "wrong";\n');
  const result = await f.run('validate');
  assert.equal(result.succeeded, false);
  const error = result.diagnostics.find(item => item.code === 'TS2322');
  assert.ok(error, JSON.stringify(result));
  assert.equal(error.file, 'index.ts');
  assert.equal(error.line, 2);
  assert.ok(error.column > 0 && error.endColumn > error.column);
  assert.equal(result.sdk.compilerVersion, ts.version);
});

test('validation uses actual original package declarations from the supplied SDK', async t => {
  const f = await fixture(t);
  await fs.writeFile(f.entry, 'import type {CompilerOptions} from "typescript";\nexport const options: CompilerOptions = {target: "invented"};\n');
  const report = await f.run('validate');
  assert.equal(report.succeeded, false);
  assert.ok(report.diagnostics.some(item => item.code === 'TS2322' && item.message.includes('ScriptTarget')), JSON.stringify(report));
  assert.ok(!report.diagnostics.some(item => item.code === 'TS2307'), JSON.stringify(report));
});

test('NativeScript package emits a runnable ESM graph and retains exact editable sources', async t => {
  const f = await fixture(t);
  const source = 'import {sum} from "./helper";\nexport {sum} from "./helper";\nexport const answer: number = sum(40, 2);\nexport const later = () => import("./helper");\n';
  await fs.writeFile(f.entry, source);
  await fs.writeFile(path.join(f.project, 'helper.ts'), 'export function sum(a: number, b: number): number { return a + b; }\n');
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const stage = report.preparedPackagePath;
  assert.equal(await fs.readFile(path.join(stage, 'source', 'index.ts'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(stage, 'nativescript/app/modules/data.json'), 'utf8'), '{"actual":"resource"}');
  const script = JSON.parse(await fs.readFile(path.join(stage, 'script.json')));
  assert.equal(script.entry, 'nativescript/app/bundle.mjs');
  assert.equal(script.entrypoints[0].id, 'share');
  const runtimePackage = JSON.parse(await fs.readFile(path.join(stage, 'nativescript/app/package.json')));
  assert.deepEqual(runtimePackage.hanlinNativeScript.plugins, {});
  const authoring = JSON.parse(await fs.readFile(path.join(stage, 'hanlin.authoring.json')));
  assert.equal(authoring.sourceRoot, 'source');
  assert.equal(authoring.sourceHashes['index.ts'].length, 64);
  const app = path.join(stage, 'nativescript/app');
  assert.equal(await fs.readFile(path.join(app, 'bundle.mjs'), 'utf8'), 'import "./modules/index.mjs";\n');
  const emitted = await fs.readFile(path.join(app, 'modules/index.mjs'), 'utf8');
  assert.match(emitted, /import \{ sum \} from "\.\/helper.mjs"/);
  assert.match(emitted, /export \{ sum \} from "\.\/helper.mjs"/);
  assert.match(emitted, /import\("\.\/helper.mjs"\)/);
  assert.match(emitted, /sourceMappingURL=index.mjs.map/);
  await assert.rejects(fs.stat(path.join(app, 'modules/index.js')), {code: 'ENOENT'});
  const module = await import(pathToFileURL(path.join(app, 'modules/index.mjs')).href);
  assert.equal(module.answer, 42);
  assert.equal(module.sum(20, 22), 42);
  assert.equal((await module.later()).sum(1, 2), 3);
  const map = JSON.parse(await fs.readFile(path.join(app, 'modules/index.mjs.map')));
  assert.equal(map.file, 'index.mjs');
  assert.equal(map.sourcesContent[0], source);
});

test('NativeScript preserves authored CommonJS JavaScript and its source-map mode', async t => {
  const f = await fixture(t);
  await fs.rm(f.entry);
  const source = 'module.exports = {answer: 42};\n';
  await fs.writeFile(path.join(f.project, 'index.js'), source);
  await fs.writeFile(path.join(f.project, 'globals.d.ts'), 'declare const module: {exports: {answer: number}};\n');
  const authoringPath = path.join(f.project, 'hanlin.authoring.json');
  const authoring = JSON.parse(await fs.readFile(authoringPath));
  authoring.entry = 'index.js';
  await fs.writeFile(authoringPath, JSON.stringify(authoring));
  const configPath = path.join(f.project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath));
  Object.assign(config.compilerOptions, {allowJs: true, checkJs: true});
  config.include = ['*.ts', '*.js'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report.diagnostics));
  const app = path.join(report.preparedPackagePath, 'nativescript/app');
  assert.equal(await fs.readFile(path.join(app, 'bundle.mjs'), 'utf8'), 'import "./modules/index.js";\n');
  const emitted = await fs.readFile(path.join(app, 'modules/index.js'), 'utf8');
  const context = {module: {exports: {}}};
  runInNewContext(emitted, context);
  assert.equal(context.module.exports.answer, 42);
  await assert.rejects(fs.stat(path.join(app, 'modules/index.mjs')), {code: 'ENOENT'});
  const map = JSON.parse(await fs.readFile(path.join(app, 'modules/index.js.map')));
  assert.equal(map.file, 'index.js');
  assert.equal(map.sourcesContent[0], source);
});

test('import rechecks retained source and ignores a stale successful report', async t => {
  const f = await fixture(t);
  const build = await f.run('build');
  assert.equal(build.succeeded, true, JSON.stringify(build));
  await fs.writeFile(path.join(build.preparedPackagePath, 'source/index.ts'), 'export const answer: number = "broken";\n');
  const check = await f.run('validate', {projectRoot: build.preparedPackagePath});
  assert.equal(check.succeeded, false);
  assert.ok(check.diagnostics.some(item => item.code === 'TS2322'));
});

test('ScriptWidget keeps original source and its explicit ABI declaration', async t => {
  const f = await fixture(t, 'scriptwidget');
  const source = await fs.readFile(f.entry, 'utf8');
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.equal(await fs.readFile(path.join(report.preparedPackagePath, 'widget.tsx'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(report.preparedPackagePath, 'source/widget.tsx'), 'utf8'), source);
  const script = JSON.parse(await fs.readFile(path.join(report.preparedPackagePath, 'script.json')));
  assert.equal(script.widgetEngine, 'scriptwidget');
  assert.equal(script.hanlinWidget.abiVersion, 1);
});

test('failed typecheck emits no package', async t => {
  const f = await fixture(t);
  await fs.writeFile(f.entry, 'export const answer: boolean = 42;\n');
  const report = await f.run('build');
  assert.equal(report.succeeded, false);
  assert.equal(report.preparedPackagePath, undefined);
  await assert.rejects(fs.stat(path.join(f.project, '.hanlin-build')), {code: 'ENOENT'});
});

test('a requested existing output directory is preserved', async t => {
  const f = await fixture(t);
  const outputDirectory = path.join(f.root, 'existing');
  await fs.mkdir(outputDirectory);
  await fs.writeFile(path.join(outputDirectory, 'keep.txt'), 'keep');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, false);
  assert.equal(await fs.readFile(path.join(outputDirectory, 'keep.txt'), 'utf8'), 'keep');
});

test('SDK discovery reads its real manifest and requested documentation', async t => {
  const f = await fixture(t);
  const manifest = await readMiniAppSDK(f.sdk, {engine: 'nativescript'});
  assert.equal(manifest.selectedEngine.packageVersions.typescript, ts.version);
  assert.equal(manifest.manifestSHA256.length, 64);
  assert.equal(manifest.files, undefined);
  assert.equal(manifest.inventory.resource, 'miniapp-sdk.json');
  assert.ok(manifest.selectedEngine.packageResources.some(item => item.name === 'typescript' && item.types.endsWith('typescript.d.ts')));
  const doc = await readMiniAppSDK(f.sdk, {resource: 'guide.md'});
  assert.match(doc.content, /Original declarations/);
  await assert.rejects(readMiniAppSDK(f.sdk, {resource: '../project/index.ts'}), /leaves/);
});

test('bundle-only imports do not receive a fabricated source typecheck pass', async t => {
  const f = await fixture(t);
  await fs.rm(path.join(f.project, 'hanlin.authoring.json'));
  const report = await f.run('validate');
  assert.equal(report.succeeded, false);
  assert.match(report.diagnostics[0].message, /source entry/);
});

test('modified compiled output is rejected even when retained TypeScript is still valid', async t => {
  const f = await fixture(t);
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  await fs.appendFile(path.join(report.preparedPackagePath, 'nativescript/app/bundle.mjs'), '\nthrow new Error("changed");\n');
  const check = await f.run('validate', {projectRoot: report.preparedPackagePath});
  assert.equal(check.succeeded, false);
  assert.ok(check.diagnostics.some(item => item.code === 'MINIAPP_COMPILED_OUTPUT_CHANGED'));
});


test('the real CLI archives and revalidates retained source, diagnostics and output identity', async t => {
  const f = await fixture(t);
  // Runtime host preparation executes this same test from a temporary copy.
  // Its CLI still belongs to the actual repository that prepared the host.
  const repository = process.env.HANLIN_MINIAPP_REPOSITORY_ROOT
    ?? fileURLToPath(new URL('../../../../../../', import.meta.url));
  const cli = path.join(repository, 'Scripts/MiniApps/miniapp.mjs');
  assert.ok((await fs.stat(cli)).isFile(), 'The real repository CLI must exist.');
  const archive = path.join(f.root, 'MiniApp.hanlinNativeScript');
  const reportPath = path.join(f.root, 'report.json');
  const build = spawnSync(process.execPath, [cli, 'build', '--engine', 'nativescript', '--sdk', f.sdk,
    '--project', f.project, '--archive', archive, '--report', reportPath], {
      encoding: 'utf8', cwd: path.join(f.sdk, 'original'),
      env: {...process.env, HANLIN_AUTHORING_TYPESCRIPT: 'typescript'}
    });
  assert.equal(build.status, 0, build.stderr + build.stdout);
  const report = JSON.parse(await fs.readFile(reportPath));
  assert.equal(report.archivePath, archive);
  const extracted = path.join(f.root, 'imported');
  const unpack = spawnSync('python3', ['-c',
    'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])', archive, extracted], {encoding: 'utf8'});
  assert.equal(unpack.status, 0, unpack.stderr);
  const check = await f.run('validate', {projectRoot: extracted});
  assert.equal(check.succeeded, true, JSON.stringify(check));
  // The ordinary CLI must also load the compiler from its supplied SDK without
  // inheriting this test process's optional compiler override.
  const ordinaryEnvironment = {...process.env};
  delete ordinaryEnvironment.HANLIN_AUTHORING_TYPESCRIPT;
  const validate = spawnSync(process.execPath, [cli, 'validate', '--engine', 'nativescript',
    '--sdk', f.sdk, '--project', extracted], {encoding: 'utf8', env: ordinaryEnvironment});
  assert.equal(validate.status, 0, validate.stderr + validate.stdout);
  assert.equal(JSON.parse(validate.stdout).sdk.compilerVersion, ts.version);
  const map = JSON.parse(await fs.readFile(path.join(extracted, 'nativescript/app/modules/index.mjs.map')));
  assert.equal(map.sourcesContent[0], await fs.readFile(f.entry, 'utf8'));
});


test('compiler-used sources named build or dist survive source retention and archive revalidation', async t => {
  const f = await fixture(t);
  await fs.mkdir(path.join(f.project, 'src/build'), {recursive: true});
  await fs.mkdir(path.join(f.project, 'dist'), {recursive: true});
  await fs.writeFile(path.join(f.project, 'src/build/config.ts'), 'export const left: number = 40;\n');
  await fs.writeFile(path.join(f.project, 'dist/authored.ts'), 'export const right: number = 2;\n');
  await fs.writeFile(f.entry, 'import {left} from "./src/build/config";\nimport {right} from "./dist/authored";\nexport const answer: number = left + right;\n');
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.match(await fs.readFile(path.join(report.preparedPackagePath, 'source/src/build/config.ts'), 'utf8'), /40/);
  assert.match(await fs.readFile(path.join(report.preparedPackagePath, 'source/dist/authored.ts'), 'utf8'), /2/);
  const checked = await f.run('validate', {projectRoot: report.preparedPackagePath});
  assert.equal(checked.succeeded, true, JSON.stringify(checked));
});


test('NativeScript preserves the original npm runtime package rather than leaving an unresolved bare import', async t => {
  const f = await fixture(t);
  await fs.writeFile(path.join(f.project, 'package.json'), JSON.stringify({name: 'original-module-test', dependencies: {typescript: ts.version}}));
  await fs.writeFile(f.entry, 'import original from "typescript";\nexport const actualVersion: string = original.version;\n');
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const app = path.join(report.preparedPackagePath, 'nativescript/app');
  const copied = await fs.readFile(path.join(app, 'node_modules/typescript/lib/typescript.js'));
  assert.deepEqual(copied, await fs.readFile(path.join(compilerPackage, 'lib/typescript.js')));
  const module = await import(pathToFileURL(path.join(app, 'modules/index.mjs')).href);
  assert.equal(module.actualVersion, ts.version);
  await assert.rejects(fs.stat(path.join(app, 'node_modules/@nativescript/core')), {code: 'ENOENT'});
});

test('dedicated assistant build preserves the app entry without executing it and validates named exports', async t => {
  const f = await fixture(t);
  await fs.writeFile(f.entry, 'throw new Error("APP_ENTRYPOINT_MUST_NOT_RUN");\nexport {};\n');
  await fs.writeFile(path.join(f.project, 'echo.ts'),
    'export function echo(args: {query: string}, context: {configuration: {scope: string}; actionID: string; caller: string}) {\n'
    + '  return {query: args.query, configuration: context.configuration, actionID: context.actionID, caller: context.caller};\n}\n');
  const script = JSON.parse(await fs.readFile(path.join(f.project, 'script.json'), 'utf8'));
  script.entrypoints.push({id: 'echo-tool', kind: 'assistantTool', sourcePath: 'assistant/echo/bundle.mjs',
    assistantTool: {title: 'Echo', summary: 'Echo the configured request', actions: [
      {id: 'echo', title: 'Echo', summary: 'Echo args and context',
        inputSchema: {type: 'object', properties: {query: {type: 'string'}}, required: ['query']}}
    ]}});
  await fs.writeFile(path.join(f.project, 'script.json'), JSON.stringify(script));
  const author = JSON.parse(await fs.readFile(path.join(f.project, 'hanlin.authoring.json'), 'utf8'));
  author.assistantTools = {'echo-tool': 'echo.ts'};
  await fs.writeFile(path.join(f.project, 'hanlin.authoring.json'), JSON.stringify(author));
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const stage = report.preparedPackagePath;
  const prepared = JSON.parse(await fs.readFile(path.join(stage, 'assistant/echo/package.json'), 'utf8'));
  assert.equal(prepared.main, 'bundle.mjs');
  assert.equal(prepared.hanlinRuntime, 'hanlin-nativescript');
  const toolBundle = await fs.readFile(path.join(stage, 'assistant/echo/bundle.mjs'), 'utf8');
  assert.match(toolBundle, /import \* as tool from "\.\/modules\/echo\.mjs"/);
  await assert.rejects(fs.stat(path.join(stage, 'assistant/echo/modules/echo.js')), {code: 'ENOENT'});
  const toolMap = JSON.parse(await fs.readFile(path.join(stage, 'assistant/echo/modules/echo.mjs.map'), 'utf8'));
  assert.equal(toolMap.file, 'echo.mjs');
  assert.match(await fs.readFile(path.join(stage, 'source/echo.ts'), 'utf8'), /context.configuration/);
  const registered = new Map(), previous = globalThis.HanlinNativeServicesBridge;
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
    registerRequestHandlerCapabilityHandler: (id, capability, callback) => {
      assert.equal(capability, 'assistant-tool'); registered.set(id, callback);
    }
  })};
  try {
    // This validates the actual generated JS wrapper in Node. The separate
    // native integration suite owns original NativeScript VM execution.
    await import(pathToFileURL(path.join(stage, 'assistant/echo/bundle.mjs')).href);
    assert.deepEqual([...registered.keys()], ['echo']);
    const response = await new Promise((resolve, reject) => registered.get('echo')('caller',
      JSON.stringify({arguments: {query: 'hello'}, configuration: {scope: 'chosen'}}),
      (value, error) => error ? reject(new Error(error)) : resolve(JSON.parse(value))));
    assert.deepEqual(response, {query: 'hello', configuration: {scope: 'chosen'}, actionID: 'echo', caller: 'caller'});
  } finally {
    if (previous === undefined) delete globalThis.HanlinNativeServicesBridge;
    else globalThis.HanlinNativeServicesBridge = previous;
  }
  script.entrypoints.at(-1).assistantTool.actions[0].exportedSymbol = 'missing';
  await fs.writeFile(path.join(f.project, 'script.json'), JSON.stringify(script));
  const invalid = await f.run('validate');
  assert.equal(invalid.succeeded, false);
  assert.ok(invalid.diagnostics.some(item => item.code === 'MINIAPP_ASSISTANT_EXPORT_MISSING'));
});

async function widgetHostActionManifest(f, parameters) {
  const file = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(file, 'utf8'));
  const sourcePath = f.engine === 'expo' ? 'bundle.js' : 'nativescript/app/bundle.mjs';
  script.entrypoints = script.entrypoints.filter(entry => entry.id !== 'widget-target');
  script.entrypoints.push({id: 'widget-target', kind: 'appIntent', sourcePath, exportedSymbol: 'runtime.Echo'});
  script.actions = [{id: 'runtime.Echo', handler: sourcePath}];
  script.widgetEngine = f.engine === 'expo' ? 'expo' : 'scriptwidget';
  await fs.writeFile(path.join(f.project, 'widget.jsx'), '$render(<text>Host action</text>);\n');
  const authorFile = path.join(f.project, 'hanlin.authoring.json');
  const author = JSON.parse(await fs.readFile(authorFile));
  author.resources = [...new Set([...author.resources, 'widget.jsx'])];
  await fs.writeFile(authorFile, JSON.stringify(author));
  script.hanlinWidget = {abiVersion: 1, sourceFormat: 'tsx', families: ['systemSmall'], actions: [
    {id: 'continue', kind: 'hostAction', hostAction: {entrypointID: 'widget-target', actionName: 'runtime.Echo',
      ...(parameters === undefined ? {} : {parameters})}},
    {id: 'local', kind: 'reload'}
  ]};
  await fs.writeFile(file, JSON.stringify(script));
  return script;
}

test('widget Host metadata validates both app engines and preserves ordinary JSON or explicit null through build', async t => {
  const payload = {unicode: 'שלום🙂', values: [true, null, 41], type: 'object', value: {ordinary: 'JSON'}};
  for (const engine of ['nativescript', 'expo']) {
    const f = {...await fixture(t, engine), engine};
    for (const parameters of [payload, null, undefined]) {
      await widgetHostActionManifest(f, parameters);
      const report = await f.run(engine === 'nativescript' ? 'build' : 'validate');
      assert.equal(report.succeeded, true, JSON.stringify(report.diagnostics));
      if (report.preparedPackagePath) {
        const built = JSON.parse(await fs.readFile(path.join(report.preparedPackagePath, 'script.json')));
        const target = built.hanlinWidget.actions[0].hostAction;
        assert.equal(Object.hasOwn(target, 'parameters'), parameters !== undefined);
        assert.deepEqual(target.parameters, parameters);
        assert.equal(target.actionName, 'runtime.Echo');
        assert.equal(built.hanlinWidget.actions[1].kind, 'reload');
        const widget = await fs.readFile(path.join(f.project, 'widget.jsx'), 'utf8');
        assert.equal(await fs.readFile(path.join(report.preparedPackagePath, 'widget.jsx'), 'utf8'), widget);
        assert.equal(await fs.readFile(path.join(report.preparedPackagePath, 'nativescript/app/modules/widget.jsx'), 'utf8'), widget);
      }
    }
  }
});

test('invalid widget Host declarations return structured diagnostics and never create a package', async t => {
  const f = {...await fixture(t), engine: 'nativescript'};
  const original = await widgetHostActionManifest(f, {challenge: 'actual'});
  const invalid = [
    ['missing target', script => { delete script.hanlinWidget.actions[0].hostAction; }],
    ['widget identity UTF-8 contract', script => { script.hanlinWidget.actions[0].id = 'א'.repeat(129); }],
    ['target identity UTF-8 contract', script => { script.hanlinWidget.actions[0].hostAction.entrypointID = 'א'.repeat(65); }],
    ['local handler conflict', script => { script.hanlinWidget.actions[0].handler = 'local'; }],
    ['local kind conflict', script => { script.hanlinWidget.actions[0].kind = 'reload'; }],
    ['missing entrypoint', script => { script.hanlinWidget.actions[0].hostAction.entrypointID = 'absent'; }],
    ['non-intent entrypoint', script => { script.entrypoints[1].kind = 'share'; }],
    ['duplicate entrypoint', script => { script.entrypoints.push({...script.entrypoints[1]}); }],
    ['undeclared action', script => { script.actions = []; }],
    ['duplicate action', script => { script.actions.push({...script.actions[0]}); }],
    ['wrong handler', script => { script.actions[0].handler = 'another/bundle.mjs'; }],
    ['wrong exported symbol', script => { script.entrypoints[1].exportedSymbol = 'anotherAction'; }],
    ['invalid canonical action ID', script => {
      script.actions[0].id = script.entrypoints[1].exportedSymbol =
        script.hanlinWidget.actions[0].hostAction.actionName = 'two..separators';
    }],
    ['duplicate widget action', script => { script.hanlinWidget.actions.push({...script.hanlinWidget.actions[0]}); }],
    ['native panel', script => {
      script.nativePresentations = {panel: {engine: 'scriptwidget', sourcePath: 'missing.tsx',
        sourceFormat: 'tsx', actions: [script.hanlinWidget.actions[0]]}};
    }]
  ];
  for (const [label, change] of invalid) {
    const script = structuredClone(original);
    change(script);
    await fs.writeFile(path.join(f.project, 'script.json'), JSON.stringify(script));
    const report = await f.run('build');
    assert.equal(report.succeeded, false, label);
    assert.equal(report.preparedPackagePath, undefined, label);
    assert(report.diagnostics.some(item => item.code === 'MINIAPP_WIDGET_HOST_ACTION_INVALID'
      && item.file === 'script.json' && item.category === 'error'), label + ': ' + JSON.stringify(report));
  }
  const overflow = JSON.stringify({...original, marker: 1}).replace('"marker":1', '"marker":1e400')
    .replace('"challenge":"actual"', '"challenge":1e400');
  await fs.writeFile(path.join(f.project, 'script.json'), overflow);
  const report = await f.run('build');
  assert.equal(report.succeeded, false);
  assert(report.diagnostics.some(item => item.code === 'MINIAPP_WIDGET_HOST_ACTION_INVALID' && /finite/.test(item.message)));
  await assert.rejects(fs.stat(path.join(f.project, '.hanlin-build')), {code: 'ENOENT'});
});

test('the exported system-surface declaration is checked by the real TypeScript compiler', async t => {
  const f = await fixture(t);
  const repository = process.env.HANLIN_MINIAPP_REPOSITORY_ROOT
    ?? fileURLToPath(new URL('../../../../../../', import.meta.url));
  const directory = path.join(f.sdk, 'original/node_modules/@hanlin/system-surfaces');
  await fs.mkdir(directory, {recursive: true});
  await fs.copyFile(path.join(repository, 'Scripts/MiniApps/native-presentations.d.ts'), path.join(directory, 'index.d.ts'));
  await fs.copyFile(path.join(repository, 'Scripts/MiniApps/system-surfaces/package.json'), path.join(directory, 'package.json'));
  const manifestPath = path.join(f.sdk, 'miniapp-sdk.json');
  const manifest = JSON.parse(await fs.readFile(manifestPath));
  manifest.engines.nativescript.packageVersions['@hanlin/system-surfaces'] = '1.0.0';
  await fs.writeFile(manifestPath, JSON.stringify(manifest));
  const valid = 'import type {WidgetAction, NativePresentationAction} from "@hanlin/system-surfaces";\n'
    + 'export const action: WidgetAction = {id:"run",kind:"hostAction",hostAction:{entrypointID:"intent",actionName:"runtime.Echo",parameters:null}};\n'
    + 'export const local: NativePresentationAction = {id:"refresh",kind:"reload"};\n';
  await fs.writeFile(f.entry, valid);
  assert.equal((await f.run('validate')).succeeded, true);
  for (const source of [
    valid.replace('parameters:null', 'parameters:()=>42'),
    valid.replace('hostAction:{', 'handler:"invented",hostAction:{'),
    valid.replace('action: WidgetAction', 'action: NativePresentationAction')
  ]) {
    await fs.writeFile(f.entry, source);
    const result = await f.run('validate');
    assert.equal(result.succeeded, false);
    assert(result.diagnostics.some(item => ['TS2322', 'TS2353'].includes(item.code)), JSON.stringify(result));
    assert(!result.diagnostics.some(item => item.code === 'TS2307'), 'The exported original declaration must resolve.');
  }
});

test('prepared capture and Spotlight actions validate against each containing app engine', async t => {
  for (const engine of ['nativescript', 'expo']) {
    const f = await fixture(t, engine);
    const file = path.join(f.project, 'script.json');
    const source = engine === 'expo' ? 'bundle.js' : 'nativescript/app/bundle.mjs';
    const script = JSON.parse(await fs.readFile(file));
    script.entrypoints = [
      {id: 'photo', kind: 'capture', sourcePath: source, exportedSymbol: 'capture.receive'},
      {id: 'find', kind: 'spotlight', sourcePath: source}
    ];
    script.actions = [{id: 'capture.receive', handler: source}];
    await fs.writeFile(file, JSON.stringify(script));
    const report = await f.run('validate');
    assert.equal(report.succeeded, true, JSON.stringify(report.diagnostics));
  }
});

test('invalid prepared capture actions stop packaging with actionable source diagnostics', async t => {
  const f = await fixture(t);
  const file = path.join(f.project, 'script.json');
  const original = JSON.parse(await fs.readFile(file));
  original.entrypoints = [{id: 'photo', kind: 'capture', sourcePath: 'nativescript/app/bundle.mjs', exportedSymbol: 'capture.receive'}];
  original.actions = [{id: 'capture.receive', handler: 'nativescript/app/bundle.mjs'}];
  for (const [label, mutate] of [
    ['missing exported action', s => { delete s.entrypoints[0].exportedSymbol; }],
    ['undeclared action', s => { s.actions = []; }],
    ['wrong handler', s => { s.actions[0].handler = 'other.js'; }],
    ['duplicate action', s => { s.actions.push({...s.actions[0]}); }],
    ['invalid action ID', s => { s.entrypoints[0].exportedSymbol = s.actions[0].id = 'wrong..id'; }],
    ['Spotlight wrong action', s => { s.entrypoints[0].kind = 'spotlight'; s.actions[0].handler = 'other.js'; }]
  ]) {
    const script = structuredClone(original); mutate(script);
    await fs.writeFile(file, JSON.stringify(script));
    const report = await f.run('build');
    assert.equal(report.succeeded, false, label);
    assert.equal(report.preparedPackagePath, undefined, label);
    assert(report.diagnostics.some(d => d.code === 'MINIAPP_SYSTEM_ACTION_INVALID' &&
      d.file === 'script.json' && d.category === 'error' && d.remediation), label + ': ' + JSON.stringify(report));
  }
  await assert.rejects(fs.stat(path.join(f.project, '.hanlin-build')), {code: 'ENOENT'});
});

test('system native presentations require keyboard and notification source declarations', async t => {
  const f = await fixture(t);
  const file = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(file));
  script.entrypoints = [
    {id: 'keys', kind: 'keyboard', sourcePath: 'nativescript/app/bundle.mjs'},
    {id: 'notice', kind: 'notificationUI', sourcePath: 'nativescript/app/bundle.mjs'}
  ];
  await fs.writeFile(file, JSON.stringify(script));
  const report = await f.run('build');
  assert.equal(report.succeeded, false);
  const diagnostics = report.diagnostics.filter(d => d.code === 'MINIAPP_SYSTEM_PRESENTATION_REQUIRED');
  assert.equal(diagnostics.length, 2, JSON.stringify(report.diagnostics));
  assert(diagnostics.every(d => d.file === 'script.json' && d.category === 'error'));
  assert.equal(report.preparedPackagePath, undefined);
});

test('custom output inside the source project is excluded from retained authoring sources', async t => {
  const f = await fixture(t);
  const outputDirectory = path.join(f.project, 'generated', 'prepared');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.equal(report.preparedPackagePath, outputDirectory);
  assert.equal(await fs.readFile(path.join(outputDirectory, 'source', 'index.ts'), 'utf8'),
    await fs.readFile(f.entry, 'utf8'));
  await assert.rejects(fs.stat(path.join(outputDirectory, 'source', 'generated', 'prepared')), {code: 'ENOENT'});
  const check = await f.run('validate', {projectRoot: outputDirectory});
  assert.equal(check.succeeded, true, JSON.stringify(check));
});

test('retained source rejects a link outside the authored project and cleans only its new output', async t => {
  const f = await fixture(t);
  const external = path.join(f.root, 'outside.txt');
  await fs.writeFile(external, 'external bytes stay outside the package');
  await fs.symlink(external, path.join(f.project, 'outside-link.txt'));
  const outputDirectory = path.join(f.root, 'prepared');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, false, JSON.stringify(report));
  assert.match(report.diagnostics.map(item => item.message).join('\n'), /source.*outside|source.*leaves/i);
  await assert.rejects(fs.stat(outputDirectory), {code: 'ENOENT'});
  assert.equal(await fs.readFile(external, 'utf8'), 'external bytes stay outside the package');
  assert.equal((await fs.lstat(path.join(f.project, 'outside-link.txt'))).isSymbolicLink(), true);
});

test('retained source materializes internal relative links without collecting aliased build output', async t => {
  const f = await fixture(t);
  await fs.mkdir(path.join(f.project, 'assets'));
  const bytes = Buffer.from([0, 1, 2, 127, 255]);
  await fs.writeFile(path.join(f.project, 'assets', 'icon.bin'), bytes);
  await fs.symlink('assets', path.join(f.project, 'linked-assets'), 'dir');
  await fs.mkdir(path.join(f.project, 'generated'));
  await fs.symlink('generated', path.join(f.project, 'linked-output'), 'dir');
  const outputDirectory = path.join(f.project, 'linked-output', 'prepared');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const retained = path.join(outputDirectory, 'source');
  assert.deepEqual(await fs.readFile(path.join(retained, 'assets', 'icon.bin')), bytes);
  assert.deepEqual(await fs.readFile(path.join(retained, 'linked-assets', 'icon.bin')), bytes);
  assert.equal((await fs.lstat(path.join(retained, 'linked-assets'))).isDirectory(), true);
  for (const name of ['generated', 'linked-output'])
    await assert.rejects(fs.stat(path.join(retained, name, 'prepared')), {code: 'ENOENT'});
});


test('resource selection excludes the whole canonical package output from source and runtime resources', async t => {
  const f = await fixture(t);
  await fs.mkdir(path.join(f.project, 'assets'));
  await fs.writeFile(path.join(f.project, 'assets', 'value.json'), '{"source":true}');
  await fs.symlink('assets', path.join(f.project, 'linked-assets'), 'dir');
  const author = JSON.parse(await fs.readFile(path.join(f.project, 'hanlin.authoring.json'), 'utf8'));
  author.resources = ['linked-assets'];
  await fs.writeFile(path.join(f.project, 'hanlin.authoring.json'), JSON.stringify(author));
  const outputDirectory = path.join(f.project, 'linked-assets', 'prepared');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, true, JSON.stringify(report));
  for (const folder of ['source', 'nativescript/app/modules']) {
    const root = path.join(outputDirectory, folder, 'linked-assets');
    assert.equal(await fs.readFile(path.join(root, 'value.json'), 'utf8'), '{"source":true}');
    await assert.rejects(fs.stat(path.join(root, 'prepared')), {code: 'ENOENT'});
  }
});

test('authoring build receipt failure cannot publish success or keep its partial package', async t => {
  const f = await fixture(t, 'scriptwidget');
  const resource = path.join(f.project, 'hanlin.validation.json');
  await fs.mkdir(resource);
  await fs.writeFile(path.join(resource, 'kept.txt'), 'original user resource\n');
  const authoringPath = path.join(f.project, 'hanlin.authoring.json');
  const authoring = JSON.parse(await fs.readFile(authoringPath, 'utf8'));
  authoring.resources.push('hanlin.validation.json');
  await fs.writeFile(authoringPath, JSON.stringify(authoring));
  const outputDirectory = path.join(f.root, 'new-package');
  const existingDirectory = path.join(f.root, 'existing-package');
  await fs.mkdir(existingDirectory);
  await fs.writeFile(path.join(existingDirectory, 'kept.txt'), 'previous package\n');
  const report = await f.run('build', {outputDirectory});
  assert.ok(report.diagnostics.some(item => item.category === 'error'
    && item.message.includes('EISDIR') && item.message.includes('hanlin.validation.json')), JSON.stringify(report));
  assert.equal(report.succeeded, false, JSON.stringify(report));
  assert.equal(report.preparedPackagePath, undefined, 'A failed receipt must not expose a package for import.');
  await assert.rejects(fs.stat(outputDirectory), {code: 'ENOENT'});
  assert.equal(await fs.readFile(path.join(resource, 'kept.txt'), 'utf8'), 'original user resource\n');
  assert.equal(await fs.readFile(path.join(existingDirectory, 'kept.txt'), 'utf8'), 'previous package\n');
  assert.equal(await fs.readFile(f.entry, 'utf8'), 'export const answer: number = 42;\n');
});

test('authoring build receipt success agrees with the returned package and survives revalidation', async t => {
  const f = await fixture(t, 'scriptwidget');
  const outputDirectory = path.join(f.root, 'complete-package');
  const report = await f.run('build', {outputDirectory});
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.equal(report.preparedPackagePath, outputDirectory);
  assert.deepEqual(report.diagnostics, []);
  const receipt = JSON.parse(await fs.readFile(path.join(outputDirectory, 'hanlin.validation.json'), 'utf8'));
  assert.equal(receipt.succeeded, true);
  assert.equal(receipt.operation, 'build');
  assert.equal(receipt.engine, 'scriptwidget');
  assert.equal(receipt.sourceRoot, 'source', 'The durable receipt must remain relocatable.');
  assert.equal(Object.hasOwn(receipt, 'preparedPackagePath'), false);
  assert.deepEqual(receipt.sdk, report.sdk);
  assert.deepEqual(receipt.diagnostics, []);
  const revalidated = await f.run('validate', {projectRoot: outputDirectory});
  assert.equal(revalidated.succeeded, true, JSON.stringify(revalidated));
  assert.deepEqual(revalidated.diagnostics, []);
  assert.equal(revalidated.sdk.compilerVersion, ts.version);
});

test('Expo resources cannot replace generated bundles or source maps', {
  skip: process.env.HANLIN_AUTHORING_EXPO_SDK ? false
    : 'Requires HANLIN_AUTHORING_EXPO_SDK pointing to a genuine staged Expo/Metro SDK.'
}, async t => {
  const sdkRoot = path.resolve(process.env.HANLIN_AUTHORING_EXPO_SDK);
  const sdk = await readMiniAppSDK(sdkRoot, {engine: 'expo'});
  assert.equal(sdk.engine, 'expo');
  assert.equal(typeof sdk.selectedEngine.toolingRoot, 'string');
  const cases = [
    ['bundle.js', 'globalThis.__authoredResourceSentinel = 99;\n'],
    ['bundle.js.map', '{"authoredResourceMap":true}\n']
  ];
  for (const [index, [resource, resourceBytes]] of cases.entries()) {
    const f = await fixture(t, 'expo');
    const scriptFile = path.join(f.project, 'script.json');
    const script = JSON.parse(await fs.readFile(scriptFile, 'utf8'));
    delete script.entrypoints;
    await fs.writeFile(scriptFile, JSON.stringify(script));
    const authoringFile = path.join(f.project, 'hanlin.authoring.json');
    const authoring = JSON.parse(await fs.readFile(authoringFile, 'utf8'));
    authoring.resources = [resource];
    await fs.writeFile(authoringFile, JSON.stringify(authoring));
    await fs.writeFile(path.join(f.project, resource), resourceBytes);
    const inputFiles = ['index.ts', 'tsconfig.json', 'script.json', 'package.json',
      'hanlin.authoring.json', 'data.json', resource];
    const originals = new Map(await Promise.all(inputFiles.map(async name =>
      [name, await fs.readFile(path.join(f.project, name), 'utf8')])));
    const outputDirectory = path.join(f.root, 'expo-resource-collision-output-' + index);
    const report = await runMiniAppOperation({operation: 'build', engine: 'expo',
      projectRoot: f.project, outputDirectory}, {sdkRoot, compiler: ts});
    for (const [name, bytes] of originals)
      assert.equal(await fs.readFile(path.join(f.project, name), 'utf8'), bytes, name);
    let overwrittenOutput = null;
    if (report.succeeded) {
      assert.equal(report.preparedPackagePath, outputDirectory, JSON.stringify(report));
      overwrittenOutput = await fs.readFile(path.join(outputDirectory, resource), 'utf8');
      assert.equal(overwrittenOutput, resourceBytes, JSON.stringify({resource, report}));
    }
    assert.equal(report.succeeded, false, 'EXPO_RESOURCE_OVERWROTE_GENERATED_OUTPUT '
      + JSON.stringify({resource, report, overwrittenOutput}));
    assert.ok(report.diagnostics.some(item => item.code === 'MINIAPP_RESOURCE_OUTPUT_COLLISION'
      && item.file === resource), JSON.stringify(report));
    assert.equal(report.preparedPackagePath, undefined, JSON.stringify(report));
    await assert.rejects(fs.stat(outputDirectory), {code: 'ENOENT'});
  }
});

test('OpenUI authoring preserves its exact program without a widget SDK or TypeScript parse', async t => {
  const f = await fixture(t);
  const scriptFile = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(scriptFile, 'utf8'));
  const declaration = {contentType: 'openUI', sourcePath: 'native/contact.openui',
    profileID: 'hanlin.standard', profileVersion: 1, resultStateKey: '$result'};
  script.entrypoints.push({id: 'form', kind: 'appIntent', sourcePath: 'nativescript/app/bundle.mjs',
    exportedSymbol: 'runtime.Form'});
  script.actions = [{id: 'runtime.Form', handler: 'nativescript/app/bundle.mjs'}];
  script.nativePresentations = {form: declaration};
  await fs.writeFile(scriptFile, JSON.stringify(script));
  await fs.mkdir(path.join(f.project, 'native'));
  const program = Buffer.from('\ufeffroot = Text("שלום e\u0301")\r\n', 'utf8');
  await fs.writeFile(path.join(f.project, declaration.sourcePath), program);
  const manifest = JSON.parse(await fs.readFile(path.join(f.sdk, 'miniapp-sdk.json'), 'utf8'));
  assert.deepEqual(Object.keys(manifest.engines), ['nativescript']);
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  assert.deepEqual(report.diagnostics, []);
  for (const root of [f.project, report.preparedPackagePath, path.join(report.preparedPackagePath, 'source')])
    assert.deepEqual(await fs.readFile(path.join(root, declaration.sourcePath)), program);
  const built = JSON.parse(await fs.readFile(path.join(report.preparedPackagePath, 'script.json'), 'utf8'));
  assert.deepEqual(built.nativePresentations, {form: declaration});
  assert.deepEqual(built.entrypoints, script.entrypoints);
  const identity = JSON.parse(await fs.readFile(path.join(report.preparedPackagePath, 'hanlin.authoring.json'), 'utf8'));
  assert.equal(identity.sourceHashes[declaration.sourcePath].length, 64);
  assert.equal(identity.compiledHashes[declaration.sourcePath].length, 64);
  const revalidated = await f.run('validate', {projectRoot: report.preparedPackagePath});
  assert.equal(revalidated.succeeded, true, JSON.stringify(revalidated));
  await fs.appendFile(path.join(report.preparedPackagePath, declaration.sourcePath), 'changed');
  const changed = await f.run('validate', {projectRoot: report.preparedPackagePath});
  assert.equal(changed.succeeded, false);
  assert(changed.diagnostics.some(item => item.code === 'MINIAPP_COMPILED_OUTPUT_CHANGED'
    && item.file === declaration.sourcePath), JSON.stringify(changed));
});

test('OpenUI metadata rejects invalid profiles, result keys, versions and entrypoint paths before packaging', async t => {
  const f = await fixture(t);
  const scriptFile = path.join(f.project, 'script.json');
  const original = JSON.parse(await fs.readFile(scriptFile, 'utf8'));
  original.entrypoints.push({id: 'form', kind: 'appIntent', sourcePath: 'nativescript/app/bundle.mjs'});
  original.nativePresentations = {form: {contentType: 'openUI', sourcePath: 'native/form.openui',
    profileID: 'hanlin.standard', profileVersion: 1, resultStateKey: 'contact'}};
  await fs.mkdir(path.join(f.project, 'native'));
  await fs.writeFile(path.join(f.project, 'native/form.openui'), 'root = Text("Form")\n');
  const cases = [
    ['missing profile', (value) => { delete value.nativePresentations.form.profileID; }],
    ['profile UTF-8 limit', (value) => { value.nativePresentations.form.profileID = 'א'.repeat(129); }],
    ['profile format control', (value) => { value.nativePresentations.form.profileID = 'hanlin.\u200dstandard'; }],
    ['empty result key', (value) => { value.nativePresentations.form.resultStateKey = ''; }],
    ['result key control', (value) => { value.nativePresentations.form.resultStateKey = 'contact\0'; }],
    ['result UTF-8 limit', (value) => { value.nativePresentations.form.resultStateKey = '🙂'.repeat(65); }],
    ['zero version', (value) => { value.nativePresentations.form.profileVersion = 0; }],
    ['fractional version', (value) => { value.nativePresentations.form.profileVersion = 1.5; }],
    ['native integer overflow', (value) => { value.nativePresentations.form.profileVersion = 2 ** 63; }],
    ['source alias', (value) => { value.nativePresentations.form.sourcePath = './native/form.openui'; }],
    ['source traversal', (value) => { value.nativePresentations.form.sourcePath = 'native/../native/form.openui'; }],
    ['source separator', (value) => { value.nativePresentations.form.sourcePath = 'native\\form.openui'; }],
    ['missing entrypoint', (value) => { value.entrypoints = value.entrypoints.filter(entry => entry.id !== 'form'); }],
    ['wrong entrypoint kind', (value) => { value.entrypoints.find(entry => entry.id === 'form').kind = 'translationUI'; }]
  ];
  for (const [label, change] of cases) {
    const script = structuredClone(original);
    change(script);
    await fs.writeFile(scriptFile, JSON.stringify(script));
    const report = await f.run('build');
    assert.equal(report.succeeded, false, label);
    assert.equal(report.preparedPackagePath, undefined, label);
    assert(report.diagnostics.some(item => item.code === 'MINIAPP_NATIVE_PRESENTATION_INVALID'
      && item.file === 'script.json'), label + ': ' + JSON.stringify(report));
  }
  await assert.rejects(fs.stat(path.join(f.project, '.hanlin-build')), {code: 'ENOENT'});
});

test('OpenUI source validation retains the original UTF-8 and canonical-string envelope', async t => {
  const f = await fixture(t);
  const scriptFile = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(scriptFile, 'utf8'));
  script.entrypoints.push({id: 'form', kind: 'appIntent', sourcePath: 'nativescript/app/bundle.mjs'});
  script.nativePresentations = {form: {contentType: 'openUI', sourcePath: 'native/form.openui',
    profileID: 'hanlin.standard', profileVersion: 1, resultStateKey: '$result'}};
  await fs.writeFile(scriptFile, JSON.stringify(script));
  await fs.mkdir(path.join(f.project, 'native'));
  const source = path.join(f.project, 'native/form.openui');
  const missing = await f.run('build');
  assert.equal(missing.succeeded, false);
  assert(missing.diagnostics.some(item => item.code === 'MINIAPP_PRESENTATION_SOURCE_MISSING'
    && item.file === 'native/form.openui'), JSON.stringify(missing));
  for (const [label, bytes] of [
    ['empty', Buffer.alloc(0)],
    ['BOM only', Buffer.from('\ufeff')],
    ['BOM and Foundation whitespace', Buffer.from('\ufeff\t\r\n\u0085\u200b')],
    ['Foundation whitespace', Buffer.from('\t\r\n\u0085\u200b')],
    ['invalid UTF-8', Buffer.from([0xc3, 0x28])],
    ['canonical JSON overflow', Buffer.from('"'.repeat(524_288))]
  ]) {
    await fs.writeFile(source, bytes);
    const report = await f.run('build');
    assert.equal(report.succeeded, false, label);
    assert.equal(report.preparedPackagePath, undefined, label);
    assert(report.diagnostics.some(item => item.code === 'MINIAPP_PRESENTATION_OPENUI_INVALID'
      && item.file === 'native/form.openui'), label + ': ' + JSON.stringify(report));
    assert.deepEqual(await fs.readFile(source), bytes, label);
  }
  for (const [label, bytes] of [
    ['BOM outside canonical JSON capacity', Buffer.from('\ufeff' + 'a'.repeat(1_048_574))],
    ['exactly one leading BOM', Buffer.from('\ufeff\ufeff')]
  ]) {
    await fs.writeFile(source, bytes);
    const report = await f.run('validate');
    assert.equal(report.succeeded, true, label + ': ' + JSON.stringify(report));
    assert.deepEqual(await fs.readFile(source), bytes, label);
  }
  await fs.unlink(source);
  const outside = path.join(f.root, 'outside.openui');
  await fs.writeFile(outside, 'root = Text("Outside")\n');
  await fs.symlink(outside, source);
  const escaped = await f.run('build');
  assert.equal(escaped.succeeded, false);
  assert(escaped.diagnostics.some(item => item.message === 'OpenUI source leaves its project.'), JSON.stringify(escaped));
  await assert.rejects(fs.stat(path.join(f.project, '.hanlin-build')), {code: 'ENOENT'});
});

test('native presentation discriminators preserve legacy widget defaults and reject null or unknown values', async t => {
  const f = await fixture(t, 'scriptwidget');
  const scriptFile = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(scriptFile, 'utf8'));
  script.nativePresentations = {panel: {engine: 'scriptwidget', sourcePath: 'native/view.ts',
    sourceFormat: 'javascript'}};
  await fs.mkdir(path.join(f.project, 'native'));
  const source = 'export const caption: string = "Original widget";\n';
  await fs.writeFile(path.join(f.project, 'native/view.ts'), source);
  for (const discriminator of [undefined, 'widget', null, 'OpenUI']) {
    if (discriminator === undefined) delete script.nativePresentations.panel.contentType;
    else script.nativePresentations.panel.contentType = discriminator;
    await fs.writeFile(scriptFile, JSON.stringify(script));
    const report = await f.run('validate');
    assert.equal(report.succeeded, discriminator === undefined || discriminator === 'widget', JSON.stringify(report));
    if (!report.succeeded) assert(report.diagnostics.some(item => item.code === 'MINIAPP_NATIVE_PRESENTATION_INVALID'
      && item.file === 'script.json'), JSON.stringify(report));
  }
  assert.equal(await fs.readFile(path.join(f.project, 'native/view.ts'), 'utf8'), source);
});
