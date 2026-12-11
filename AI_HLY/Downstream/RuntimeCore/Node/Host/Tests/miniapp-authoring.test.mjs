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

test('NativeScript keeps dot-prefixed authored modules relative in emitted imports', async t => {
  const f = await fixture(t);
  await fs.writeFile(f.entry, 'import {answer} from "./.helper";\n'
    + 'export {answer} from "./.helper";\n'
    + 'export const later = () => import("./.helper");\n'
    + 'export const doubled = answer * 2;\n');
  await fs.writeFile(path.join(f.project, '.helper.ts'), 'export const answer: number = 21;\n');
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const app = path.join(report.preparedPackagePath, 'nativescript/app');
  const emitted = await fs.readFile(path.join(app, 'modules/index.mjs'), 'utf8');
  assert.match(emitted, /import \{ answer \} from "\.\/\.helper\.mjs"/);
  assert.match(emitted, /export \{ answer \} from "\.\/\.helper\.mjs"/);
  assert.match(emitted, /import\("\.\/\.helper\.mjs"\)/);
  assert.ok((await fs.stat(path.join(app, 'modules/.helper.mjs'))).isFile());
  const module = await import(pathToFileURL(path.join(app, 'modules/index.mjs')).href);
  assert.equal(module.answer, 21);
  assert.equal(module.doubled, 42);
  assert.equal((await module.later()).answer, 21);
});

test('NativeScript rewrites constant-template dynamic imports to emitted modules', async t => {
  const f = await fixture(t);
  const source = 'export const later = () => import(`./helper`);\n';
  const helperSource = 'export const answer: number = 42;\n';
  const authored = ts.createSourceFile('index.ts', source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
  const dynamicArguments = [];
  const visit = node => {
    if (ts.isCallExpression(node) && node.expression.kind === ts.SyntaxKind.ImportKeyword)
      dynamicArguments.push(node.arguments[0]);
    ts.forEachChild(node, visit);
  };
  visit(authored);
  assert.equal(dynamicArguments.length, 1);
  assert.ok(ts.isNoSubstitutionTemplateLiteral(dynamicArguments[0]));

  await fs.writeFile(f.entry, source);
  await fs.writeFile(path.join(f.project, 'helper.ts'), helperSource);
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const stage = report.preparedPackagePath;
  assert.equal(await fs.readFile(path.join(stage, 'source/index.ts'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(stage, 'source/helper.ts'), 'utf8'), helperSource);
  const entry = path.join(stage, 'nativescript/app/modules/index.mjs');
  const emitted = await fs.readFile(entry, 'utf8');
  assert.match(emitted, /import\("\.\/helper\.mjs"\)/);
  const module = await import(pathToFileURL(entry).href);
  assert.equal((await module.later()).answer, 42);
});

test('NativeScript ignores local require bindings without hiding unbound packages in another emitted file', async t => {
  const f = await fixture(t);
  const source = 'export const values: string[] = [require("local data")];\n'
    + 'function require(value: string): string { return value; }\n'
    + 'function throughParameter(require: (value: string) => string): string { return require("local data"); }\n'
    + 'values.push(throughParameter(value => value));\n'
    + '{ const require = (value: string): string => value; values.push(require("local data")); }\n';
  const shadowSource = 'function require(value) { return value; }\nrequire("local data");\n';
  const unboundSource = 'module.exports = require("fixture-unbound-runtime");\n';
  const packageSource = 'module.exports = {answer: 42};\n';
  await fs.writeFile(f.entry, source);
  await fs.writeFile(path.join(f.project, 'shadow.js'), shadowSource);
  await fs.writeFile(path.join(f.project, 'unbound.js'), unboundSource);
  const configPath = path.join(f.project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath));
  Object.assign(config.compilerOptions, {allowJs: true, checkJs: false});
  config.include = ['*.ts', '*.js'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const packageRoot = path.join(f.project, 'node_modules/fixture-unbound-runtime');
  await fs.mkdir(packageRoot, {recursive: true});
  await fs.writeFile(path.join(packageRoot, 'package.json'), JSON.stringify({name: 'fixture-unbound-runtime', version: '1.0.0', main: 'index.cjs'}));
  await fs.writeFile(path.join(packageRoot, 'index.cjs'), packageSource);
  assert.deepEqual(JSON.parse(await fs.readFile(path.join(f.project, 'package.json'))).dependencies ?? {}, {});

  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const stage = report.preparedPackagePath;
  const app = path.join(stage, 'nativescript/app');
  assert.equal(await fs.readFile(path.join(stage, 'source/index.ts'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(stage, 'source/shadow.js'), 'utf8'), shadowSource);
  assert.equal(await fs.readFile(path.join(stage, 'source/unbound.js'), 'utf8'), unboundSource);
  assert.equal(await fs.readFile(path.join(app, 'node_modules/fixture-unbound-runtime/index.cjs'), 'utf8'), packageSource);
  const module = await import(pathToFileURL(path.join(app, 'modules/index.mjs')).href);
  assert.deepEqual(module.values, ['local data', 'local data', 'local data']);
  const unboundPath = path.join(app, 'modules/unbound.js');
  const context = {module: {exports: {}}, require: createRequire(pathToFileURL(unboundPath))};
  runInNewContext(await fs.readFile(unboundPath, 'utf8'), context);
  assert.equal(context.module.exports.answer, 42);
});

test('NativeScript retains undeclared packages loaded by a genuine createRequire binding', async t => {
  const f = await fixture(t);
  await fs.rm(f.entry);
  const source = 'import {createRequire as makeRequire} from "node:module";\n'
    + 'const require = makeRequire(import.meta.url);\n'
    + 'export const answer = require("fixture-created-runtime").answer;\n';
  const packageSource = 'module.exports = {answer: 42};\n';
  await fs.writeFile(path.join(f.project, 'index.js'), source);
  const authoringPath = path.join(f.project, 'hanlin.authoring.json');
  const authoring = JSON.parse(await fs.readFile(authoringPath));
  authoring.entry = 'index.js';
  await fs.writeFile(authoringPath, JSON.stringify(authoring));
  const configPath = path.join(f.project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath));
  Object.assign(config.compilerOptions, {allowJs: true, checkJs: false});
  config.include = ['*.ts', '*.js'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const packageRoot = path.join(f.project, 'node_modules/fixture-created-runtime');
  await fs.mkdir(packageRoot, {recursive: true});
  await fs.writeFile(path.join(packageRoot, 'package.json'), JSON.stringify({name: 'fixture-created-runtime', version: '1.0.0', main: 'index.cjs'}));
  await fs.writeFile(path.join(packageRoot, 'index.cjs'), packageSource);
  assert.deepEqual(JSON.parse(await fs.readFile(path.join(f.project, 'package.json'))).dependencies ?? {}, {});

  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const app = path.join(report.preparedPackagePath, 'nativescript/app');
  assert.equal(await fs.readFile(path.join(report.preparedPackagePath, 'source/index.js'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(app, 'node_modules/fixture-created-runtime/index.cjs'), 'utf8'), packageSource);
  const module = await import(pathToFileURL(path.join(app, 'modules/index.mjs')).href);
  assert.equal(module.answer, 42);
});

test('NativeScript revalidates relocated source against its copied project runtime declarations', async t => {
  const f = await fixture(t);
  const dependency = 'fixture-relocated-types';
  const runtime = 'exports.answer = 42;\n';
  const declarations = 'export declare const answer: number;\n';
  const source = 'import {answer as value} from "fixture-relocated-types";\nexport const answer: number = value;\n';
  const packageRoot = path.join(f.project, 'node_modules', dependency);
  await fs.mkdir(packageRoot, {recursive: true});
  await fs.writeFile(path.join(packageRoot, 'package.json'), JSON.stringify({
    name: dependency, version: '1.0.0', main: 'index.cjs', types: 'index.d.ts'
  }));
  await fs.writeFile(path.join(packageRoot, 'index.cjs'), runtime);
  await fs.writeFile(path.join(packageRoot, 'index.d.ts'), declarations);
  const packagePath = path.join(f.project, 'package.json');
  const projectPackage = JSON.parse(await fs.readFile(packagePath));
  projectPackage.dependencies = {[dependency]: '1.0.0'};
  await fs.writeFile(packagePath, JSON.stringify(projectPackage));
  await fs.writeFile(f.entry, source);
  const sdk = JSON.parse(await fs.readFile(path.join(f.sdk, 'miniapp-sdk.json')));
  assert.equal(Object.hasOwn(sdk.engines.nativescript.packageVersions, dependency), false);
  await assert.rejects(fs.stat(path.join(f.sdk, 'original/node_modules', dependency)), {code: 'ENOENT'});

  const build = await f.run('build');
  assert.equal(build.succeeded, true, JSON.stringify(build));
  const copied = path.join(build.preparedPackagePath, 'nativescript/app/node_modules', dependency);
  assert.equal(await fs.readFile(path.join(build.preparedPackagePath, 'source/index.ts'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), runtime);
  assert.equal(await fs.readFile(path.join(copied, 'index.d.ts'), 'utf8'), declarations);
  const imported = path.join(f.root, 'imported');
  await fs.cp(build.preparedPackagePath, imported, {recursive: true});
  await assert.rejects(fs.stat(path.join(imported, 'source/node_modules')), {code: 'ENOENT'});
  await assert.rejects(fs.stat(path.join(imported, 'node_modules')), {code: 'ENOENT'});

  const snapshot = async root => {
    const files = [];
    const visit = async directory => {
      for (const entry of (await fs.readdir(directory, {withFileTypes: true})).sort((a, b) => a.name.localeCompare(b.name))) {
        const file = path.join(directory, entry.name);
        if (entry.isDirectory()) await visit(file);
        else { assert.ok(entry.isFile()); files.push([path.relative(root, file), await fs.readFile(file)]); }
      }
    };
    await visit(root);
    return files;
  };
  const beforeValidation = await snapshot(imported);
  const checked = await f.run('validate', {projectRoot: imported});
  assert.equal(checked.succeeded, true, JSON.stringify(checked));
  assert.deepEqual(checked.diagnostics, []);
  assert.equal(checked.sdk.compilerVersion, ts.version);
  assert.equal(checked.typecheck.strict, true);
  assert.equal(checked.typecheck.dependencyDeclarationsChecked, true);
  assert.deepEqual(await snapshot(imported), beforeValidation);
});

test('NativeScript rebuilds relocated packages from the retained runtime dependency graph', async t => {
  const f = await fixture(t);
  const dependency = 'fixture-relocated-rebuild';
  const transitive = 'fixture-relocated-rebuild-child';
  const source = 'import {answer as value} from "fixture-relocated-rebuild";\nexport const answer: number = value;\n';
  const packages = [
    {name: dependency, root: path.join(f.project, 'node_modules', dependency),
      runtime: 'exports.answer = require("fixture-relocated-rebuild-child").value + 2;\n',
      declarations: 'import type {Answer} from "fixture-relocated-rebuild-child";\nexport declare const answer: Answer;\n',
      dependencies: {[transitive]: '1.0.0'}},
    {name: transitive, root: path.join(f.project, 'node_modules', dependency, 'node_modules', transitive),
      runtime: 'exports.value = 40;\n',
      declarations: 'export type Answer = number;\nexport declare const value: Answer;\n',
      dependencies: {}}
  ];
  for (const item of packages) {
    await fs.mkdir(item.root, {recursive: true});
    await fs.writeFile(path.join(item.root, 'package.json'), JSON.stringify({
      name: item.name, version: '1.0.0', main: 'index.cjs', types: 'index.d.ts', dependencies: item.dependencies
    }));
    await fs.writeFile(path.join(item.root, 'index.cjs'), item.runtime);
    await fs.writeFile(path.join(item.root, 'index.d.ts'), item.declarations);
  }
  const packagePath = path.join(f.project, 'package.json');
  const projectPackage = JSON.parse(await fs.readFile(packagePath));
  projectPackage.dependencies = {[dependency]: '1.0.0'};
  await fs.writeFile(packagePath, JSON.stringify(projectPackage));
  await fs.writeFile(f.entry, source);
  const sdk = JSON.parse(await fs.readFile(path.join(f.sdk, 'miniapp-sdk.json')));
  for (const item of packages) {
    assert.equal(Object.hasOwn(sdk.engines.nativescript.packageVersions, item.name), false);
    await assert.rejects(fs.stat(path.join(f.sdk, 'original/node_modules', item.name)), {code: 'ENOENT'});
  }
  await assert.rejects(fs.stat(path.join(f.project, 'node_modules', transitive)), {code: 'ENOENT'});

  const build = await f.run('build');
  assert.equal(build.succeeded, true, JSON.stringify(build));
  const imported = path.join(f.root, 'imported');
  await fs.cp(build.preparedPackagePath, imported, {recursive: true});
  assert.equal(await fs.readFile(path.join(imported, 'source/index.ts'), 'utf8'), source);
  for (const item of packages) {
    const copied = path.join(imported, 'nativescript/app/node_modules', item.name);
    assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), item.runtime);
    assert.equal(await fs.readFile(path.join(copied, 'index.d.ts'), 'utf8'), item.declarations);
    let directory = path.join(imported, 'source');
    while (true) {
      await assert.rejects(fs.stat(path.join(directory, 'node_modules', item.name)), {code: 'ENOENT'});
      const parent = path.dirname(directory);
      if (parent === directory) break;
      directory = parent;
    }
  }
  const snapshot = async root => {
    const files = [];
    const visit = async directory => {
      for (const entry of (await fs.readdir(directory, {withFileTypes: true})).sort((a, b) => a.name.localeCompare(b.name))) {
        const file = path.join(directory, entry.name);
        if (entry.isDirectory()) await visit(file);
        else { assert.ok(entry.isFile()); files.push([path.relative(root, file), await fs.readFile(file)]); }
      }
    };
    await visit(root);
    return files;
  };
  const beforeRebuild = await snapshot(imported);
  const outputDirectory = path.join(f.root, 'rebuilt');
  const rebuilt = await f.run('build', {projectRoot: imported, outputDirectory});
  assert.deepEqual(await snapshot(imported), beforeRebuild);
  for (const item of packages) {
    const copied = path.join(imported, 'nativescript/app/node_modules', item.name);
    assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), item.runtime);
    assert.equal(await fs.readFile(path.join(copied, 'index.d.ts'), 'utf8'), item.declarations);
  }
  assert.equal(rebuilt.succeeded, true, JSON.stringify(rebuilt));
  assert.equal(rebuilt.preparedPackagePath, outputDirectory);
  assert.equal(rebuilt.sdk.compilerVersion, ts.version);
  assert.deepEqual(rebuilt.diagnostics, []);
  assert.equal(await fs.readFile(path.join(outputDirectory, 'source/index.ts'), 'utf8'), source);
  for (const item of packages) {
    const copied = path.join(outputDirectory, 'nativescript/app/node_modules', item.name);
    assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), item.runtime);
    assert.equal(await fs.readFile(path.join(copied, 'index.d.ts'), 'utf8'), item.declarations);
    assert.deepEqual(JSON.parse(await fs.readFile(path.join(copied, 'package.json'))),
      JSON.parse(await fs.readFile(path.join(item.root, 'package.json'))));
  }
  const rebuiltPackage = JSON.parse(await fs.readFile(path.join(outputDirectory, 'nativescript/app/package.json')));
  assert.equal(rebuiltPackage.dependencies[dependency], '1.0.0');
});

test('NativeScript retains packages loaded through a renamed createRequire binding', async t => {
  const {root, project, entry, run} = await fixture(t);
  const packageName = 'fixture-renamed-runtime-loader';
  const installed = path.join(project, 'node_modules', packageName);
  const packageJSON = JSON.stringify({name: packageName, version: '1.0.0', main: 'index.cjs'});
  const runtimeSource = 'module.exports = {answer: 42};\n';
  await fs.mkdir(installed, {recursive: true});
  await fs.writeFile(path.join(installed, 'package.json'), packageJSON);
  await fs.writeFile(path.join(installed, 'index.cjs'), runtimeSource);

  const originalPackage = JSON.parse(await fs.readFile(path.join(project, 'package.json'), 'utf8'));
  assert.equal(Object.hasOwn(originalPackage.dependencies ?? {}, packageName), false);
  assert.equal(Object.hasOwn(originalPackage.hanlinNativeScript?.plugins ?? {}, packageName), false);
  const author = JSON.parse(await fs.readFile(path.join(project, 'hanlin.authoring.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({...author, entry: 'index.js'}));
  const config = JSON.parse(await fs.readFile(path.join(project, 'tsconfig.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    ...config, compilerOptions: {...config.compilerOptions, allowJs: true, checkJs: false}, include: ['*.js']
  }));
  await fs.rm(entry);
  const source = [
    "import {createRequire as makeLoader} from 'node:module';",
    'const loadPackage = makeLoader(import.meta.url);',
    'const localLabel = value => value;',
    "export const answer = loadPackage('fixture-renamed-runtime-loader').answer;",
    "export const localValue = localLabel('ordinary-local-data');",
    "export const globalValue = String('ordinary-global-data');"
  ].join('\n') + '\n';
  await fs.writeFile(path.join(project, 'index.js'), source);

  // A sibling output cannot resolve the original project's node_modules by ancestry.
  const output = path.join(root, 'prepared-renamed-loader');
  const report = await run('build', {outputDirectory: output});
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const app = path.join(output, 'nativescript', 'app');
  const copied = path.join(app, 'node_modules', packageName);
  const manifestExists = await fs.stat(path.join(copied, 'package.json')).then(info => info.isFile(), error => {
    if (error.code === 'ENOENT') return false;
    throw error;
  });
  assert.equal(manifestExists, true, 'RENAMED_CREATE_REQUIRE_PACKAGE_NOT_COPIED');
  assert.equal(await fs.readFile(path.join(copied, 'package.json'), 'utf8'), packageJSON);
  assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), runtimeSource);
  assert.equal(await fs.readFile(path.join(output, 'source', 'index.js'), 'utf8'), source);
  const loaded = await import(pathToFileURL(path.join(app, 'modules', 'index.mjs')).href);
  assert.equal(loaded.answer, 42);
  assert.equal(loaded.localValue, 'ordinary-local-data');
  assert.equal(loaded.globalValue, 'ordinary-global-data');
});

test('NativeScript preserves URL-sensitive authored filenames in emitted module imports', async t => {
  const f = await fixture(t);
  const sources = new Map([
    ['entry#main.ts', 'import {answer} from "./helper#part";\n'
      + 'export {answer} from "./helper#part";\n'
      + 'export const doubled = answer * 2;\n'
      + 'export const later = () => import("./helper%23part");\n'],
    ['helper#part.ts', 'export const answer: number = 21;\n'],
    ['helper%23part.ts', 'export const answer: number = 22;\nexport function echo() { return answer; }\n']
  ]);
  await fs.rm(f.entry);
  for (const [name, source] of sources) await fs.writeFile(path.join(f.project, name), source);
  const authorPath = path.join(f.project, 'hanlin.authoring.json');
  const author = JSON.parse(await fs.readFile(authorPath, 'utf8'));
  author.entry = 'entry#main.ts';
  author.assistantTools = {'url-tool': 'helper%23part.ts'};
  await fs.writeFile(authorPath, JSON.stringify(author));
  const scriptPath = path.join(f.project, 'script.json');
  const script = JSON.parse(await fs.readFile(scriptPath, 'utf8'));
  script.entrypoints.push({id: 'url-tool', kind: 'assistantTool', sourcePath: 'assistant/url/bundle.mjs',
    assistantTool: {title: 'URL tool', summary: 'Preserve the dedicated source filename', actions: [
      {id: 'echo', title: 'Echo', summary: 'Return the authored value', inputSchema: {type: 'object'}}
    ]}});
  await fs.writeFile(scriptPath, JSON.stringify(script));
  const report = await f.run('build');
  assert.equal(report.succeeded, true, JSON.stringify(report));
  const stage = report.preparedPackagePath;
  for (const [name, source] of sources)
    assert.equal(await fs.readFile(path.join(stage, 'source', name), 'utf8'), source);
  const app = path.join(stage, 'nativescript/app');

  // Load the actual generated entry first, so raw "#" fails as a module URL.
  await import(pathToFileURL(path.join(app, 'bundle.mjs')).href);
  const module = await import(pathToFileURL(path.join(app, 'modules/entry#main.mjs')).href);
  assert.equal(module.answer, 21);
  assert.equal(module.doubled, 42);
  assert.equal((await module.later()).answer, 22);
  assert.equal(await fs.readFile(path.join(app, 'bundle.mjs'), 'utf8'),
    'import "./modules/entry%23main.mjs";\n');
  const emitted = await fs.readFile(path.join(app, 'modules/entry#main.mjs'), 'utf8');
  assert.match(emitted, /import \{ answer \} from "\.\/helper%23part\.mjs"/);
  assert.match(emitted, /export \{ answer \} from "\.\/helper%23part\.mjs"/);
  assert.match(emitted, /import\("\.\/helper%2523part\.mjs"\)/);
  const toolBundle = await fs.readFile(path.join(stage, 'assistant/url/bundle.mjs'), 'utf8');
  assert.ok(toolBundle.startsWith('import * as tool from "./modules/helper%2523part.mjs";\n'));
  assert.ok((await fs.stat(path.join(stage, 'assistant/url/modules/helper%23part.mjs'))).isFile());
});

test('NativeScript rejects colliding remapped module outputs before publication', async t => {
  const {root, project, run} = await fixture(t);
  const firstSource = 'export const answer = 21;\n';
  const secondSource = 'export const answer = 22;\n';
  await fs.writeFile(path.join(project, 'index.ts'), firstSource);
  await fs.writeFile(path.join(project, 'index.mts'), secondSource);
  const configPath = path.join(project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath, 'utf8'));
  delete config.include;
  config.files = ['index.ts', 'index.mts'];
  await fs.writeFile(configPath, JSON.stringify(config));

  const collisionOutput = path.join(root, 'collision-output');
  const collision = await run('build', {outputDirectory: collisionOutput});
  assert.equal(collision.succeeded, false, JSON.stringify(collision));
  const errors = collision.diagnostics.filter(item => item.category === 'error');
  assert.deepEqual(errors.map(item => item.code), ['MINIAPP_EMITTED_OUTPUT_COLLISION']);
  assert.match(errors[0].message, /index\.ts/);
  assert.match(errors[0].message, /index\.mts/);
  assert.match(errors[0].message, /modules\/index\.mjs/);
  assert.equal(Object.hasOwn(collision, 'preparedPackagePath'), false);
  await assert.rejects(fs.stat(collisionOutput), {code: 'ENOENT'});
  assert.equal(await fs.readFile(path.join(project, 'index.ts'), 'utf8'), firstSource);
  assert.equal(await fs.readFile(path.join(project, 'index.mts'), 'utf8'), secondSource);

  // A distinct destination remains valid: mixed source extensions are supported.
  await fs.rename(path.join(project, 'index.mts'), path.join(project, 'secondary.mts'));
  config.files = ['index.ts', 'secondary.mts'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const controlOutput = path.join(root, 'noncolliding-output');
  const control = await run('build', {outputDirectory: controlOutput});
  assert.equal(control.succeeded, true, JSON.stringify(control));
  assert.equal(control.preparedPackagePath, controlOutput);
  assert.equal(await fs.readFile(path.join(controlOutput, 'source/index.ts'), 'utf8'), firstSource);
  assert.equal(await fs.readFile(path.join(controlOutput, 'source/secondary.mts'), 'utf8'), secondSource);
  const modules = path.join(controlOutput, 'nativescript/app/modules');
  const first = await import(pathToFileURL(path.join(modules, 'index.mjs')).href);
  const second = await import(pathToFileURL(path.join(modules, 'secondary.mjs')).href);
  assert.equal(first.answer, 21);
  assert.equal(second.answer, 22);
});

test('NativeScript resources cannot replace emitted entry modules', async t => {
  const {root, project, run} = await fixture(t);
  const source = 'export const answer = 21;\n';
  const resource = 'export const answer = 99;\n';
  await fs.writeFile(path.join(project, 'index.ts'), source);
  await fs.writeFile(path.join(project, 'index.mjs'), resource);
  const configPath = path.join(project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath, 'utf8'));
  delete config.include;
  config.files = ['index.ts'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const authoringPath = path.join(project, 'hanlin.authoring.json');
  const authoring = JSON.parse(await fs.readFile(authoringPath, 'utf8'));
  authoring.resources = ['index.mjs'];
  await fs.writeFile(authoringPath, JSON.stringify(authoring));
  const inputs = new Map();
  for (const name of ['index.ts', 'index.mjs', 'tsconfig.json', 'hanlin.authoring.json'])
    inputs.set(name, await fs.readFile(path.join(project, name), 'utf8'));

  const collisionOutput = path.join(root, 'resource-collision-output');
  const collision = await run('build', {outputDirectory: collisionOutput});
  let emittedAnswer;
  if (collision.succeeded) {
    const emitted = await import(pathToFileURL(path.join(collision.preparedPackagePath,
      'nativescript/app/modules/index.mjs')).href);
    emittedAnswer = emitted.answer;
  }
  assert.equal(collision.succeeded, false, JSON.stringify({report: collision, emittedAnswer}));
  const errors = collision.diagnostics.filter(item => item.category === 'error');
  assert.deepEqual(errors.map(item => item.code), ['MINIAPP_RESOURCE_OUTPUT_COLLISION']);
  assert.equal(errors[0].file, 'index.mjs');
  assert.match(errors[0].message, /Resource "index\.mjs"/);
  assert.match(errors[0].message, /runtime module: index\.mjs/);
  assert.ok(errors[0].remediation.includes('resource'));
  assert.equal(Object.hasOwn(collision, 'preparedPackagePath'), false);
  await assert.rejects(fs.stat(collisionOutput), {code: 'ENOENT'});
  for (const [name, bytes] of inputs)
    assert.equal(await fs.readFile(path.join(project, name), 'utf8'), bytes);

  // Executable-looking resources remain supported at unowned destinations.
  await fs.mkdir(path.join(project, 'assets'));
  await fs.rename(path.join(project, 'index.mjs'), path.join(project, 'assets/payload.mjs'));
  authoring.resources = ['assets/payload.mjs'];
  await fs.writeFile(authoringPath, JSON.stringify(authoring));
  const controlOutput = path.join(root, 'resource-control-output');
  const control = await run('build', {outputDirectory: controlOutput});
  assert.equal(control.succeeded, true, JSON.stringify(control));
  assert.equal(control.preparedPackagePath, controlOutput);
  assert.equal(await fs.readFile(path.join(controlOutput, 'source/index.ts'), 'utf8'), source);
  assert.equal(await fs.readFile(path.join(controlOutput, 'source/assets/payload.mjs'), 'utf8'), resource);
  const modules = path.join(controlOutput, 'nativescript/app/modules');
  assert.equal(await fs.readFile(path.join(modules, 'assets/payload.mjs'), 'utf8'), resource);
  const emitted = await import(pathToFileURL(path.join(modules, 'index.mjs')).href);
  assert.equal(emitted.answer, 21);
});

test('NativeScript preserves configured declaration-module roots when emitting', async t => {
  const f = await fixture(t);
  const source = 'export const answer: AuthoredRootValue = 21;\n';
  const declaration = 'export {};\ndeclare global { type AuthoredRootValue = 21; }\n';
  await fs.writeFile(f.entry, source);
  await fs.writeFile(path.join(f.project, 'globals.d.mts'), declaration);
  const configPath = path.join(f.project, 'tsconfig.json');
  const config = JSON.parse(await fs.readFile(configPath, 'utf8'));
  delete config.include;
  config.files = ['index.ts', 'globals.d.mts'];
  await fs.writeFile(configPath, JSON.stringify(config));
  const snapshots = new Map(await Promise.all(['index.ts', 'globals.d.mts', 'tsconfig.json'].map(async name =>
    [name, await fs.readFile(path.join(f.project, name), 'utf8')])));
  const validation = await f.run('validate');
  assert.equal(validation.succeeded, true, JSON.stringify({validation}));
  const output = path.join(f.root, 'declaration-root-output');
  const build = await f.run('build', {outputDirectory: output});
  for (const [name, bytes] of snapshots)
    assert.equal(await fs.readFile(path.join(f.project, name), 'utf8'), bytes);
  if (!build.succeeded) await assert.rejects(fs.stat(output), {code: 'ENOENT'});
  assert.equal(build.succeeded, true, JSON.stringify({validation, build}));
  assert.equal(build.preparedPackagePath, output);
  for (const [name, bytes] of snapshots)
    assert.equal(await fs.readFile(path.join(output, 'source', name), 'utf8'), bytes);
  const module = await import(pathToFileURL(path.join(output, 'nativescript/app/modules/index.mjs')).href);
  assert.equal(module.answer, 21);
});

test('NativeScript retains packages loaded through an alias of a genuine loader', async t => {
  const {root, project, entry, run} = await fixture(t);
  const packageName = 'fixture-loader-alias';
  const installed = path.join(project, 'node_modules', packageName);
  const packageJSON = JSON.stringify({name: packageName, version: '1.0.0', main: 'index.cjs'});
  const runtimeSource = 'module.exports = {answer: 42};\n';
  await fs.mkdir(installed, {recursive: true});
  await fs.writeFile(path.join(installed, 'package.json'), packageJSON);
  await fs.writeFile(path.join(installed, 'index.cjs'), runtimeSource);
  const originalPackage = JSON.parse(await fs.readFile(path.join(project, 'package.json'), 'utf8'));
  assert.equal(Object.hasOwn(originalPackage.dependencies ?? {}, packageName), false);
  assert.equal(Object.hasOwn(originalPackage.hanlinNativeScript?.plugins ?? {}, packageName), false);
  const author = JSON.parse(await fs.readFile(path.join(project, 'hanlin.authoring.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({...author, entry: 'index.js'}));
  const config = JSON.parse(await fs.readFile(path.join(project, 'tsconfig.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    ...config, compilerOptions: {...config.compilerOptions, allowJs: true, checkJs: false}, include: ['*.js']
  }));
  await fs.rm(entry);
  const source = [
    "import {createRequire as makeLoader} from 'node:module';",
    'const loadPackage = makeLoader(import.meta.url);',
    'const alias = (loadPackage);',
    'const localLabel = value => value;',
    'const localAlias = (localLabel);',
    "export const answer = alias('fixture-loader-alias').answer;",
    "export const localValue = localAlias('ordinary-alias-data');"
  ].join('\n') + '\n';
  await fs.writeFile(path.join(project, 'index.js'), source);
  const inputs = new Map(await Promise.all(['index.js', 'tsconfig.json', 'hanlin.authoring.json', 'package.json'].map(async name =>
    [name, await fs.readFile(path.join(project, name), 'utf8')])));
  // A sibling output cannot resolve the original project's node_modules by ancestry.
  const output = path.join(root, 'prepared-loader-alias');
  const report = await run('build', {outputDirectory: output});
  for (const [name, bytes] of inputs)
    assert.equal(await fs.readFile(path.join(project, name), 'utf8'), bytes);
  assert.equal(report.succeeded, true, JSON.stringify({report}));
  assert.equal(report.preparedPackagePath, output);
  const app = path.join(output, 'nativescript', 'app');
  const copied = path.join(app, 'node_modules', packageName);
  const manifestExists = await fs.stat(path.join(copied, 'package.json')).then(info => info.isFile(), error => {
    if (error.code === 'ENOENT') return false;
    throw error;
  });
  assert.equal(manifestExists, true, JSON.stringify({marker: 'ALIASED_CREATE_REQUIRE_PACKAGE_NOT_COPIED', report}));
  assert.equal(await fs.readFile(path.join(copied, 'package.json'), 'utf8'), packageJSON);
  assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), runtimeSource);
  assert.equal(await fs.readFile(path.join(output, 'source', 'index.js'), 'utf8'), source);
  const loaded = await import(pathToFileURL(path.join(app, 'modules', 'index.mjs')).href);
  assert.equal(loaded.answer, 42);
  assert.equal(loaded.localValue, 'ordinary-alias-data');
});

test('NativeScript retains packages resolved through a genuine runtime loader', async t => {
  const {root, project, entry, run} = await fixture(t);
  const packageName = 'fixture-loader-resolve';
  const installed = path.join(project, 'node_modules', packageName);
  const packageJSON = JSON.stringify({name: packageName, version: '1.0.0', main: 'index.cjs'});
  const runtimeSource = 'module.exports = {answer: 42};\n';
  await fs.mkdir(installed, {recursive: true});
  await fs.writeFile(path.join(installed, 'package.json'), packageJSON);
  await fs.writeFile(path.join(installed, 'index.cjs'), runtimeSource);
  const originalPackage = JSON.parse(await fs.readFile(path.join(project, 'package.json'), 'utf8'));
  assert.equal(Object.hasOwn(originalPackage.dependencies ?? {}, packageName), false);
  assert.equal(Object.hasOwn(originalPackage.hanlinNativeScript?.plugins ?? {}, packageName), false);
  const author = JSON.parse(await fs.readFile(path.join(project, 'hanlin.authoring.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'hanlin.authoring.json'), JSON.stringify({...author, entry: 'index.js'}));
  const config = JSON.parse(await fs.readFile(path.join(project, 'tsconfig.json'), 'utf8'));
  await fs.writeFile(path.join(project, 'tsconfig.json'), JSON.stringify({
    ...config, compilerOptions: {...config.compilerOptions, allowJs: true, checkJs: false}, include: ['*.js']
  }));
  await fs.rm(entry);
  const source = [
    "import {createRequire} from 'node:module';",
    'const loadPackage = createRequire(import.meta.url);',
    "export const resolved = loadPackage.resolve('fixture-loader-resolve');",
    'export const answer = loadPackage(resolved).answer;',
    'const localResolver = {resolve: value => value};',
    "export const localValue = localResolver.resolve('ordinary-resolve-data');"
  ].join('\n') + '\n';
  await fs.writeFile(path.join(project, 'index.js'), source);
  const inputs = new Map(await Promise.all([
    'index.js', 'tsconfig.json', 'hanlin.authoring.json', 'package.json',
    'node_modules/' + packageName + '/package.json', 'node_modules/' + packageName + '/index.cjs'
  ].map(async name => [name, await fs.readFile(path.join(project, name), 'utf8')])));
  // A sibling output cannot resolve the original project's node_modules by ancestry.
  const output = path.join(root, 'prepared-loader-resolve');
  const report = await run('build', {outputDirectory: output});
  for (const [name, bytes] of inputs)
    assert.equal(await fs.readFile(path.join(project, name), 'utf8'), bytes);
  assert.equal(report.succeeded, true, JSON.stringify({report}));
  assert.equal(report.preparedPackagePath, output);
  const app = path.join(output, 'nativescript', 'app');
  const copied = path.join(app, 'node_modules', packageName);
  const manifestExists = await fs.stat(path.join(copied, 'package.json')).then(info => info.isFile(), error => {
    if (error.code === 'ENOENT') return false;
    throw error;
  });
  assert.equal(manifestExists, true, JSON.stringify({marker: 'RESOLVED_RUNTIME_PACKAGE_NOT_COPIED', report}));
  assert.equal(await fs.readFile(path.join(copied, 'package.json'), 'utf8'), packageJSON);
  assert.equal(await fs.readFile(path.join(copied, 'index.cjs'), 'utf8'), runtimeSource);
  assert.equal(await fs.readFile(path.join(output, 'source', 'index.js'), 'utf8'), source);
  const loaded = await import(pathToFileURL(path.join(app, 'modules', 'index.mjs')).href);
  assert.equal(loaded.answer, 42);
  assert.equal(loaded.resolved, await fs.realpath(path.join(copied, 'index.cjs')));
  assert.equal(loaded.localValue, 'ordinary-resolve-data');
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
