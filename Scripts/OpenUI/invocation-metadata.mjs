// Maintained, narrowly scoped amendment of the pinned ORIGINAL OpenUI modules.
// Applied in memory by the single existing esbuild pipeline. Never patch an
// installed dependency, copy its QueryManager, or silently accept source drift.
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const lockSHA256 = 'be4f037a6b2030605906d348606b18687d65034c0bae43c51e2022800397e3d9';
export const upstreamModules = Object.freeze({
  '@openuidev/lang-core': Object.freeze({ version: '1.1.1',
    sha256: '94540fddf2d5ad8b71dcb6d7f265a96032c823ed118110506ea9d7144cd421d1',
    sources: Object.freeze({ '../src/runtime/queryManager.ts': 'd05df239d5559a3e55db8b217f663bc349646b7765c158ece987a0af63201e45' }) }),
  '@openuidev/react-lang': Object.freeze({ version: '1.1.1',
    sha256: '1f4ef65cc887d1367bfa8b910a4566385e85b811ab7061d7a3c519bddedf4f0f',
    sources: Object.freeze({ '../src/Renderer.tsx': '0a73804f287844562a11f50db9d9671763fef86fa2b017d3487376c63db2e90c',
      '../src/hooks/useOpenUIState.ts': '5a7a1d635a1bb4e4b60b4ab79d7d8893af7f3c635a768ffc740d42b02278e662' }) }),
});
const sha256 = value => createHash('sha256').update(value).digest('hex');

function replaceOnce(source, before, after) {
  const index = source.indexOf(before);
  if (index < 0 || source.indexOf(before, index + before.length) >= 0) {
    throw new Error(`OpenUI invocation amendment anchor changed: ${before}`);
  }
  return source.slice(0, index) + after + source.slice(index + before.length);
}

export function amendOpenUIModule(name, source) {
  const expected = upstreamModules[name];
  if (!expected || sha256(source) !== expected.sha256) throw new Error(`Unrecognized original OpenUI module: ${name}`);
  if (name === '@openuidev/lang-core') {
    source = replaceOnce(source, 'async function executeFetch(cacheKey, statementId) {',
      'async function executeFetch(cacheKey, statementId, retryFailedInvocation = false) {');
    source = replaceOnce(source, 'const data = await toolProvider.callTool(toolName, args ?? {});',
      `const invocation = retryFailedInvocation && entry.failed && entry.hanlinInvocation
\t\t\t\t? entry.hanlinInvocation
\t\t\t\t: toolProvider.createInvocationContext?.({ purpose: "query", statementID: statementId });
\t\t\tentry.hanlinInvocation = invocation;
\t\t\tconst data = await (invocation === void 0
\t\t\t\t? toolProvider.callTool(toolName, args ?? {})
\t\t\t\t: toolProvider.callTool(toolName, args ?? {}, invocation));`);
    source = replaceOnce(source, 'function invalidate(statementIds) {', 'function invalidate(statementIds, options) {');
    source = replaceOnce(source, 'else executeFetch(q.cacheKey, sid);',
      'else executeFetch(q.cacheKey, sid, options?.retryFailedInvocation === true);');
    source = replaceOnce(source, 'const data = await toolProvider.callTool(m.toolName, evaluatedArgs);',
      `const invocation = toolProvider.createInvocationContext?.({ purpose: "explicitAction", statementID: statementId });
\t\t\tm.hanlinInvocation = invocation;
\t\t\tconst data = await (invocation === void 0
\t\t\t\t? toolProvider.callTool(m.toolName, evaluatedArgs)
\t\t\t\t: toolProvider.callTool(m.toolName, evaluatedArgs, invocation));`);
  } else {
    source = replaceOnce(source, 'const stableToolProvider = useRef({ async callTool(toolName, args) {',
      `const stableToolProvider = useRef({
\t\tcreateInvocationContext(origin) {
\t\t\tconst current = toolProviderInputRef.current;
\t\t\tif (typeof current?.callTool === "function" && typeof current.createInvocationContext === "function") {
\t\t\t\treturn current.createInvocationContext(origin);
\t\t\t}
\t\t},
\t\tasync callTool(toolName, args, invocation) {`);
    source = replaceOnce(source, 'arguments: args\n\t\t}));',
      'arguments: args,\n\t\t\t...(invocation === void 0 ? {} : { hanlinInvocation: invocation })\n\t\t}));');
    source = replaceOnce(source, 'queryManager.invalidate(queryErrors.map((error) => error.statementId));',
      'queryManager.invalidate(queryErrors.map((error) => error.statementId), { retryFailedInvocation: true });');
  }
  // The upstream source map describes its unamended file. Retain its hash and
  // source provenance below, but never attach misleading old line mappings.
  return source.replace(/^\/\/# sourceMappingURL=.*$/gm, '');
}

export async function createInvocationMetadataAmendment(directory = dirname(fileURLToPath(import.meta.url))) {
  const lockBytes = await readFile(resolve(directory, 'package-lock.json'));
  if (sha256(lockBytes) !== lockSHA256) throw new Error('Original OpenUI package lock changed');
  const lock = JSON.parse(lockBytes);
  const provenance = { version: 1, purpose: 'original Query/Mutation invocation provenance',
    amendmentSHA256: sha256(await readFile(fileURLToPath(import.meta.url))), lockSHA256, modules: {} };
  const paths = new Map(), seen = new Set();
  for (const [name, expected] of Object.entries(upstreamModules)) {
    const root = resolve(directory, 'node_modules', name);
    const info = JSON.parse(await readFile(resolve(root, 'package.json'), 'utf8'));
    if (info.version !== expected.version) throw new Error(`Original OpenUI package version changed: ${name}`);
    const modulePath = resolve(root, 'dist/index.mjs');
    const original = await readFile(modulePath, 'utf8');
    const amended = amendOpenUIModule(name, original);
    const mapBytes = await readFile(modulePath + '.map');
    const map = JSON.parse(mapBytes);
    for (const [source, digest] of Object.entries(expected.sources)) {
      const index = map.sources.indexOf(source);
      if (index < 0 || sha256(map.sourcesContent[index]) !== digest) {
        throw new Error(`Original OpenUI source-map provenance changed: ${name} ${source}`);
      }
    }
    const locked = lock.packages['node_modules/' + name];
    if (!locked || locked.version !== expected.version || !locked.integrity.startsWith('sha512-')) {
      throw new Error(`Original OpenUI archive integrity missing: ${name}`);
    }
    provenance.modules[name] = { version: info.version, sourceSHA256: expected.sha256,
      amendedSHA256: sha256(amended), sourceMapSHA256: sha256(mapBytes),
      sources: expected.sources, archive: locked.resolved, integrity: locked.integrity };
    paths.set(modulePath, { name, amended });
  }
  return {
    provenance,
    plugin: { name: 'hanlin-original-openui-invocation-metadata', setup(build) {
      build.onLoad({ filter: /[\\/]@openuidev[\\/](lang-core|react-lang)[\\/]dist[\\/]index\.mjs$/ }, async ({ path }) => {
        const item = paths.get(resolve(path));
        if (!item || sha256(await readFile(path)) !== upstreamModules[item.name].sha256) {
          throw new Error(`OpenUI module changed during build: ${path}`);
        }
        seen.add(item.name);
        return { contents: item.amended, loader: 'js', resolveDir: dirname(path) };
      });
    } },
    async verifyApplied(required = Object.keys(upstreamModules)) {
      for (const name of required) if (!seen.has(name)) throw new Error(`OpenUI invocation origin was not amended: ${name}`);
      if (sha256(await readFile(resolve(directory, 'package-lock.json'))) !== lockSHA256) {
        throw new Error('Original OpenUI package lock changed during build');
      }
      for (const [path, { name }] of paths) {
        if (sha256(await readFile(path)) !== upstreamModules[name].sha256) {
          throw new Error(`Installed OpenUI source was mutated: ${name}`);
        }
      }
    },
  };
}
