// Authoring uses original TypeScript and Metro APIs. No miniapp code is executed here.
import { promises as fs } from 'node:fs';
import path from 'node:path';
import { createHash, randomUUID } from 'node:crypto';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import {assistantToolSourceEntries, assistantToolWrapper} from './miniapp-assistant-tools.mjs';
import {appleTypeOverlays} from './apple-type-overlays.mjs';
import {inspectMiniAppComponentOutline} from './miniapp-component-outline.mjs';
import {createMiniAppVisualBindings, bindingDiagnosticDelta} from './miniapp-visual-bindings.mjs';
import {createMiniAppVisualPropertyInsertion} from './miniapp-visual-property-insertion.mjs';
import {createMiniAppVisualComposition} from './miniapp-visual-composition.mjs';
import {createMiniAppVisualStructure} from './miniapp-visual-structure.mjs';
import {createMiniAppVisualStructuredValues} from './miniapp-visual-structured-values.mjs';
import {createMiniAppVisualNativeValues} from './miniapp-visual-native-values.mjs';

const engines = new Set(['expo', 'nativescript', 'scriptwidget']);
const ignoredDirectories = new Set(['node_modules', '.git', '.hanlin-build', '.hanlin-authoring']);
const slash = value => value.split(path.sep).join('/');
const packageName = name => name.startsWith('.') || path.isAbsolute(name) ? null
  : name.startsWith('@') ? name.split('/').slice(0, 2).join('/') : name.split('/')[0];
const sha256 = value => createHash('sha256').update(value).digest('hex');
const inside = (root, file) => {
  const relative = path.relative(root, file);
  return relative !== '..' && !relative.startsWith('..' + path.sep) && !path.isAbsolute(relative);
};
function child(root, name) {
  if (typeof name !== 'string' || !name || name.includes('\0') || path.isAbsolute(name)) throw new Error('A relative project path is required.');
  const resolved = path.resolve(root, name);
  if (!inside(root, resolved)) throw new Error('Project path leaves its source directory: ' + name);
  return resolved;
}
async function json(file) { return JSON.parse(await fs.readFile(file, 'utf8')); }
async function optionalJSON(file) {
  try { return await json(file); } catch (error) { if (error.code === 'ENOENT') return null; throw error; }
}
async function writeJSON(file, value) {
  await fs.mkdir(path.dirname(file), { recursive: true });
  await fs.writeFile(file, JSON.stringify(value, null, 2) + '\n');
}
function finding(code, message, file, remediation) {
  return { code, category: 'error', message, ...(file ? {file} : {}), ...(remediation ? {remediation} : {}) };
}
function normalizedDiagnostic(ts, diagnostic, root) {
  const start = diagnostic.file && typeof diagnostic.start === 'number'
    ? diagnostic.file.getLineAndCharacterOfPosition(diagnostic.start) : null;
  const end = diagnostic.file && typeof diagnostic.start === 'number'
    ? diagnostic.file.getLineAndCharacterOfPosition(diagnostic.start + (diagnostic.length ?? 0)) : null;
  return {
    code: 'TS' + diagnostic.code,
    category: ts.DiagnosticCategory[diagnostic.category]?.toLowerCase() ?? 'error',
    message: ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
    ...(diagnostic.file ? {file: slash(path.relative(root, diagnostic.file.fileName))} : {}),
    ...(start ? {line: start.line + 1, column: start.character + 1} : {}),
    ...(end ? {endLine: end.line + 1, endColumn: end.character + 1} : {})
  };
}
function deduplicate(diagnostics) {
  return [...new Map(diagnostics.map(item => [JSON.stringify(item), item])).values()];
}

export async function readMiniAppSDK(sdkRoot, request = {}) {
  const root = await fs.realpath(sdkRoot);
  const bytes = await fs.readFile(path.join(root, 'miniapp-sdk.json'));
  const manifest = JSON.parse(bytes);
  if (manifest.schemaVersion !== 1 || !manifest.engines) throw new Error('Unsupported MiniApp SDK manifest.');
  if (request.engine && (!engines.has(request.engine) || !manifest.engines[request.engine]))
    throw new Error('The requested engine is not present in this host SDK: ' + request.engine);
  if (request.resource) {
    const resource = child(root, request.resource);
    const actual = await fs.realpath(resource);
    if (!inside(root, actual)) throw new Error('SDK resource resolves outside its SDK.');
    return {schemaVersion: 1, resource: request.resource, content: await fs.readFile(actual, 'utf8'),
      manifestSHA256: sha256(bytes)};
  }
  const {files, sourceInputs, ...metadata} = manifest;
  const described = {};
  for (const [name, descriptor] of Object.entries(manifest.engines)) {
    if (request.engine && name !== request.engine) continue;
    const packageResources = [];
    for (const packageName of Object.keys(descriptor.packageVersions ?? {})) {
      const packagePath = path.posix.join(descriptor.toolingRoot, 'node_modules', packageName, 'package.json');
      const pkg = await optionalJSON(child(root, packagePath));
      if (!pkg) continue;
      const declaration = pkg.types ?? pkg.typings;
      packageResources.push({name: packageName, packageJSON: packagePath,
        ...(typeof declaration === 'string' ? {types: path.posix.join(path.posix.dirname(packagePath), declaration)} : {})});
    }
    const config = descriptor.tsconfigPath ? await optionalJSON(child(root, descriptor.tsconfigPath)) : null;
    const declarations = (config?.files ?? []).map(file => path.posix.join(path.posix.dirname(descriptor.tsconfigPath), file));
    described[name] = {...descriptor, packageResources, declarationEntrypoints: declarations};
  }
  return {
    ...metadata, engines: {...manifest.engines, ...described}, sdkRoot: root, manifestSHA256: sha256(bytes),
    inventory: {resource: 'miniapp-sdk.json', fileCount: files?.length ?? 0, sourceInputCount: sourceInputs?.length ?? 0},
    ...(request.engine ? {engine: request.engine, selectedEngine: described[request.engine]} : {}),
    authoring: {
      config: 'hanlin.authoring.json',
      ...(files?.some(file => file.path === 'docs/miniapp-sdk/AUTHORING_WORKFLOW.md')
        ? {documentation: 'docs/miniapp-sdk/AUTHORING_WORKFLOW.md'} : {}),
      operations: ['get_miniapp_sdk', 'write_miniapp', 'validate_miniapp', 'build_miniapp', 'import_miniapp'],
      sourceRetention: 'source/',
      template: {schemaVersion: 1, engine: request.engine ?? 'expo', entry: 'index.tsx', tsconfig: 'tsconfig.json'},
      instructions: [
        'Use the selected engine packageVersions and original declarations in toolingRoot.',
        'For chat tools, declare assistantTool metadata and map each entrypoint ID to a dedicated source in hanlin.authoring.json assistantTools. Import @hanlin/assistant-tools with import type.',
        'Use write_miniapp to create script.json, package.json, tsconfig.json, an entry source, and hanlin.authoring.json; it returns a writable sourceRoot.',
        'Run validate_miniapp; repair every error using the reported file and one-based line/column.',
        'Run build_miniapp, then import_miniapp with archive_path from the successful build report.',
        'A queued import is not yet installed; retain its transfer ID and inspect the receiver result.'
      ]
    }
  };
}

async function projectInput(request) {
  const project = await fs.realpath(request.projectRoot);
  let author = await optionalJSON(path.join(project, 'hanlin.authoring.json')) ?? {};
  if (author.schemaVersion !== undefined && author.schemaVersion !== 1) throw new Error('Unsupported hanlin.authoring.json version.');
  const packagedAuthor = author.sourceRoot ? author : null;
  const sourceRoot = author.sourceRoot ? await fs.realpath(child(project, author.sourceRoot)) : project;
  if (!inside(project, sourceRoot)) throw new Error('Authoring sources resolve outside the package.');
  // The original project metadata survives archive import; the outer file binds the source root.
  if (sourceRoot !== project) author = {...author, ...(await optionalJSON(path.join(sourceRoot, 'hanlin.authoring.json')) ?? {})};
  const script = await json(path.join(sourceRoot, 'script.json'));
  const pkg = await optionalJSON(path.join(sourceRoot, 'package.json')) ?? {};
  const widgetEngines = ['widgetEngine', 'widget_engine', 'engine']
    .filter(key => Object.hasOwn(script, key)).map(key => script[key]);
  const widgetEngine = widgetEngines[0];
  if (widgetEngines.some(value => !['legacy', 'expo', 'scriptwidget'].includes(value))
      || new Set(widgetEngines).size > 1
      || (widgetEngine === 'expo' && script.hanlinRuntime !== 'hanlin-expo')
      || (widgetEngine === 'scriptwidget' && script.hanlinRuntime === 'hanlin-expo')) {
    throw Object.assign(new Error('Widget renderer and foreground runtime declarations conflict with the native package contract.'),
      {miniAppCode: 'MINIAPP_WIDGET_ENGINE_INVALID', filename: 'script.json'});
  }
  // A NativeScript app can host a ScriptWidget widget. The renderer does not
  // replace the application's original foreground runtime or compiler.
  const inferred = script.hanlinRuntime === 'hanlin-expo' ? 'expo'
    : script.hanlinRuntime === 'hanlin-nativescript' ? 'nativescript'
    : widgetEngine === 'scriptwidget' ? 'scriptwidget' : null;
  const engine = request.engine ?? author.engine ?? inferred;
  if (!engines.has(engine)) throw new Error('Specify expo, nativescript, or scriptwidget in hanlin.authoring.json.');
  if (author.engine && author.engine !== engine) throw new Error('Requested engine differs from the authoring project.');
  if (inferred && inferred !== engine) throw new Error('script.json runtime differs from the authoring engine.');
  const entry = author.entry ?? (engine === 'scriptwidget' ? script.entry : null);
  if (!entry) throw new Error('hanlin.authoring.json must declare the source entry (for example index.tsx).');
  const entryFile = child(sourceRoot, entry);
  if (!(await fs.stat(entryFile)).isFile()) throw new Error('Authoring entry must be a source file.');
  const assistant = assistantToolSourceEntries(script, {...author, entry}, engine);
  const assistantTools = [];
  for (const tool of assistant.entries) {
    const sourceFile = child(sourceRoot, tool.source);
    if (!(await fs.stat(sourceFile).then(info => info.isFile(), () => false))) {
      assistant.diagnostics.push(finding('MINIAPP_ASSISTANT_SOURCE_MISSING',
        'The dedicated assistant source does not exist: ' + tool.source, 'hanlin.authoring.json'));
      continue;
    }
    if (!inside(sourceRoot, await fs.realpath(sourceFile))) throw new Error('Assistant source leaves its project.');
    assistantTools.push({...tool, sourceFile});
  }
  return {project, sourceRoot, author, packagedAuthor, script, pkg, engine, widgetEngine, entry, entryFile,
    assistantTools, assistantDiagnostics: assistant.diagnostics};
}

async function fileHashes(root, exclude = new Set()) {
  const hashes = {};
  async function walk(directory, prefix = '') {
    for (const entry of await fs.readdir(directory, {withFileTypes: true})) {
      if (!prefix && exclude.has(entry.name)) continue;
      const name = prefix ? prefix + '/' + entry.name : entry.name;
      if (entry.isDirectory()) await walk(path.join(directory, entry.name), name);
      else if (entry.isFile()) hashes[name] = sha256(await fs.readFile(path.join(directory, entry.name)));
    }
  }
  await walk(root);
  return hashes;
}

async function packageConsistency(input) {
  if (!input.packagedAuthor) return [];
  const diagnostics = [];
  for (const [field, root, code] of [
    ['sourceHashes', input.sourceRoot, 'MINIAPP_SOURCE_CHANGED'],
    ['compiledHashes', input.project, 'MINIAPP_COMPILED_OUTPUT_CHANGED']
  ]) {
    const hashes = input.packagedAuthor[field];
    if (!hashes || typeof hashes !== 'object' || !Object.keys(hashes).length) {
      diagnostics.push(finding('MINIAPP_BUILD_IDENTITY_MISSING', 'The source-preserving package has no ' + field + ' build identity.',
        'hanlin.authoring.json', 'Build again from ' + input.sourceRoot + ' with build_miniapp.'));
      continue;
    }
    for (const [name, expected] of Object.entries(hashes)) {
      let actual;
      try { actual = sha256(await fs.readFile(child(root, name))); } catch {}
      if (actual !== expected) diagnostics.push(finding(code, 'The package no longer matches its recorded build: ' + name,
        name, 'Repair and validate the source project, then build a fresh archive before importing.'));
    }
  }
  return diagnostics;
}

async function parseProject(ts, input, sdkRoot, sdkEngine, fallbackConfig, useProjectConfig = true, collectDiagnostics = true) {
  const basePath = sdkEngine.tsconfigPath ? child(sdkRoot, sdkEngine.tsconfigPath) : null;
  let base = {options: {}, errors: []};
  if (basePath) {
    const config = ts.readConfigFile(basePath, ts.sys.readFile);
    base = ts.parseJsonConfigFileContent(config.config ?? {}, ts.sys, path.dirname(basePath), {}, basePath);
    if (config.error) base.errors.push(config.error);
    // Base templates describe options/types. A template without root source files is expected.
    base.errors = base.errors.filter(item => item.code !== 18003);
  }
  const toolingRoot = child(sdkRoot, sdkEngine.toolingRoot);
  const originalPackages = new Set(Object.keys(sdkEngine.packageVersions ?? {}));
  const isOriginalPackage = name => originalPackages.has(packageName(name));
  const configPath = child(input.sourceRoot, input.author.tsconfig ?? 'tsconfig.json');
  const sourceConfig = fallbackConfig && (!useProjectConfig || !ts.sys.fileExists(configPath))
    ? {config: fallbackConfig} : ts.readConfigFile(configPath, ts.sys.readFile);
  const config = {...sourceConfig.config};
  if (input.originalWidgetManifestText !== undefined)
    config.compilerOptions = {...config.compilerOptions, allowJs: true, checkJs: true};
  const resolveExtendedConfig = value => {
    if (typeof value !== 'string' || value.startsWith('.') || path.isAbsolute(value)) return value;
    if (isOriginalPackage(value) && !ts.sys.fileExists(path.join(toolingRoot, 'node_modules', packageName(value), 'package.json')))
      return path.join(toolingRoot, 'node_modules', value);
    const roots = isOriginalPackage(value) ? [toolingRoot] : [input.sourceRoot, toolingRoot];
    for (const root of roots) {
      const resolve = createRequire(path.join(root, 'package.json')).resolve;
      for (const specifier of [value, path.join(root, 'node_modules', value)]) {
        try {
          const resolved = resolve(specifier);
          if (!isOriginalPackage(value) || inside(ts.sys.realpath(path.join(toolingRoot, 'node_modules', packageName(value))), resolved)) return resolved;
        } catch (error) { if (!['MODULE_NOT_FOUND', 'ERR_PACKAGE_PATH_NOT_EXPORTED'].includes(error.code)) throw error; }
      }
    }
    // A missing canonical config must not fall back to another checkout's package.
    return isOriginalPackage(value) ? path.join(toolingRoot, 'node_modules', value) : value;
  };
  if (config.extends) config.extends = Array.isArray(config.extends)
    ? config.extends.map(resolveExtendedConfig) : resolveExtendedConfig(config.extends);
  const parsed = ts.parseJsonConfigFileContent(config, ts.sys, path.dirname(configPath), {}, configPath);
  const options = {
    target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext,
    moduleResolution: ts.ModuleResolutionKind.Bundler,
    strict: true, allowJs: true, noEmit: true,
    ...base.options, ...parsed.options,
    ...(input.originalWidgetManifestText !== undefined ? {allowJs: true, checkJs: true} : {}),
    noEmit: true, incremental: false, composite: false,
    typeRoots: [...new Set([...(parsed.options.typeRoots ?? []), ...(base.options.typeRoots ?? []),
      path.join(toolingRoot, 'node_modules', '@types')])],
    paths: {...base.options.paths, ...parsed.options.paths}
  };
  const compilerHost = ts.createCompilerHost(options);
  const sdkOptions = {...options, baseUrl: undefined, paths: undefined,
    typeRoots: [...new Set([...(base.options.typeRoots ?? []), path.join(toolingRoot, 'node_modules', '@types')])]};
  const sdkContainingFile = path.join(toolingRoot, '__hanlin_authoring__.ts');
  // TypeScript normally walks every ancestor node_modules directory. SDK
  // dependencies may use their own nested packages, but never another checkout.
  const sdkLookup = file => !path.resolve(file).split(path.sep).includes('node_modules') || inside(toolingRoot, path.resolve(file));
  const sdkResolutionHost = {...compilerHost,
    fileExists: file => sdkLookup(file) && compilerHost.fileExists(file),
    readFile: file => sdkLookup(file) ? compilerHost.readFile(file) : undefined,
    directoryExists: directory => sdkLookup(directory) && compilerHost.directoryExists(directory),
    getDirectories: directory => sdkLookup(directory) ? compilerHost.getDirectories(directory).filter(sdkLookup) : []
  };
  // Keep lookups local to this program and to their original host boundary.
  // A project result must never satisfy a canonical SDK lookup (or a later operation).
  const projectResolutionCache = ts.createModuleResolutionCache(
    compilerHost.getCurrentDirectory(), file => compilerHost.getCanonicalFileName(file), options);
  const sdkResolutionCache = ts.createModuleResolutionCache(
    sdkResolutionHost.getCurrentDirectory(), file => sdkResolutionHost.getCanonicalFileName(file), sdkOptions);
  const sdkSource = file => file && inside(toolingRoot, file);
  const resolveModule = (name, containingFile) => {
    const fromSDK = sdkSource(containingFile);
    const original = isOriginalPackage(name);
    // The supplied host owns its canonical React/Expo/NativeScript packages.
    // Keep SDK-local nested dependencies, relative imports and project aliases;
    // never satisfy a missing canonical export from an ancestor installation.
    if (fromSDK || original) {
      return (fromSDK ? ts.resolveModuleName(name, containingFile, sdkOptions, sdkResolutionHost, sdkResolutionCache).resolvedModule : undefined)
        ?? (packageName(name) ? ts.resolveModuleName(name, sdkContainingFile, sdkOptions, sdkResolutionHost, sdkResolutionCache).resolvedModule : undefined);
    }
    return ts.resolveModuleName(name, containingFile, options, compilerHost, projectResolutionCache).resolvedModule
      ?? (packageName(name) ? ts.resolveModuleName(name, sdkContainingFile, sdkOptions, sdkResolutionHost, sdkResolutionCache).resolvedModule : undefined);
  };
  compilerHost.resolveModuleNames = (names, containingFile) => names.map(name => resolveModule(name, containingFile));
  compilerHost.resolveTypeReferenceDirectives = (names, containingFile, redirectedReference, compilerOptions) =>
    names.map(name => {
      const requested = typeof name === 'string' ? name : name.fileName;
      const fromSDK = sdkSource(containingFile);
      const original = isOriginalPackage(requested) || originalPackages.has('@types/' + requested.replace(/^@/, '').replace('/', '__'));
      const origins = fromSDK ? [[containingFile, sdkOptions], [sdkContainingFile, sdkOptions]]
        : original ? [[sdkContainingFile, sdkOptions]]
        : [[containingFile, compilerOptions ?? options], [sdkContainingFile, sdkOptions]];
      for (const [origin, settings] of origins) {
        const resolved = ts.resolveTypeReferenceDirective(requested, origin, settings, settings === sdkOptions ? sdkResolutionHost : compilerHost, redirectedReference).resolvedTypeReferenceDirective;
        if (resolved) return resolved;
      }
      const module = ts.resolveModuleName(requested, sdkContainingFile, sdkOptions, sdkResolutionHost, sdkResolutionCache).resolvedModule;
      return module && /\.d\.[cm]?ts$/.test(module.resolvedFileName)
        ? {primary: false, resolvedFileName: module.resolvedFileName, packageId: module.packageId, isExternalLibraryImport: true}
        : undefined;
    });
  const rootNames = [...new Set([...parsed.fileNames, input.entryFile, ...input.assistantTools.map(tool => tool.sourceFile),
    ...(base.fileNames ?? []).filter(file => ts.isDeclarationFileName(file))])];
  const program = ts.createProgram({rootNames, options, host: compilerHost, projectReferences: parsed.projectReferences});
  const diagnostics = [...base.errors, ...(sourceConfig.error ? [sourceConfig.error] : []),
    ...parsed.errors, ...(collectDiagnostics ? ts.getPreEmitDiagnostics(program) : [])];
  return {program, compilerHost, options, sdkOptions, toolingRoot, originalPackages,
    diagnostics: deduplicate(diagnostics.map(item => normalizedDiagnostic(ts, item, input.sourceRoot)))};
}


// This metadata is shared with HanlinWidgetHostAction and the native widget
// compiler. JSON files do not receive TypeScript's excess-property checks.
function validateWidgetHostActions(input) {
  const diagnostics = [];
  const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
  const ordinaryJSON = value => value === null || typeof value === 'string' || typeof value === 'boolean'
    || (typeof value === 'number' && Number.isFinite(value))
    || (Array.isArray(value) ? value.every(ordinaryJSON)
      : object(value) && Object.values(value).every(ordinaryJSON));
  const groups = [];
  const widget = input.script.hanlinWidget;
  if (object(widget) && widget.actions !== undefined) {
    if (Array.isArray(widget.actions)) groups.push({path: 'hanlinWidget.actions', actions: widget.actions, host: true});
    else diagnostics.push(finding('MINIAPP_WIDGET_HOST_ACTION_INVALID',
      'hanlinWidget.actions must be an array of declared widget actions.', 'script.json'));
  }
  if (object(input.script.nativePresentations)) {
    for (const [id, panel] of Object.entries(input.script.nativePresentations)) {
      if (object(panel) && Array.isArray(panel.actions))
        groups.push({path: 'nativePresentations.' + id + '.actions', actions: panel.actions, host: false});
    }
  }
  const entrypoints = Array.isArray(input.script.entrypoints) ? input.script.entrypoints : [];
  const declaredActions = Array.isArray(input.script.actions) ? input.script.actions : [];
  for (const group of groups) for (const [index, action] of group.actions.entries()) {
    if (!object(action) || (action.kind !== 'hostAction' && action.hostAction == null)) continue;
    const location = group.path + '[' + index + ']';
    const reject = message => diagnostics.push(finding('MINIAPP_WIDGET_HOST_ACTION_INVALID',
      location + ': ' + message, 'script.json',
      'Declare a hostAction targeting one same-package appIntent entrypoint and its registered action; keep native presentation callbacks local.'));
    if (!group.host) { reject('Host actions are supported by widgets and Live Activities, not native presentation panels.'); continue; }
    if (!['expo', 'nativescript'].includes(input.engine)) {
      reject('The containing package must use the Expo or NativeScript foreground runtime.'); continue;
    }
    if (action.kind !== 'hostAction' || action.handler != null || action.stateKey != null) {
      reject('hostAction must not also declare a local handler or stateKey.'); continue;
    }
    const target = action.hostAction;
    if (typeof action.id !== 'string' || !action.id || Buffer.byteLength(action.id, 'utf8') > 256 || !object(target) ||
        typeof target.entrypointID !== 'string' || !target.entrypointID || Buffer.byteLength(target.entrypointID, 'utf8') > 128 ||
        typeof target.actionName !== 'string' || target.actionName.length > 255 ||
        !/^[A-Za-z0-9]+(?:[._-][A-Za-z0-9]+)*$/.test(target.actionName)) {
      reject('A widget action ID, appIntent entrypointID and valid exact actionName are required.'); continue;
    }
    if (group.actions.filter(item => object(item) && item.id === action.id).length !== 1) {
      reject('The widget action ID must identify exactly one declaration.'); continue;
    }
    if (Object.hasOwn(target, 'parameters') && !ordinaryJSON(target.parameters)) {
      reject('parameters must contain ordinary JSON with finite numbers.'); continue;
    }
    const entries = entrypoints.filter(item => object(item) && item.id === target.entrypointID);
    const actions = declaredActions.filter(item => object(item) && item.id === target.actionName);
    if (entries.length !== 1 || entries[0].kind !== 'appIntent' || actions.length !== 1) {
      reject('The target must identify exactly one declared appIntent entrypoint and actions[].id.'); continue;
    }
    const entry = entries[0], declared = actions[0];
    if (typeof entry.exportedSymbol === 'string' && entry.exportedSymbol !== target.actionName) {
      reject('The appIntent exportedSymbol does not match actionName.'); continue;
    }
    const handler = typeof declared.handler === 'string' ? declared.handler
      : typeof declared.entrypoint === 'string' ? declared.entrypoint : null;
    const paths = entrypoints.filter(object).map(item => item.sourcePath);
    const resolved = handler != null && !paths.includes(handler) && paths.includes('source/' + handler)
      ? 'source/' + handler : handler;
    if (typeof entry.sourcePath !== 'string' || !entry.sourcePath || resolved !== entry.sourcePath) {
      reject('The registered action handler must match the prepared appIntent sourcePath.'); continue;
    }
  }
  return diagnostics;
}

async function validateNativePresentations(input, sdk, compiler) {
  const declarations = input.script.nativePresentations;
  const entries = Array.isArray(input.script.entrypoints) ? input.script.entrypoints : [];
  const requiredPanels = entries.filter(item => item && ['keyboard', 'notificationUI'].includes(item.kind));
  const missingPanels = requiredPanels.filter(item => !declarations || !Object.hasOwn(declarations, item.id))
    .map(item => finding('MINIAPP_SYSTEM_PRESENTATION_REQUIRED',
      item.kind + ' entrypoint ' + String(item.id) + ' requires its nativePresentations declaration.', 'script.json',
      'Declare a separately compiled original Expo or ScriptWidget native presentation for this system entrypoint.'));
  const declaredActions = Array.isArray(input.script.actions) ? input.script.actions : [];
  const systemActionDiagnostics = [];
  for (const entry of entries.filter(item => item && ['capture', 'spotlight'].includes(item.kind))) {
    if (entry.kind === 'spotlight' && typeof entry.exportedSymbol !== 'string') continue;
    const name = entry.exportedSymbol;
    const matches = declaredActions.filter(item => item && item.id === name);
    const action = matches.length === 1 ? matches[0] : null;
    const handler = typeof action?.handler === 'string' ? action.handler
      : typeof action?.entrypoint === 'string' ? action.entrypoint : null;
    if (typeof name !== 'string' || name.length > 255 || !/^[A-Za-z0-9]+(?:[._-][A-Za-z0-9]+)*$/.test(name)
        || matches.length !== 1 || typeof entry.sourcePath !== 'string'
        || !(handler === entry.sourcePath || handler !== null && 'source/' + handler === entry.sourcePath))
      systemActionDiagnostics.push(finding('MINIAPP_SYSTEM_ACTION_INVALID',
        entry.kind + ' entrypoint ' + String(entry.id) + ' must name one declared prepared action in exportedSymbol.',
        'script.json', 'Set exportedSymbol to one actions[].id and target the same prepared foreground bundle with its handler.'));
  }
  const metadataDiagnostics = [...missingPanels, ...systemActionDiagnostics];
  if (!declarations) return {programs: [], sourceFiles: [], diagnostics: metadataDiagnostics};
  if (typeof declarations !== 'object' || Array.isArray(declarations))
    return {programs: [], sourceFiles: [], diagnostics: [...metadataDiagnostics, finding('MINIAPP_NATIVE_PRESENTATIONS_INVALID',
      'nativePresentations must map entrypoint IDs to native presentation descriptors.', 'script.json')]};
  const programs = [];
  const sourceFiles = [];
  const diagnostics = [...metadataDiagnostics];
  const visited = new Set();
  for (const [identifier, presentation] of Object.entries(declarations)) {
    if (presentation?.contentType === 'openUI') {
      // Validate the shared declaration and text envelope, not another OpenUI
      // language or catalog. The installed Share host resolves the exact profile
      // and its capabilities through the original native renderer.
      const validKey = value => typeof value === 'string' && value.length > 0
        && Buffer.byteLength(value, 'utf8') <= 256
        && Buffer.from(value, 'utf8').toString('utf8') === value
        && !/[\p{Cc}\p{Cf}]/u.test(value);
      const matches = entries.filter(entry => entry?.id === identifier);
      if (!['expo', 'nativescript'].includes(input.engine)
          || matches.length !== 1 || matches[0].kind !== 'appIntent'
          || typeof presentation.sourcePath !== 'string'
          || !validKey(presentation.profileID) || !Number.isSafeInteger(presentation.profileVersion)
          || presentation.profileVersion <= 0 || !validKey(presentation.resultStateKey)
          || ['engine', 'sourceFormat', 'actions', 'input'].some(key => Object.hasOwn(presentation, key))) {
        diagnostics.push(finding('MINIAPP_NATIVE_PRESENTATION_INVALID',
          'OpenUI presentation ' + identifier + ' requires one appIntent entrypoint, sourcePath, an exact positive profile version, profileID and resultStateKey, without widget-only fields.',
          'script.json', 'Use the OpenUIPresentationDefinition from the original system-surface declarations; native profile and Share availability are checked by the installed host.'));
        continue;
      }
      const entryFile = child(input.sourceRoot, presentation.sourcePath);
      if (presentation.sourcePath.includes('\\') || /^\p{L}:/u.test(presentation.sourcePath)
          || slash(path.relative(input.sourceRoot, entryFile)) !== presentation.sourcePath) {
        diagnostics.push(finding('MINIAPP_PRESENTATION_SOURCE_INVALID',
          'OpenUI sourcePath must be a normalized package-relative path.', presentation.sourcePath));
        continue;
      }
      if (!await fs.stat(entryFile).then(info => info.isFile(), () => false)) {
        diagnostics.push(finding('MINIAPP_PRESENTATION_SOURCE_MISSING',
          'Native presentation source does not exist: ' + presentation.sourcePath, presentation.sourcePath));
        continue;
      }
      const actual = await fs.realpath(entryFile);
      if (!inside(input.sourceRoot, actual)) throw new Error('Project source resolves outside its source directory: ' + presentation.sourcePath);
      const bytes = await fs.readFile(actual);
      const program = bytes.toString('utf8');
      if (!program.trim() || !Buffer.from(program, 'utf8').equals(bytes)) {
        diagnostics.push(finding('MINIAPP_PRESENTATION_PROGRAM_INVALID',
          'OpenUI source must contain a nonempty UTF-8 program.', presentation.sourcePath));
        continue;
      }
      // The existing package copier retains these bytes verbatim. Native import
      // still enforces its original program limits and profile/rendering contract.
      sourceFiles.push(entryFile);
      continue;
    }
    if (!presentation || (Object.hasOwn(presentation, 'contentType') && presentation.contentType !== 'widget')
        || !['expo', 'scriptwidget'].includes(presentation.engine) ||
        !['jsx', 'tsx', 'javascript', 'expo-layout'].includes(presentation.sourceFormat) ||
        (presentation.sourceFormat === 'expo-layout' && presentation.engine !== 'expo') ||
        typeof presentation.sourcePath !== 'string') {
      diagnostics.push(finding('MINIAPP_NATIVE_PRESENTATION_INVALID',
        'Native presentation ' + identifier + ' must declare an Expo or ScriptWidget renderer, a supported sourceFormat, and sourcePath.', 'script.json'));
      continue;
    }
    const entryFile = child(input.sourceRoot, presentation.sourcePath);
    const identity = presentation.engine + ':' + entryFile;
    if (visited.has(identity)) continue;
    visited.add(identity);
    const descriptor = sdk.engines[presentation.engine];
    if (!descriptor) {
      diagnostics.push(finding('MINIAPP_PRESENTATION_SDK_MISSING',
        'The installed author SDK lacks the native presentation engine: ' + presentation.engine, presentation.sourcePath,
        'Stage the original ' + presentation.engine + ' SDK from the same host build, then validate again.'));
      continue;
    }
    if (!await fs.stat(entryFile).then(info => info.isFile(), () => false)) {
      diagnostics.push(finding('MINIAPP_PRESENTATION_SOURCE_MISSING',
        'Native presentation source does not exist: ' + presentation.sourcePath, presentation.sourcePath));
      continue;
    }
    sourceFiles.push(entryFile);
    if (presentation.sourceFormat === 'expo-layout') {
      // The actual native compiler accepts a serialized layout expression, which
      // may be JSON or JavaScript (including a props => layout function).
      // Parse with the original Expo Babel parser; native layout decoding still
      // belongs to the native renderer, so no replacement schema is invented.
      const requireSDK = createRequire(path.join(child(sdk.sdkRoot, descriptor.toolingRoot), 'package.json'));
      const parser = requireSDK('@babel/parser');
      try { parser.parseExpression(await fs.readFile(entryFile, 'utf8'), {sourceType: 'script'}); }
      catch (error) {
        diagnostics.push({...finding('MINIAPP_PRESENTATION_LAYOUT_INVALID', error.message, presentation.sourcePath),
          ...(error.loc ? {line: error.loc.line, column: error.loc.column + 1} : {})});
      }
      continue;
    }
    let nativeRoot = path.dirname(entryFile);
    // Use a native subtree config when present, never inherit the outer Expo/React
    // JSX config into a different native renderer's TypeScript environment.
    let directory = nativeRoot;
    while (directory !== input.sourceRoot && inside(input.sourceRoot, directory)) {
      if (await fs.stat(path.join(directory, 'tsconfig.json')).then(info => info.isFile(), () => false)) {
        nativeRoot = directory;
        break;
      }
      directory = path.dirname(directory);
    }
    const nativeInput = {...input, sourceRoot: nativeRoot, entryFile, assistantTools: [],
      entry: slash(path.relative(nativeRoot, entryFile)),
      author: {engine: presentation.engine, tsconfig: 'tsconfig.json'}};
    const ts = compiler ?? (await import(pathToFileURL(child(sdk.sdkRoot, descriptor.typescriptPath)).href)).default;
    const parsed = await parseProject(ts, nativeInput, sdk.sdkRoot, descriptor,
      {files: [nativeInput.entry], compilerOptions: {strict: true, allowJs: true}},
      presentation.engine === input.engine || nativeRoot !== input.sourceRoot);
    programs.push(parsed.program);
    diagnostics.push(...parsed.diagnostics.map(diagnostic => ({...diagnostic,
      ...(diagnostic.file ? {file: slash(path.relative(input.sourceRoot,
        path.resolve(nativeRoot, diagnostic.file)))} : {})})));
  }
  return {programs, sourceFiles, diagnostics: deduplicate(diagnostics)};
}

async function copyNativePresentationSources(input, programs, stage, declaredSources = [], protectedPaths = []) {
  const sources = new Set(declaredSources);
  const openUISources = new Set(Object.values(input.script.nativePresentations ?? {})
    .filter(presentation => presentation?.contentType === 'openUI')
    .map(presentation => child(input.sourceRoot, presentation.sourcePath)));
  const mayCopyOpenUI = async (relative, bytes, target) => {
    const conflict = () => Object.assign(
      new Error('OpenUI presentation sources and resources must not replace generated or retained package content: ' + relative),
      {miniAppCode: 'MINIAPP_PRESENTATION_OUTPUT_CONFLICT', filename: child(input.sourceRoot, relative)});
    // Match the original archive collision policy for comparison only; do not
    // change filesystem paths or the caller's raw source/profile/result keys.
    const pathKey = value => value.normalize('NFC').toLowerCase();
    const targetKey = pathKey(target);
    if (protectedPaths.some(owned => inside(pathKey(owned), targetKey) || inside(targetKey, pathKey(owned)))) throw conflict();
    // Check actual output ancestors as well as the leaf; an absent leaf below a
    // link or non-directory must not be treated as an available destination.
    for (let directory = path.dirname(target); inside(stage, directory); directory = path.dirname(directory)) {
      try {
        const info = await fs.lstat(directory);
        if (!info.isDirectory() || info.isSymbolicLink()) throw conflict();
      } catch (error) { if (error.code !== 'ENOENT') throw error; }
      if (directory === stage) break;
    }
    let info;
    try { info = await fs.lstat(target); }
    catch (error) { if (error.code !== 'ENOENT') throw error; return true; }
    if (!info.isFile() || info.isSymbolicLink()) throw conflict();
    if (!(await fs.readFile(target)).equals(bytes)) throw conflict();
    return false; // Preserve an already identical regular output without rewriting it.
  };
  for (const program of programs) for (const source of program.getSourceFiles()) {
    if (!source.isDeclarationFile && inside(input.sourceRoot, source.fileName) &&
        !source.fileName.includes(path.sep + 'node_modules' + path.sep)) sources.add(source.fileName);
  }
  for (const source of sources) {
    const relative = path.relative(input.sourceRoot, source);
    const target = child(stage, relative);
    if (openUISources.has(source) && !await mayCopyOpenUI(relative, await fs.readFile(source), target)) continue;
    await fs.mkdir(path.dirname(target), {recursive: true});
    await fs.copyFile(source, target);
  }
  if (sources.size && input.engine === 'nativescript')
    await copyResources(input, stage, undefined, stage, openUISources.size ? mayCopyOpenUI : undefined);
}

async function retainSources(input, stage, parsed, nativePrograms = []) {
  const compilerFiles = [parsed.program, ...nativePrograms].flatMap(program => program.getSourceFiles()).map(file => path.resolve(file.fileName));
  const destination = path.join(stage, 'source');
  const outputRoot = await fs.realpath(stage);
  const hashes = {};
  async function walk(directory, relative = '', ancestors = new Set()) {
    const actual = await fs.realpath(directory);
    if (ancestors.has(actual)) throw new Error('Project source contains a circular directory link: ' + relative);
    const nextAncestors = new Set([...ancestors, actual]);
    for (const entry of await fs.readdir(directory, {withFileTypes: true})) {
      if (ignoredDirectories.has(entry.name)) continue;
      const name = relative ? relative + '/' + entry.name : entry.name;
      const file = path.join(actual, entry.name);
      const source = entry.isSymbolicLink() ? await fs.realpath(file) : file;
      const stat = entry.isSymbolicLink() ? await fs.stat(source) : entry;
      // Root output folders are omitted only when no actual compiler input lives there.
      // A nested source folder such as src/build is ordinary authoring content.
      if (!relative && stat.isDirectory() && ['dist', 'build'].includes(entry.name) &&
          !compilerFiles.some(source => inside(file, source))) continue;
      // Custom output may live below the authored project or a relative link.
      // Exclude its canonical tree before retaining any generated files.
      if (inside(outputRoot, source)) continue;
      if (!inside(input.sourceRoot, source)) throw Object.assign(
        new Error('Project source resolves outside the authored project: ' + name), {
          miniAppCode: 'MINIAPP_SOURCE_OUTSIDE_PROJECT', filename: path.join(input.sourceRoot, name),
          remediation: 'Move this source into the project, or remove the external source link, then build again.'
        });
      if (stat.isDirectory()) { await walk(source, name, nextAncestors); continue; }
      if (!stat.isFile()) continue;
      const bytes = await fs.readFile(source);
      const target = child(destination, name);
      await fs.mkdir(path.dirname(target), {recursive: true});
      await fs.writeFile(target, bytes);
      hashes[name] = sha256(bytes);
    }
  }
  await walk(input.sourceRoot);
  await copyResources(input, destination, (name, bytes) => { hashes[name] = sha256(bytes); }, stage);
  return {hashes, destination};
}

async function copyResources(input, root, didCopy, excludedRoot = root, willCopy) {
  const outputRoot = await fs.realpath(excludedRoot);
  const copy = async (relative, ancestors = new Set()) => {
    const actual = await fs.realpath(child(input.sourceRoot, relative));
    if (!inside(input.sourceRoot, actual)) throw new Error('Resource leaves the project: ' + relative);
    // An explicitly selected containing directory must never recursively copy
    // this build's own output into itself.
    if (inside(outputRoot, actual)) return;
    const info = await fs.stat(actual);
    if (info.isDirectory()) {
      if (ancestors.has(actual)) throw new Error('Resource contains a circular directory link: ' + relative);
      const next = new Set([...ancestors, actual]);
      for (const name of (await fs.readdir(actual)).sort()) await copy(path.posix.join(relative, name), next);
      return;
    }
    if (!info.isFile()) throw new Error('Resource must be a regular file or directory: ' + relative);
    const bytes = await fs.readFile(actual);
    const target = child(root, relative);
    if (willCopy && !await willCopy(relative, bytes, target)) return;
    await fs.mkdir(path.dirname(target), {recursive: true});
    await fs.writeFile(target, bytes);
    didCopy?.(relative, bytes);
  };
  for (const resource of input.author.resources ?? []) await copy(resource);
}

function relativeImportTransformer(ts, parsed, input, sourceOutputs) {
  return context => {
    const rewrite = (specifier, sourceFile) => {
      if (!ts.isStringLiteral(specifier)) return specifier;
      const resolved = parsed.compilerHost.resolveModuleNames([specifier.text], sourceFile.fileName)[0];
      if (!resolved || !inside(input.sourceRoot, resolved.resolvedFileName) || resolved.resolvedFileName.endsWith('.d.ts')) return specifier;
      const importerOutput = sourceOutputs.get(path.resolve(sourceFile.fileName));
      const targetOutput = sourceOutputs.get(path.resolve(resolved.resolvedFileName));
      const relative = targetOutput && importerOutput
        ? slash(path.relative(path.dirname(importerOutput), targetOutput))
        : slash(path.relative(path.dirname(sourceFile.fileName), resolved.resolvedFileName));
      return ts.factory.createStringLiteral(relative.startsWith('.') ? relative : './' + relative);
    };
    return sourceFile => {
      const visit = node => {
        if (ts.isImportDeclaration(node))
          return ts.factory.updateImportDeclaration(node, node.modifiers, node.importClause, rewrite(node.moduleSpecifier, sourceFile), node.attributes);
        if (ts.isExportDeclaration(node) && node.moduleSpecifier)
          return ts.factory.updateExportDeclaration(node, node.modifiers, node.isTypeOnly, node.exportClause, rewrite(node.moduleSpecifier, sourceFile), node.attributes);
        if (ts.isCallExpression(node) && node.expression.kind === ts.SyntaxKind.ImportKeyword && node.arguments.length)
          return ts.factory.updateCallExpression(node, node.expression, node.typeArguments, [rewrite(node.arguments[0], sourceFile), ...node.arguments.slice(1)]);
        return ts.visitEachChild(node, visit, context);
      };
      return ts.visitNode(sourceFile, visit);
    };
  };
}


function runtimePackageName(specifier) {
  if (specifier.startsWith('.') || path.isAbsolute(specifier) || specifier.includes(':') || specifier.startsWith('#')) return null;
  return specifier.startsWith('@') ? specifier.split('/').slice(0, 2).join('/') : specifier.split('/')[0];
}
function runtimeImports(ts, emittedSources) {
  const packages = new Set();
  const sources = new Map([...emittedSources].map(([file, source]) =>
    [slash(file), ts.createSourceFile(slash(file), source, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS)]));
  const host = {
    getSourceFile: file => sources.get(file), getDefaultLibFileName: () => '', writeFile: () => {},
    getCurrentDirectory: () => slash(process.cwd()), getDirectories: () => [],
    fileExists: file => sources.has(file), readFile: file => sources.get(file)?.text,
    getCanonicalFileName: file => file, useCaseSensitiveFileNames: () => true, getNewLine: () => '\n'
  };
  const program = ts.createProgram([...sources.keys()],
    {allowJs: true, noLib: true, noResolve: true, noEmit: true, target: ts.ScriptTarget.Latest}, host);
  const checker = program.getTypeChecker();
  for (const ast of sources.values()) {
    // Separate emitted scripts can share a TypeScript global symbol. Only a
    // declaration in this actual emitted AST can shadow this file's require.
    const declarations = node => (checker.getSymbolAtLocation(node)?.declarations ?? [])
      .filter(declaration => declaration.getSourceFile() === ast);
    const importsModule = declaration => {
      let parent = declaration.parent;
      while (parent && !ts.isImportDeclaration(parent) && !ts.isSourceFile(parent)) parent = parent.parent;
      return parent && ts.isImportDeclaration(parent) && ts.isStringLiteralLike(parent.moduleSpecifier)
        && ['node:module', 'module'].includes(parent.moduleSpecifier.text);
    };
    const isCreateRequire = (node, seen = new Set()) => {
      if (ts.isParenthesizedExpression(node)) return isCreateRequire(node.expression, seen);
      if (ts.isPropertyAccessExpression(node) && node.name.text === 'createRequire' && ts.isIdentifier(node.expression))
        return declarations(node.expression).some(declaration =>
          (ts.isNamespaceImport(declaration) || ts.isImportClause(declaration)) && importsModule(declaration));
      if (!ts.isIdentifier(node)) return false;
      const symbol = checker.getSymbolAtLocation(node);
      if (!symbol || seen.has(symbol)) return false;
      const visited = new Set(seen).add(symbol);
      return declarations(node).some(declaration =>
        ts.isImportSpecifier(declaration) && (declaration.propertyName ?? declaration.name).text === 'createRequire' && importsModule(declaration)
        || ts.isVariableDeclaration(declaration) && declaration.initializer && isCreateRequire(declaration.initializer, visited));
    };
    const isRuntimeRequire = (node, seen = new Set()) => {
      const local = declarations(node);
      if (local.length === 0 && node.text === 'require') return true;
      const symbol = checker.getSymbolAtLocation(node);
      if (!symbol || seen.has(symbol)) return false;
      const visited = new Set(seen).add(symbol);
      // Follow initializer aliases of genuine loaders within this emitted AST.
      return local.some(declaration => {
        if (!ts.isVariableDeclaration(declaration) || !declaration.initializer) return false;
        let initializer = declaration.initializer;
        while (ts.isParenthesizedExpression(initializer)) initializer = initializer.expression;
        return ts.isIdentifier(initializer) ? isRuntimeRequire(initializer, visited)
          : ts.isCallExpression(initializer) && isCreateRequire(initializer.expression);
      });
    };
    const add = literal => {
      if (literal && ts.isStringLiteralLike(literal)) {
        const name = runtimePackageName(literal.text);
        if (name) packages.add(name);
      }
    };
    const visit = node => {
      if (ts.isImportDeclaration(node) || ts.isExportDeclaration(node)) add(node.moduleSpecifier);
      if (ts.isCallExpression(node) &&
          (node.expression.kind === ts.SyntaxKind.ImportKeyword || ts.isIdentifier(node.expression)
            && isRuntimeRequire(node.expression)
            || ts.isPropertyAccessExpression(node.expression) && node.expression.name.text === 'resolve'
              && ts.isIdentifier(node.expression.expression) && isRuntimeRequire(node.expression.expression))) add(node.arguments[0]);
      ts.forEachChild(node, visit);
    };
    visit(ast);
  }
  return packages;
}
async function installedPackage(name, from, fallback, boundary) {
  // A supplied SDK fallback is a complete installed graph, not a starting point
  // for searching unrelated ancestor installations.
  for (const [start, limit] of [[from, boundary], [fallback, fallback]]) {
    if (!start) continue;
    let directory = start;
    while (!limit || inside(limit, directory)) {
      const candidate = path.join(directory, 'node_modules', name);
      if (await optionalJSON(path.join(candidate, 'package.json'))) return fs.realpath(candidate);
      const parent = path.dirname(directory);
      if (parent === directory) break;
      directory = parent;
    }
  }
  return null;
}
async function copyNativeScriptDependencies(ts, input, parsed, app, emittedSources) {
  // These exact shared modules are linked by the original NativeScript host.
  const provided = new Set(['@nativescript/core', '@hanlin/host-services', '@hanlin/window-factory']);
  const names = new Set([...Object.keys(input.pkg.dependencies ?? {}),
    ...Object.keys(input.pkg.hanlinNativeScript?.plugins ?? {}), ...runtimeImports(ts, emittedSources)]);
  const locations = new Map();
  const copied = new Set();
  const directSources = new Map();
  const nativePlugins = {};
  const directVersions = {};
  const rootModules = path.join(app, 'node_modules');
  const copy = async (name, source, importer) => {
    if (provided.has(name)) return;
    let destination = path.join(rootModules, name);
    if (importer) {
      let directory = importer;
      while (inside(app, directory)) {
        const candidate = path.join(directory, 'node_modules', name);
        if (locations.has(candidate)) {
          if (locations.get(candidate) === source) return;
          destination = path.join(importer, 'node_modules', name);
          break;
        }
        const parent = path.dirname(directory);
        if (parent === directory) break;
        directory = parent;
      }
    }
    if (locations.get(destination) === source && copied.has(destination)) return;
    if (locations.has(destination) && locations.get(destination) !== source) throw new Error('Runtime dependency version collision at ' + destination);
    locations.set(destination, source);
    copied.add(destination);
    const pkg = await json(path.join(source, 'package.json'));
    if (!importer) directVersions[name] = pkg.version;
    if (pkg.nativescript?.platforms?.ios) nativePlugins[name] = pkg.version;
    await fs.cp(source, destination, {recursive: true, dereference: true, filter: file => {
      if (file === source) return true;
      const relative = path.relative(source, file);
      return !relative.split(path.sep).some(part => ['node_modules', '.git', '.bin'].includes(part)) &&
        !/\.(?:node|a|o|so|dylib|dll|exe|framework|xcframework)$/.test(file);
    }});
    const required = {...pkg.dependencies, ...pkg.peerDependencies};
    const optional = {...pkg.optionalDependencies};
    for (const [peer, info] of Object.entries(pkg.peerDependenciesMeta ?? {}))
      if (info.optional) { optional[peer] = required[peer]; delete required[peer]; }
    for (const dependency of new Set([...Object.keys(required), ...Object.keys(optional)])) {
      if (provided.has(dependency)) continue;
      const sdkSource = inside(parsed.toolingRoot, source) || parsed.originalPackages.has(name);
      const resolved = sdkSource
        ? await installedPackage(dependency, source, parsed.toolingRoot, inside(parsed.toolingRoot, source) ? parsed.toolingRoot : source)
        : parsed.originalPackages.has(dependency)
          ? await installedPackage(dependency, parsed.toolingRoot, undefined, parsed.toolingRoot)
          : await installedPackage(dependency, source, parsed.toolingRoot);
      if (!resolved) {
        if (dependency in optional) continue;
        throw new Error('Original runtime dependency is not installed: ' + dependency + ' (used by ' + name + ').');
      }
      await copy(dependency, resolved, destination);
    }
  };
  // Reserve/copy direct modules first, then each actual installed dependency graph.
  for (const name of names) {
    if (provided.has(name)) continue;
    const source = parsed.originalPackages.has(name)
      ? await installedPackage(name, parsed.toolingRoot, undefined, parsed.toolingRoot)
      : await installedPackage(name, input.sourceRoot, parsed.toolingRoot);
    if (!source) throw new Error('Original runtime package is not installed in the project or host SDK: ' + name);
    directSources.set(name, source);
    locations.set(path.join(rootModules, name), source);
  }
  for (const [name, source] of directSources) await copy(name, source);
  return {nativePlugins, directVersions};
}

async function buildNativeScript(ts, input, parsed, stage, sdkEngine) {
  const app = path.join(stage, 'nativescript', 'app');
  const modules = path.join(app, 'modules');
  const options = {...parsed.options, noEmit: false, noEmitOnError: true,
    declaration: false, declarationMap: false, emitDeclarationOnly: false,
    rootDir: input.sourceRoot, outDir: modules, sourceMap: true, inlineSources: true,
    module: ts.ModuleKind.ESNext, moduleResolution: ts.ModuleResolutionKind.Bundler};
  const sourceFiles = parsed.program.getSourceFiles().filter(file =>
    inside(input.sourceRoot, file.fileName) && !file.isDeclarationFile && !file.fileName.includes(path.sep + 'node_modules' + path.sep));
  const host = ts.createCompilerHost(options);
  host.resolveModuleNames = parsed.compilerHost.resolveModuleNames;
  host.resolveTypeReferenceDirectives = parsed.compilerHost.resolveTypeReferenceDirectives;
  const program = ts.createProgram({rootNames: [...sourceFiles.map(file => file.fileName),
    ...parsed.program.getRootFileNames().filter(file => parsed.program.getSourceFile(file)?.isDeclarationFile)], options, host});
  const diagnostics = ts.getPreEmitDiagnostics(program);
  if (diagnostics.some(item => item.category === ts.DiagnosticCategory.Error))
    return diagnostics.map(item => normalizedDiagnostic(ts, item, input.sourceRoot));
  // Plan from actual compiler output: the original iOS loader recognizes .mjs
  // as ESM, while authored CommonJS .js must retain its original module mode.
  const moduleOutputs = new Map();
  const sourceOutputs = new Map();
  const planning = program.emit(undefined, (file, text, _bom, _error, sources) => {
    if (!/\.[cm]?js$/.test(file)) return;
    const isESM = ts.isExternalModule(ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS));
    const output = isESM ? file.replace(/\.js$/, '.mjs') : file;
    moduleOutputs.set(file, output);
    for (const source of sources ?? []) sourceOutputs.set(path.resolve(source.fileName), output);
  });
  if (planning.diagnostics.some(item => item.category === ts.DiagnosticCategory.Error))
    return planning.diagnostics.map(item => normalizedDiagnostic(ts, item, input.sourceRoot));

  const pending = [];
  const emittedSources = [];
  const emitted = program.emit(undefined, (file, text) => {
    if (!inside(modules, path.resolve(file))) throw new Error('Compiler output leaves the prepared app.');
    const output = file.endsWith('.map')
      ? (moduleOutputs.get(file.slice(0, -4)) ?? file.slice(0, -4)) + '.map'
      : moduleOutputs.get(file) ?? file;
    if (output !== file && file.endsWith('.map')) {
      const map = JSON.parse(text);
      map.file = path.basename(output.slice(0, -4));
      text = JSON.stringify(map);
    } else if (output !== file) {
      text = text.replace(/(\/\/# sourceMappingURL=[^\r\n]+)\.js\.map(\r?\n)?$/, '$1.mjs.map$2');
    }
    if (/\.[cm]?js$/.test(output)) emittedSources.push([output, text]);
    pending.push(fs.mkdir(path.dirname(output), {recursive: true}).then(() => fs.writeFile(output, text)));
  }, undefined, undefined, {before: [relativeImportTransformer(ts, parsed, input, sourceOutputs)]});
  await Promise.all(pending);
  const entryOutput = sourceOutputs.get(path.resolve(input.sourceRoot, input.entry));
  if (!entryOutput) throw new Error('The compiler did not emit the NativeScript entry module.');
  const entry = slash(path.relative(modules, entryOutput));
  await fs.mkdir(app, {recursive: true});
  await fs.writeFile(path.join(app, 'bundle.mjs'), 'import ' + JSON.stringify('./modules/' + entry) + ';\n');
  const dependencies = await copyNativeScriptDependencies(ts, input, parsed, app, emittedSources);
  await writeJSON(path.join(app, 'package.json'), {
    ...input.pkg, dependencies: {...input.pkg.dependencies, ...dependencies.directVersions,
      ...(sdkEngine.packageVersions?.['@nativescript/core'] ? {'@nativescript/core': sdkEngine.packageVersions['@nativescript/core']} : {})}, main: 'bundle.mjs', type: 'module', hanlinRuntime: 'hanlin-nativescript',
    hanlinNativeScript: {...input.pkg.hanlinNativeScript,
      runtimeVersion: sdkEngine.packageVersions?.['@nativescript/ios'] ?? sdkEngine.packageVersions?.['@nativescript/core'],
      plugins: {...input.pkg.hanlinNativeScript?.plugins, ...dependencies.nativePlugins}},
  });
  await copyResources(input, modules, undefined, stage);
  for (const tool of input.assistantTools) {
    const toolRoot = path.dirname(child(stage, tool.sourcePath));
    if (inside(app, toolRoot) || inside(toolRoot, app)) throw new Error('Assistant program must have a separate prepared folder.');
    await fs.cp(app, toolRoot, {recursive: true});
    const toolOutput = sourceOutputs.get(path.resolve(tool.sourceFile));
    if (!toolOutput) throw new Error('The compiler did not emit the dedicated NativeScript assistant module: ' + tool.id);
    const toolEntry = slash(path.relative(modules, toolOutput));
    await fs.writeFile(path.join(toolRoot, 'bundle.mjs'), assistantToolWrapper(tool, './modules/' + toolEntry, 'nativescript'));
  }
  // The native importer discovers widget sources at the package root. Keep
  // the original module resources as well for the foreground NativeScript app.
  if (input.widgetEngine === 'scriptwidget') await copyResources(input, stage);
  await writeJSON(path.join(stage, 'script.json'), {...input.script,
    entry: 'nativescript/app/bundle.mjs', runInApp: true, hanlinRuntime: 'hanlin-nativescript'});
  return emitted.diagnostics.map(item => normalizedDiagnostic(ts, item, input.sourceRoot));
}

async function buildExpo(input, parsed, stage, sdkEngine) {
  if (sdkEngine.hostContract) {
    for (const name of Object.keys(input.pkg.hanlinExpo?.plugins ?? {})) {
      if (!(name in sdkEngine.hostContract.plugins)) throw Object.assign(new Error(
        'The installed native host does not embed the declared plugin: ' + name), {
        miniAppCode: 'MINIAPP_NATIVE_PLUGIN_NOT_EMBEDDED', filename: path.join(input.sourceRoot, 'package.json'),
        remediation: 'Build the host with the original native dependency, then rebuild this project against that host SDK.'
      });
    }
  }
  const requireSDK = createRequire(path.join(parsed.toolingRoot, 'package.json'));
  const metro = requireSDK('metro');
  const {mergeConfig} = requireSDK('metro-config');
  // Preserve the complete original Expo configuration, including its matching
  // transformer and Babel preset. Missing dependencies inside that config are
  // real errors; they must not silently select another renderer's transformer.
  const configPath = path.join(parsed.toolingRoot, 'metro.config.cjs');
  const hasOriginalConfig = await fs.stat(configPath).then(info => info.isFile(), error => {
    if (error.code === 'ENOENT') return false;
    throw error;
  });
  const original = hasOriginalConfig ? requireSDK(configPath)
    : requireSDK('expo/metro-config').getDefaultConfig(parsed.toolingRoot);
  const originalPackages = new Set(Object.keys(sdkEngine.packageVersions ?? {}));
  const originalResolveRequest = original.resolver?.resolveRequest;
  const config = mergeConfig(original, {
    projectRoot: parsed.toolingRoot,
    watchFolders: [input.sourceRoot, parsed.toolingRoot, stage],
    maxWorkers: 1,
    resolver: {useWatchman: false,
      nodeModulesPaths: [path.join(input.sourceRoot, 'node_modules'), path.join(parsed.toolingRoot, 'node_modules')],
      resolveRequest(context, name, platform) {
        const fromSDK = inside(parsed.toolingRoot, context.originModulePath);
        if (fromSDK || originalPackages.has(packageName(name))) {
          const originModulePath = fromSDK ? context.originModulePath : path.join(parsed.toolingRoot, '__hanlin_authoring__.js');
          const nodeModulesPaths = [];
          for (let directory = path.dirname(originModulePath); inside(parsed.toolingRoot, directory); directory = path.dirname(directory)) {
            nodeModulesPaths.push(path.join(directory, 'node_modules'));
            if (directory === parsed.toolingRoot) break;
          }
          context = {...context, originModulePath, disableHierarchicalLookup: true, nodeModulesPaths};
        }
        return (originalResolveRequest ?? context.resolveRequest)(context, name, platform);
      }},
    watcher: {healthCheck: {enabled: false}},
    fileMapCacheDirectory: path.join(stage, '.metro-cache'),
    cacheStores: [],
    transformer: {unstable_allowRequireContext: true}
  });
  // This original Metro version uses its Node filesystem crawler with useWatchman=false.
  // maxWorkers=1 also keeps both compiler worker pools inside the existing Node process.
  config.resolver.unstable_enablePackageExports = true;
  await fs.mkdir(config.fileMapCacheDirectory, {recursive: true});
  const outputOwners = new Set();
  const bundle = async (entryFile, output) => {
    await fs.mkdir(output, {recursive: true});
    const result = await metro.runBuild(config, {
      entry: entryFile, platform: 'ios', dev: false, minify: false,
      sourceMap: true, sourceMapUrl: 'bundle.js.map', assets: true
    });
    if (typeof result?.code !== 'string' || !result.map) throw new Error('Original Metro produced no complete bundle and source map.');
    await fs.writeFile(path.join(output, 'bundle.js'), result.code);
    await fs.writeFile(path.join(output, 'bundle.js.map'), typeof result.map === 'string' ? result.map : JSON.stringify(result.map));
    if (result.assets?.length) {
      const pluginRoot = path.dirname(requireSDK.resolve('@react-native/community-cli-plugin/package.json'));
      const saveAssets = requireSDK(path.join(pluginRoot, 'dist/commands/bundle/saveAssets.js')).default;
      await saveAssets(result.assets, 'ios', output);
    }
    outputOwners.add(path.resolve(output, 'bundle.js'));
    outputOwners.add(path.resolve(output, 'bundle.js.map'));
  };
  await bundle(input.entryFile, stage);
  const wrappers = path.join(stage, '.assistant-tool-sources');
  for (const [index, tool] of input.assistantTools.entries()) {
    await fs.mkdir(wrappers, {recursive: true});
    const wrapper = path.join(wrappers, index + '.js');
    await fs.writeFile(wrapper, assistantToolWrapper(tool, slash(tool.sourceFile), 'expo'));
    await bundle(wrapper, path.dirname(child(stage, tool.sourcePath)));
  }
  await fs.rm(path.join(stage, '.metro-cache'), {recursive: true, force: true});
  await fs.rm(wrappers, {recursive: true, force: true});
  await copyResources(input, stage, undefined, stage, (relative, _bytes, target) => {
    if (outputOwners.has(target)) throw Object.assign(
      new Error('Resource ' + JSON.stringify(relative) + ' would overwrite an emitted runtime module: '
        + slash(path.relative(stage, target)) + '.'), {
        miniAppCode: 'MINIAPP_RESOURCE_OUTPUT_COLLISION', filename: path.join(input.sourceRoot, relative),
        remediation: 'Move this resource to a path that does not replace an emitted runtime module, then build again.'
      });
    return true;
  });
  await writeJSON(path.join(stage, 'script.json'), {...input.script, entry: 'bundle.js', runInApp: true, hanlinRuntime: 'hanlin-expo'});
  const contract = sdkEngine.hostContract;
  const dependencies = Object.fromEntries(Object.entries(input.pkg.dependencies ?? {}).map(([name, version]) =>
    [name, sdkEngine.packageVersions?.[name] ?? version]));
  const preparedContract = contract ? {...input.pkg.hanlinExpo,
    runtimeVersion: contract.runtimeVersion, bridgeVersion: contract.bridgeVersion,
    plugins: {...input.pkg.hanlinExpo?.plugins, ...contract.plugins},
    nativeApi: {...input.pkg.hanlinExpo?.nativeApi,
      contractVersion: contract.nativeApiContractVersion, abiIdentity: contract.nativeApiAbiIdentity}
  } : input.pkg.hanlinExpo;
  await writeJSON(path.join(stage, 'package.json'), {...input.pkg, dependencies,
    main: 'bundle.js', hanlinRuntime: 'hanlin-expo', ...(preparedContract ? {hanlinExpo: preparedContract} : {})});
  const preparedPackage = await json(path.join(stage, 'package.json'));
  for (const tool of input.assistantTools)
    await writeJSON(path.join(path.dirname(child(stage, tool.sourcePath)), 'package.json'), preparedPackage);
}

async function validateOriginalScriptWidgetManifest(input, sdk, ts) {
  if (input.engine !== 'scriptwidget') return {diagnostics: []};
  const names = await fs.readdir(input.sourceRoot);
  const ambiguous = names.find(name => name.toLowerCase() === 'widget.json' && name !== 'widget.json');
  if (ambiguous) return {diagnostics: [finding('SCRIPTWIDGET_INVALID_MANIFEST_NAME',
    'The original ScriptWidget manifest must be named exactly widget.json.', ambiguous)]};
  if (!names.includes('widget.json')) return {diagnostics: []};
  input.originalWidgetManifestText = await fs.readFile(path.join(input.sourceRoot, 'widget.json'), 'utf8');
  const descriptor = sdk.engines.scriptwidget;
  if (!descriptor.packageManifestSchemaPath || !descriptor.packageManifestValidatorPath)
    return {diagnostics: [finding('SCRIPTWIDGET_MANIFEST_SDK_MISSING',
      'This SDK does not contain the original ScriptWidget manifest authoring contract.', 'widget.json',
      'Stage the SDK from the current host build and validate again.')]};
  const schema = await json(child(sdk.sdkRoot, descriptor.packageManifestSchemaPath));
  const {validateScriptWidgetManifest} = await import(pathToFileURL(child(sdk.sdkRoot, descriptor.packageManifestValidatorPath)).href);
  const result = await validateScriptWidgetManifest({text: input.originalWidgetManifestText,
    entry: input.entry, compiler: ts, schema,
    exists: relative => fs.stat(child(input.sourceRoot, relative)).then(info => info.isFile(), () => false)});
  input.originalWidgetManifest = result.manifest;
  return {...result, schemaPath: descriptor.packageManifestSchemaPath, sources: schema['x-original-contract'].sources};
}

async function buildScriptWidget(input, parsed, stage) {
  // Keep original JSX/TSX for the installed original ScriptWidget compiler/runtime.
  for (const source of parsed.program.getSourceFiles()) {
    if (source.isDeclarationFile || !inside(input.sourceRoot, source.fileName) ||
      source.fileName.includes(path.sep + 'node_modules' + path.sep)) continue;
    const target = child(stage, path.relative(input.sourceRoot, source.fileName));
    await fs.mkdir(path.dirname(target), {recursive: true});
    await fs.copyFile(source.fileName, target);
  }
  await copyResources(input, stage);
  if (input.originalWidgetManifestText !== undefined) {
    // The installed original control runtime reads this exact root-level file.
    await fs.writeFile(path.join(stage, 'widget.json'), input.originalWidgetManifestText);
    const preview = input.originalWidgetManifest?.preview;
    if (preview && await fs.stat(child(input.sourceRoot, preview)).then(info => info.isFile(), () => false)) {
      const target = child(stage, preview);
      await fs.mkdir(path.dirname(target), {recursive: true});
      await fs.copyFile(child(input.sourceRoot, preview), target);
    }
  }
  await writeJSON(path.join(stage, 'script.json'), {...input.script, kind: 'widget',
    entry: input.entry, widgetEngine: 'scriptwidget', hanlinRuntime: 'scripting-jsc'});
  if (Object.keys(input.pkg).length) await writeJSON(path.join(stage, 'package.json'), input.pkg);
}

export async function runMiniAppOperation(request, {sdkRoot, compiler} = {}) {
  if (request.operation === 'sdk') return readMiniAppSDK(sdkRoot, request);
  if (request.operation === 'editor') return inspectMiniAppSource(request, {sdkRoot, compiler});
  if (!['validate', 'build'].includes(request.operation)) throw new Error('Unknown MiniApp authoring operation.');
  let input;
  let stage;
  let ownsStage = false;
  const report = {schemaVersion: 1, engine: request.engine ?? 'unknown', operation: request.operation,
    succeeded: false, diagnostics: []};
  try {
    input = await projectInput(request);
    report.engine = input.engine;
    report.sourceRoot = input.sourceRoot;
    report.diagnostics = input.assistantDiagnostics;
    if (report.diagnostics.some(item => item.category === 'error')) return report;
    const sdk = await readMiniAppSDK(sdkRoot, {engine: input.engine});
    const descriptor = sdk.selectedEngine;
    const ts = compiler ?? (descriptor.typescriptPath
      ? (await import(pathToFileURL(child(sdk.sdkRoot, descriptor.typescriptPath)).href)).default
      : (await import('typescript')).default);
    if (!ts?.createProgram) throw new Error('The original TypeScript compiler is unavailable in this SDK.');
    report.sdk = {packageVersions: descriptor.packageVersions ?? {},
      manifestSHA256: sdk.manifestSHA256, compilerVersion: ts.version};
    const originalManifest = await validateOriginalScriptWidgetManifest(input, sdk, ts);
    if (originalManifest.schemaPath) report.manifestValidation = {schemaPath: originalManifest.schemaPath, sources: originalManifest.sources};
    const parsed = await parseProject(ts, input, sdk.sdkRoot, descriptor);
    report.typecheck = {strict: parsed.options.strict === true, checkJs: parsed.options.checkJs === true, skipLibCheck: parsed.options.skipLibCheck === true,
      dependencyDeclarationsChecked: parsed.options.skipLibCheck !== true};
    const native = await validateNativePresentations(input, sdk, compiler);
    const assistantDiagnostics = [];
    const checker = parsed.program.getTypeChecker();
    for (const tool of input.assistantTools) {
      const source = parsed.program.getSourceFile(tool.sourceFile);
      const symbol = source && checker.getSymbolAtLocation(source);
      const exported = symbol ? checker.getExportsOfModule(symbol) : [];
      for (const action of tool.assistantTool.actions) {
        const name = action.exportedSymbol ?? action.id;
        const value = exported.find(item => item.name === name);
        if (!value || !checker.getTypeOfSymbolAtLocation(value, source).getCallSignatures().length)
          assistantDiagnostics.push(finding('MINIAPP_ASSISTANT_EXPORT_MISSING',
            'The dedicated assistant module must export a callable ' + name + '.', tool.source));
      }
    }
    report.diagnostics = [...originalManifest.diagnostics, ...parsed.diagnostics, ...native.diagnostics,
      ...assistantDiagnostics, ...validateWidgetHostActions(input), ...await packageConsistency(input)];
    if (report.diagnostics.some(item => item.category === 'error')) return report;
    if (request.operation === 'validate') { report.succeeded = true; return report; }
    stage = request.outputDirectory ? path.resolve(request.outputDirectory)
      : path.join(input.project, '.hanlin-build', randomUUID(), 'package');
    if (inside(stage, input.sourceRoot) || stage === input.sourceRoot) throw new Error('Build output must not contain the source project.');
    // Never reuse stale output or overwrite another build.
    await fs.mkdir(path.dirname(stage), {recursive: true});
    await fs.mkdir(stage, {recursive: false});
    ownsStage = true;
    const {hashes: sourceHashes, destination: retainedSourceDirectory} = await retainSources(input, stage, parsed, native.programs);
    const authoringPath = path.join(stage, 'hanlin.authoring.json');
    const validationPath = path.join(stage, 'hanlin.validation.json');
    if (input.engine === 'nativescript')
      report.diagnostics.push(...await buildNativeScript(ts, input, parsed, stage, descriptor));
    else if (input.engine === 'expo') await buildExpo(input, parsed, stage, descriptor);
    else await buildScriptWidget(input, parsed, stage);
    await copyNativePresentationSources(input, native.programs, stage, native.sourceFiles,
      [retainedSourceDirectory, authoringPath, validationPath]);
    if (report.diagnostics.some(item => item.category === 'error')) return report;
    await writeJSON(authoringPath, {
      schemaVersion: 1, engine: input.engine, entry: input.entry,
      tsconfig: input.author.tsconfig ?? 'tsconfig.json', sourceRoot: 'source',
      sourceHashes, compiledHashes: await fileHashes(stage, new Set(['source'])), sdk: report.sdk
    });
    // A failed receipt write must retain the failure result and owned-stage cleanup.
    await writeJSON(validationPath, {...report, succeeded: true,
      sourceRoot: 'source', preparedPackagePath: undefined});
    report.preparedPackagePath = stage;
    report.succeeded = true;
    return report;
  } catch (error) {
    const file = error.filename ?? error.loc?.filename;
    const diagnostic = finding(error.miniAppCode ?? 'MINIAPP_AUTHORING_FAILED', error.message,
      file && input ? slash(path.relative(input.sourceRoot, file)) : file,
      error.remediation ?? 'Read get_miniapp_sdk for this installed host, repair the source/configuration, then validate again.');
    const line = error.lineNumber ?? error.loc?.line;
    const column = error.column ?? error.loc?.column;
    if (Number.isInteger(line)) diagnostic.line = line;
    if (Number.isInteger(column)) diagnostic.column = column + 1;
    report.diagnostics.push(diagnostic);
    return report;
  } finally {
    if (ownsStage && !report.succeeded) await fs.rm(stage, {recursive: true, force: true});
  }
}



/** Visual edits are bounded proposals from the original TypeScript program.
 * No source is executed or written; Studio retains the existing save/build path. */
async function inspectVisualMiniApp({ts, service, file, source, position, version, input, sdk, parsed,
  runtimeKind, appleTypesSHA256, edit, includeVisualBindings = false, bindingEdit, bindingFile, validateBindingProposal,
  includeVisualPropertyInsertion = false, propertyInsertionEdit,
  includeVisualComposition = false, compositionComponentID, compositionEdit, compositionContext,
  includeVisualStructure = false, structureEdit, structureContext,
  includeVisualStructuredValues = false, structuredValuesEdit}) {
  const visual = {schemaVersion: 1, engine: input.engine, sourceSHA256: sha256(source),
    status: 'unsupported', properties: [], unsupportedProperties: []};
  const targets = new Map();
  const unsupported = (code, reason) => {
    visual.reasonCode = code; visual.reason = reason;
  };
  const literal = (node, sourceFile, jsxQuoted = false) => {
    if (!node) return {literalKind: 'boolean', value: true};
    if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) {
      let value = node.text;
      if (jsxQuoted) {
        // Let the actual TypeScript JSX transform decode entities/attribute
        // whitespace. Do not maintain another JSX string parser.
        const emitted = ts.transpileModule('const value = <HanlinLiteral value=' + node.getText(sourceFile) + '/>;',
          {fileName: 'literal.tsx', compilerOptions: {jsx: ts.JsxEmit.React, target: ts.ScriptTarget.ES2022}}).outputText;
        const tree = ts.createSourceFile('literal.js', emitted, ts.ScriptTarget.ES2022, true, ts.ScriptKind.JS);
        let decoded;
        const visit = item => {
          if (ts.isPropertyAssignment(item) && item.name.getText(tree) === 'value' && ts.isStringLiteral(item.initializer))
            decoded = item.initializer.text;
          ts.forEachChild(item, visit);
        };
        visit(tree);
        if (decoded === undefined) return null;
        value = decoded;
      }
      return {literalKind: 'string', value};
    }
    if (ts.isNumericLiteral(node)) {
      const value = Number(node.text);
      return Number.isFinite(value) ? {literalKind: 'number', value} : null;
    }
    if (ts.isPrefixUnaryExpression(node) && node.operator === ts.SyntaxKind.MinusToken && ts.isNumericLiteral(node.operand)) {
      const value = -Number(node.operand.text);
      return Number.isFinite(value) ? {literalKind: 'number', value} : null;
    }
    if (node.kind === ts.SyntaxKind.TrueKeyword || node.kind === ts.SyntaxKind.FalseKeyword)
      return {literalKind: 'boolean', value: node.kind === ts.SyntaxKind.TrueKeyword};
    return null;
  };
  const primitiveType = type => {
    const kinds = new Set(), broad = new Set(), choices = [];
    for (const part of type.isUnion() ? type.types : [type]) {
      if (part.flags & (ts.TypeFlags.Undefined | ts.TypeFlags.Null)) continue;
      if (part.flags & ts.TypeFlags.StringLiteral) { kinds.add('string'); choices.push(part.value); }
      else if (part.flags & ts.TypeFlags.NumberLiteral) { kinds.add('number'); choices.push(part.value); }
      else if (part.flags & ts.TypeFlags.BooleanLiteral) { kinds.add('boolean'); choices.push(part.intrinsicName === 'true'); }
      else if (part.flags & ts.TypeFlags.String) { kinds.add('string'); broad.add('string'); }
      else if (part.flags & ts.TypeFlags.Number) { kinds.add('number'); broad.add('number'); }
      else if (part.flags & ts.TypeFlags.Boolean) { kinds.add('boolean'); broad.add('boolean'); }
      else return null;
    }
    return kinds.size ? {kinds, broad, choices: [...new Set(choices)]} : null;
  };
  const program = service.getProgram();
  const sourceFile = program?.getSourceFile(file);
  const checker = program?.getTypeChecker();
  const provenance = async originalSymbol => {
    let symbol = originalSymbol;
    if (symbol?.flags & ts.SymbolFlags.Alias) symbol = checker.getAliasedSymbol(symbol);
    for (const declaration of symbol?.getDeclarations() ?? []) {
      const declarationSource = declaration.getSourceFile();
      let actual;
      try { actual = await fs.realpath(declarationSource.fileName); } catch { continue; }
      if (!inside(parsed.toolingRoot, actual)) continue;
      const relative = slash(path.relative(parsed.toolingRoot, actual));
      const parts = relative.split('/');
      const moduleIndex = parts.lastIndexOf('node_modules');
      if (moduleIndex < 0 || !parts[moduleIndex + 1]) continue;
      const packageLength = parts[moduleIndex + 1].startsWith('@') ? 2 : 1;
      const name = parts.slice(moduleIndex + 1, moduleIndex + 1 + packageLength).join('/');
      const packageRoot = path.join(parsed.toolingRoot, ...parts.slice(0, moduleIndex + 1 + packageLength));
      const pkg = await optionalJSON(path.join(packageRoot, 'package.json'));
      const versions = sdk.selectedEngine.packageVersions;
      if (!pkg || pkg.name !== name || !Object.hasOwn(pkg, 'version')
        || typeof pkg.version !== 'string' || !pkg.version.length || pkg.version !== pkg.version.trim()
        || !Object.hasOwn(sdk.selectedEngine, 'packageVersions') || !versions
        || typeof versions !== 'object' || Array.isArray(versions)
        || !Object.hasOwn(versions, name) || versions[name] !== pkg.version) continue;
      const bytes = await fs.readFile(actual);
      // A symbol from one declaration revision cannot authenticate another.
      if (bytes.toString('utf8').replace(/^\uFEFF/, '') !== declarationSource.text.replace(/^\uFEFF/, '')) continue;
      return {packageName: name, packageVersion: pkg.version,
        declarationFile: slash(path.relative(sdk.sdkRoot, actual)), sha256: sha256(bytes)};
    }
    return null;
  };
  const isWritable = symbol => !(symbol.getDeclarations() ?? []).some(declaration =>
      (ts.getCombinedModifierFlags(declaration) & (ts.ModifierFlags.Readonly | ts.ModifierFlags.Private | ts.ModifierFlags.Protected)) !== 0
      || (ts.isGetAccessorDeclaration(declaration) && !(symbol.getDeclarations() ?? []).some(ts.isSetAccessorDeclaration)));
  const bindings = includeVisualBindings || bindingEdit !== undefined ? createMiniAppVisualBindings({
    ts, checker, sourceFile, source, file: bindingFile, version, engine: input.engine, compilerVersion: ts.version,
    manifestSHA256: sdk.manifestSHA256, appleTypesSHA256, visual, provenance, isWritable,
    validateProposal: validateBindingProposal
  }) : undefined;
  const propertyInsertion = includeVisualPropertyInsertion || propertyInsertionEdit !== undefined
    ? createMiniAppVisualPropertyInsertion({
      ts, checker, sourceFile, source, file: bindingFile, version, engine: input.engine, compilerVersion: ts.version,
      manifestSHA256: sdk.manifestSHA256, appleTypesSHA256, visual, provenance, isWritable,
      primitiveType, validateProposal: validateBindingProposal
    }) : undefined;
  const composition = includeVisualComposition || compositionEdit !== undefined || compositionComponentID !== undefined
    ? createMiniAppVisualComposition({
      ts, checker, sourceFile, source, file: bindingFile, absoluteFile: file, version, engine: input.engine,
      compilerVersion: ts.version, manifestSHA256: sdk.manifestSHA256, appleTypesSHA256,
      visual, provenance, isWritable, primitiveType, originalPackages: parsed.originalPackages,
      ...compositionContext, validateProposal: validateBindingProposal,
      componentID: compositionEdit?.componentID ?? compositionComponentID
    }) : undefined;
  const structure = includeVisualStructure || structureEdit !== undefined ? createMiniAppVisualStructure({
    ts, checker, sourceFile, source, file: bindingFile, version, engine: input.engine,
    compilerVersion: ts.version, manifestSHA256: sdk.manifestSHA256, appleTypesSHA256,
    visual, provenance, isWritable, ...structureContext, validateProposal: validateBindingProposal
  }) : undefined;
  const structuredValues = includeVisualStructuredValues || structuredValuesEdit !== undefined
    ? (input.engine === 'nativescript' ? createMiniAppVisualNativeValues : createMiniAppVisualStructuredValues)({
      ts, checker, sourceFile, source, file: bindingFile, version, engine: input.engine,
      compilerVersion: ts.version, manifestSHA256: sdk.manifestSHA256, appleTypesSHA256,
      visual, provenance, isWritable, primitiveType, validateProposal: validateBindingProposal
    }) : undefined;
  // Native values add their own response fields; retain the original structured
  // request's explicit unsupported result for existing NativeScript consumers.
  const originalStructuredValues = input.engine === 'nativescript' && structuredValues
    ? createMiniAppVisualStructuredValues({
      ts, checker, sourceFile, source, file: bindingFile, version, engine: input.engine,
      compilerVersion: ts.version, manifestSHA256: sdk.manifestSHA256, appleTypesSHA256,
      visual, provenance, isWritable, primitiveType, validateProposal: validateBindingProposal
    }) : undefined;
  const append = async ({name, symbol, valueNode, spanNode, implicit = false, jsx = false, quoted = false, type}) => {
    await bindings?.append({name, symbol, type, valueNode, spanNode, implicit, jsx});
    if (!jsx) await structuredValues?.append?.({name, symbol, type, valueNode, spanNode, jsx});
    const reject = (reasonCode, reason) => visual.unsupportedProperties.push({name, reasonCode, reason});
    const value = literal(valueNode, sourceFile, quoted);
    if (!value) { reject('DYNAMIC_EXPRESSION', 'Only an existing string, finite number or boolean literal can be edited.'); return; }
    if (!symbol || !type) { reject('UNRESOLVED_PROPERTY', 'The original compiler did not resolve this property.'); return; }
    const shape = primitiveType(type);
    if (!shape || !shape.kinds.has(value.literalKind)) {
      reject('UNSUPPORTED_PROPERTY_TYPE', 'The original property type is not a compatible primitive or literal enum.'); return;
    }
    if (!jsx && !isWritable(symbol)) {
      reject('READ_ONLY_PROPERTY', 'The original declaration does not expose a writable public property.'); return;
    }
    const origin = await provenance(symbol);
    if (!origin) { reject('UNVERIFIED_DECLARATION', 'The property declaration is not from this engine’s original SDK.'); return; }
    const start = implicit ? spanNode.end : spanNode.getStart(sourceFile);
    const length = implicit ? 0 : spanNode.end - start;
    const expectedText = source.slice(start, start + length);
    const id = sha256(JSON.stringify([visual.sourceSHA256, visual.selection.kind, name, start, length,
      origin, visual.selection.provenance]));
    const property = {id, name, type: checker.typeToString(type), documentation: ts.displayPartsToString(symbol.getDocumentationComment(checker)),
      ...value, start, length, expectedText, provenance: origin,
      ...(!shape.broad.has(value.literalKind) ? {choices: shape.choices.filter(choice => typeof choice === value.literalKind)} : {})};
    visual.properties.push(property);
    targets.set(id, {property, shape, jsx, implicit});
  };
  try {
    if (runtimeKind !== undefined || !['expo', 'nativescript'].includes(input.engine)) {
      unsupported('UNSUPPORTED_ENGINE', 'Literal-property inspection supports Expo JSX and NativeScript property assignments.');
    } else if (!Number.isSafeInteger(version) || version < 0) {
      unsupported('INVALID_VERSION', 'A nonnegative source revision is required.');
    } else if (!sourceFile || !checker) {
      unsupported('PROGRAM_UNAVAILABLE', 'The original TypeScript program is unavailable.');
    } else {
      let selected;
      const visit = node => {
        if (position < node.getStart(sourceFile) || position > node.end) return;
        if (input.engine === 'expo' && (ts.isJsxElement(node) || ts.isJsxSelfClosingElement(node))) selected = node;
        if (input.engine === 'nativescript' && ts.isBinaryExpression(node)
          && node.operatorToken.kind === ts.SyntaxKind.EqualsToken && ts.isPropertyAccessExpression(node.left)) selected = node;
        ts.forEachChild(node, visit);
      };
      visit(sourceFile);
      if (!selected) {
        unsupported('NO_SUPPORTED_SELECTION', 'Place the caret in an Expo JSX element or a NativeScript property assignment.');
      } else if (input.engine === 'expo') {
        const opening = ts.isJsxElement(selected) ? selected.openingElement : selected;
        const origin = await provenance(checker.getSymbolAtLocation(opening.tagName));
        if (!origin) {
          unsupported('UNVERIFIED_COMPONENT', 'The component declaration is not from this engine’s original SDK.');
        } else if (opening.attributes.properties.some(ts.isJsxSpreadAttribute)) {
          unsupported('JSX_SPREAD', 'An element with spread attributes is not eligible for literal-property editing.');
        } else {
          visual.selection = {kind: 'expo-jsx', name: opening.tagName.getText(sourceFile),
            start: selected.getStart(sourceFile), length: selected.end - selected.getStart(sourceFile), provenance: origin};
          const propsType = checker.getContextualType(opening.attributes);
          const counts = new Map();
          for (const attr of opening.attributes.properties) counts.set(attr.name.getText(sourceFile), (counts.get(attr.name.getText(sourceFile)) ?? 0) + 1);
          await propertyInsertion?.collect({opening, propsType, counts});
          await composition?.collect({selected, opening, propsType, counts});
          await structure?.collect({selected, opening, propsType, counts});
          await structuredValues?.collect({opening, propsType, counts});
          for (const attr of opening.attributes.properties) {
            const name = attr.name.getText(sourceFile);
            if (counts.get(name) > 1) {
              visual.unsupportedProperties.push({name, reasonCode: 'DUPLICATE_ATTRIBUTE', reason: 'Duplicate attributes do not identify one effective value.'}); continue;
            }
            const symbol = propsType?.getProperty(name);
            const type = symbol ? checker.getTypeOfSymbolAtLocation(symbol, attr) : undefined;
            const valueNode = attr.initializer && ts.isJsxExpression(attr.initializer)
              ? attr.initializer.expression : attr.initializer;
            if (attr.initializer && !valueNode) {
              visual.unsupportedProperties.push({name, reasonCode: 'DYNAMIC_EXPRESSION', reason: 'An empty JSX expression has no literal value.'}); continue;
            }
            await append({name, symbol, type, valueNode, spanNode: attr.initializer ?? attr.name,
              implicit: !attr.initializer, jsx: true, quoted: !!attr.initializer && ts.isStringLiteral(attr.initializer)});
          }
        }
      } else {
        const receiver = checker.getTypeAtLocation(selected.left.expression);
        const origin = await provenance(receiver.getSymbol() ?? receiver.aliasSymbol);
        if (!origin) {
          unsupported('UNVERIFIED_COMPONENT', 'The receiver declaration is not from this engine’s original SDK.');
        } else {
          visual.selection = {kind: 'nativescript-property', name: checker.typeToString(receiver),
            start: selected.getStart(sourceFile), length: selected.end - selected.getStart(sourceFile), provenance: origin};
          const symbol = checker.getSymbolAtLocation(selected.left.name);
          await append({name: selected.left.name.text, symbol,
            type: symbol ? checker.getTypeOfSymbolAtLocation(symbol, selected.left) : undefined,
            valueNode: selected.right, spanNode: selected.right});
        }
      }
      if (visual.properties.length) visual.status = 'supported';
      else if (!visual.reasonCode) unsupported('NO_EDITABLE_PROPERTIES', 'This selection has no supported literal properties.');
    }
  } catch (error) {
    visual.properties = []; targets.clear();
    unsupported('INSPECTION_FAILED', 'The original compiler could not authenticate this selection: ' + error.message);
  }
  const bindingResult = await bindings?.finish(bindingEdit);
  const insertionResult = await propertyInsertion?.finish(propertyInsertionEdit);
  const compositionResult = await composition?.finish(compositionEdit);
  const structureResult = await structure?.finish(structureEdit);
  const originalStructuredValuesResult = await originalStructuredValues?.finish(structuredValuesEdit);
  const structuredValuesResult = await structuredValues?.finish(structuredValuesEdit);
  if (bindingEdit !== undefined || propertyInsertionEdit !== undefined || compositionEdit !== undefined
    || structureEdit !== undefined || structuredValuesEdit !== undefined || edit === undefined)
    return {visual, ...bindingResult, ...insertionResult, ...compositionResult, ...structureResult,
      ...originalStructuredValuesResult, ...structuredValuesResult};
  const rejected = (code, message) => ({visual, visualEdit: {schemaVersion: 1, status: 'rejected', code, message}});
  const fields = new Set(['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256', 'appleTypesSHA256', 'propertyID', 'literalKind', 'value']);
  if (!edit || typeof edit !== 'object' || Array.isArray(edit) || Object.keys(edit).some(key => !fields.has(key))
    || edit.schemaVersion !== 1 || !Object.hasOwn(edit, 'value'))
    return rejected('MINIAPP_VISUAL_INVALID_EDIT', 'The visual edit request is not supported.');
  if (edit.version !== version || edit.sourceSHA256 !== visual.sourceSHA256)
    return rejected('MINIAPP_VISUAL_STALE_SOURCE', 'The source changed after the property was inspected.');
  if (edit.manifestSHA256 !== sdk.manifestSHA256 || edit.appleTypesSHA256 !== appleTypesSHA256)
    return rejected('MINIAPP_VISUAL_STALE_SDK', 'The original SDK changed after the property was inspected.');
  const target = targets.get(edit.propertyID);
  if (visual.status !== 'supported' || !target)
    return rejected('MINIAPP_VISUAL_UNSUPPORTED_TARGET', 'The original compiler no longer identifies that editable property.');
  const {property, shape, jsx, implicit} = target;
  if (edit.literalKind !== property.literalKind || typeof edit.value !== property.literalKind
    || (property.literalKind === 'number' && !Number.isFinite(edit.value))
    || (!shape.broad.has(property.literalKind) && !shape.choices.some(value => value === edit.value)))
    return rejected('MINIAPP_VISUAL_INVALID_VALUE', 'The value does not satisfy the original property type.');
  const expression = property.literalKind === 'string' ? ts.factory.createStringLiteral(edit.value)
    : property.literalKind === 'boolean' ? edit.value ? ts.factory.createTrue() : ts.factory.createFalse()
    : edit.value < 0 ? ts.factory.createPrefixUnaryExpression(ts.SyntaxKind.MinusToken, ts.factory.createNumericLiteral(-edit.value))
    : ts.factory.createNumericLiteral(edit.value);
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  const replacement = (implicit ? '=' : '') + printer.printNode(jsx ? ts.EmitHint.Unspecified : ts.EmitHint.Expression,
    jsx ? ts.factory.createJsxExpression(undefined, expression) : expression, sourceFile);
  const proposed = source.slice(0, property.start) + replacement + source.slice(property.start + property.length);
  return {visual, visualEdit: {schemaVersion: 1, status: 'proposed', source: proposed, sourceSHA256: sha256(proposed),
    start: property.start, length: property.length, expectedText: property.expectedText, replacement}};
}


/** The editor and builds share the same original TypeScript SDK resolution. */
export async function inspectMiniAppSource(request, {sdkRoot, compiler} = {}) {
  if (request.includeVisualStructuredValues !== undefined && typeof request.includeVisualStructuredValues !== 'boolean')
    throw new Error('A structured values request must be a boolean.');
  if (request.includeVisualStructure !== undefined && typeof request.includeVisualStructure !== 'boolean')
    throw new Error('A visual structure request must be a boolean.');
  const wantsStructure = request.includeVisualStructure === true || request.visualStructureEdit !== undefined;
  if (request.includeVisualComposition !== undefined && typeof request.includeVisualComposition !== 'boolean')
    throw new Error('A visual composition request must be a boolean.');
  if (request.compositionComponentID !== undefined && (typeof request.compositionComponentID !== 'string'
    || !/^[a-f0-9]{64}$/.test(request.compositionComponentID)))
    throw new Error('An original component identity is required.');
  if (request.compositionComponentID !== undefined && request.visualCompositionEdit !== undefined
    && request.compositionComponentID !== request.visualCompositionEdit?.componentID)
    throw new Error('Choose one original component for each composition request.');
  const wantsComposition = request.includeVisualComposition === true
    || request.compositionComponentID !== undefined || request.visualCompositionEdit !== undefined;
  if (request.includeVisualPropertyInsertion !== undefined && typeof request.includeVisualPropertyInsertion !== 'boolean')
    throw new Error('A property insertion request must be a boolean.');
  if (request.includeVisualBindings !== undefined && typeof request.includeVisualBindings !== 'boolean')
    throw new Error('A visual bindings request must be a boolean.');
  if ([request.visualEdit, request.visualBindingEdit, request.visualPropertyInsertionEdit, request.visualCompositionEdit,
       request.visualStructureEdit, request.visualStructuredValuesEdit]
      .filter(value => value !== undefined).length > 1)
    throw new Error('Choose one visual edit for each source transaction.');
  if (request.includeComponentOutline !== undefined && typeof request.includeComponentOutline !== 'boolean')
    throw new Error('A component outline request must be a boolean.');
  const runtimeKind = request.runtimeKind;
  if (runtimeKind !== undefined && !['node', 'typeScript', 'javaScriptCore'].includes(runtimeKind))
    throw new Error('This original editor inspects JavaScript or TypeScript runtimes.');
  const runtimeRoot = runtimeKind === undefined ? undefined : await fs.realpath(path.resolve(String(request.projectRoot)));
  const input = runtimeRoot ? {
    project: runtimeRoot, sourceRoot: runtimeRoot, engine: 'nativescript',
    entryFile: child(runtimeRoot, request.file), author: {}, assistantTools: []
  } : await projectInput(request);
  const file = child(input.sourceRoot, request.file);
  const actual = await fs.realpath(file);
  if (!inside(input.sourceRoot, actual)) throw new Error('Editor file resolves outside its project.');
  if (typeof request.source !== 'string' || !Number.isSafeInteger(request.position) ||
      request.position < 0 || request.position > request.source.length) {
    throw new Error('Editor source and a valid UTF-16 cursor position are required.');
  }
  const sdk = await readMiniAppSDK(sdkRoot, {engine: input.engine});
  const descriptor = sdk.selectedEngine;
  const ts = compiler ?? (descriptor.typescriptPath
    ? (await import(pathToFileURL(child(sdk.sdkRoot, descriptor.typescriptPath)).href)).default
    : (await import('typescript')).default);
  if (!ts?.createLanguageService) throw new Error('The original TypeScript language service is unavailable.');
  const runtimeConfig = runtimeKind === undefined ? undefined : {
    compilerOptions: {strict: true, allowJs: true, checkJs: true, target: 'ES2022',
      lib: ['ES2022'], types: runtimeKind === 'javaScriptCore' ? [] : ['node']},
    files: [request.file]
  };
  const parsed = await parseProject(ts, input, sdk.sdkRoot,
    runtimeKind === undefined ? descriptor : {...descriptor, tsconfigPath: undefined},
    runtimeConfig, runtimeKind === undefined, false);
  const publicName = input.engine === 'expo' ? '@hanlin/expo-ui' : '@hanlin/host-services';
  const publicModule = runtimeKind === undefined
    ? parsed.compilerHost.resolveModuleNames([publicName], file)[0]?.resolvedFileName : undefined;
  const appleModule = publicModule
    ? parsed.compilerHost.resolveModuleNames(['./apple-services'], publicModule)[0]?.resolvedFileName : undefined;
  const overlays = appleTypeOverlays({root: input.sourceRoot, declarations: request.appleDeclarations,
    ...(appleModule ? {appleModule} : {}), synchronousGlobal: runtimeKind === 'javaScriptCore'});
  const virtualTypes = new Map(overlays.map(value => [path.resolve(value.file), value]));
  const sameFile = name => path.resolve(name) === path.resolve(file);
  // Only an explicit visual proposal temporarily changes this existing
  // language-service snapshot. The source is restored in the same transaction.
  let editorSource = request.source, proposalGeneration = 0;
  const host = {
    ...parsed.compilerHost,
    fileExists: name => virtualTypes.has(path.resolve(name)) || parsed.compilerHost.fileExists(name),
    readFile: name => virtualTypes.get(path.resolve(name))?.text ?? parsed.compilerHost.readFile(name),
    getCompilationSettings: () => parsed.options,
    getScriptFileNames: () => [...new Set([...parsed.program.getRootFileNames(), file, ...overlays.map(value => value.file),
      ...(wantsComposition && input.engine === 'expo' && runtimeKind === undefined && publicModule ? [publicModule] : [])])],
    getScriptVersion: name => sameFile(name)
      ? String(request.version ?? 0) + (proposalGeneration ? ':binding-' + proposalGeneration : '')
      : virtualTypes.get(path.resolve(name))?.version ?? '0',
    getScriptSnapshot: name => {
      const text = sameFile(name) ? editorSource
        : virtualTypes.get(path.resolve(name))?.text ?? parsed.compilerHost.readFile(name);
      return text === undefined ? undefined : ts.ScriptSnapshot.fromString(text);
    },
    getCurrentDirectory: () => input.sourceRoot,
    getDefaultLibFileName: options => ts.getDefaultLibFilePath(options),
    readDirectory: ts.sys.readDirectory,
    useCaseSensitiveFileNames: () => ts.sys.useCaseSensitiveFileNames
  };
  const service = ts.createLanguageService(host);
  // Explicit editor consumers share this service; even a failed import or
  // proposal inspection restores the original source snapshot in finally.
  const withSourceSnapshot = async (proposed, operation) => {
    const previous = editorSource;
    editorSource = proposed; proposalGeneration += 1;
    try {
      const program = service.getProgram();
      if (!program) throw new Error('The original TypeScript program is unavailable.');
      return await operation({program, checker: program.getTypeChecker(), sourceFile: program.getSourceFile(file)});
    } finally {
      editorSource = previous; proposalGeneration += 1;
    }
  };
  const validateBindingProposal = async (proposed, edit) => {
    const diagnostics = () => {
      const program = service.getProgram();
      if (!program) throw new Error('The original TypeScript program is unavailable.');
      return [...program.getSyntacticDiagnostics(), ...program.getSemanticDiagnostics()];
    };
    const before = diagnostics();
    return withSourceSnapshot(proposed, () => {
      const added = bindingDiagnosticDelta(ts, before, diagnostics(), file, edit);
      return {accepted: added.length === 0,
        message: added.slice(0, 3).map(value => ts.flattenDiagnosticMessageText(value.messageText, '\n')).join('; ')};
    });
  };
  // An explicit structure consumer and the navigation response share one
  // original outline snapshot for this request. Ordinary inspection does not
  // traverse it, and proposed-source inspections never reuse this snapshot.
  let outlineSnapshot;
  const loadOutline = () => outlineSnapshot ??= inspectMiniAppComponentOutline({
    ts, sourceFile: service.getProgram()?.getSourceFile(file),
    source: request.source, file: request.file, version: request.version ?? 0,
    engine: input.engine, runtimeKind,
    inspect: position => inspectVisualMiniApp({
      ts, service, file, source: request.source, position,
      version: request.version ?? 0, input, sdk, parsed, runtimeKind,
      appleTypesSHA256: overlays[0].version
    })
  });
  try {
    const completions = service.getCompletionsAtPosition(file, request.position,
      {includeCompletionsForModuleExports: false, includeCompletionsWithInsertText: true});
    const requested = request.completionName && completions?.entries.find(entry => entry.name === request.completionName);
    const details = requested ? service.getCompletionEntryDetails(file, request.position,
      requested.name, {}, requested.source, {}, requested.data) : undefined;
    const info = service.getQuickInfoAtPosition(file, Math.max(0, request.position - 1));
    const signatures = service.getSignatureHelpItems(file, request.position, undefined);
    const signature = signatures?.items[signatures.selectedItemIndex];
    const display = parts => ts.displayPartsToString(parts ?? []);
    const signatureText = signature ? display(signature.prefixDisplayParts) +
      signature.parameters.map(parameter => display(parameter.displayParts)).join(display(signature.separatorDisplayParts)) +
      display(signature.suffixDisplayParts) : '';
    const documentation = details?.documentation ?? signature?.documentation ?? info?.documentation;
    const visualResult = await inspectVisualMiniApp({ts, service, file, source: request.source,
      position: request.position, version: request.version ?? 0, input, sdk, parsed, runtimeKind,
      appleTypesSHA256: overlays[0].version, edit: request.visualEdit,
      includeVisualBindings: request.includeVisualBindings === true, bindingEdit: request.visualBindingEdit,
      bindingFile: request.file, validateBindingProposal,
      includeVisualPropertyInsertion: request.includeVisualPropertyInsertion === true,
      propertyInsertionEdit: request.visualPropertyInsertionEdit,
      includeVisualComposition: request.includeVisualComposition === true,
      compositionComponentID: request.compositionComponentID, compositionEdit: request.visualCompositionEdit,
      includeVisualStructure: request.includeVisualStructure === true, structureEdit: request.visualStructureEdit,
      includeVisualStructuredValues: request.includeVisualStructuredValues === true,
      structuredValuesEdit: request.visualStructuredValuesEdit,
      structureContext: wantsStructure ? {inspectOutline: loadOutline, withSourceSnapshot,
        inspectCandidate: position => inspectVisualMiniApp({ts, service, file, source: editorSource,
          position, version: request.version ?? 0, input, sdk, parsed, runtimeKind, appleTypesSHA256: overlays[0].version})
      } : undefined,
      compositionContext: wantsComposition ? {publicModule, withSourceSnapshot,
        serviceHost: {...host, getProgram: () => service.getProgram()},
        inspectCandidate: position => inspectVisualMiniApp({ts, service, file, source: editorSource,
          position, version: request.version ?? 0, input, sdk, parsed, runtimeKind, appleTypesSHA256: overlays[0].version})
      } : undefined});
    const componentOutline = request.includeComponentOutline === true ? await loadOutline() : undefined;
    return {
      ...visualResult,
      ...(componentOutline ? {componentOutline} : {}),
      schemaVersion: 1, version: request.version ?? 0, file: request.file,
      compilerVersion: ts.version, manifestSHA256: sdk.manifestSHA256,
      appleTypesSHA256: overlays[0].version,
      completions: (completions?.entries ?? []).map(entry => ({
        name: entry.name, kind: entry.kind, sortText: entry.sortText, insertText: entry.isSnippet ? entry.name : (entry.insertText ?? entry.name),
        ...(entry.replacementSpan ? {replacementStart: entry.replacementSpan.start, replacementLength: entry.replacementSpan.length} : {})
      })),
      display: display(details?.displayParts ?? info?.displayParts),
      documentation: display(documentation),
      signature: signatureText,
      argumentIndex: signatures?.argumentIndex ?? null,
      diagnostics: deduplicate([...service.getSyntacticDiagnostics(file), ...service.getSemanticDiagnostics(file)]
        .map(diagnostic => normalizedDiagnostic(ts, diagnostic, input.sourceRoot))),
      documentationURL: runtimeKind !== undefined ? 'https://www.typescriptlang.org/docs/'
        : input.engine === 'expo' ? 'https://docs.expo.dev/'
        : input.engine === 'nativescript' ? 'https://docs.nativescript.org/' : 'https://scriptwidget.app/'
    };
  } finally {
    service.dispose();
  }
}
