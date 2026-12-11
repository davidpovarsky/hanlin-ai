import { build } from 'esbuild';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { createInvocationMetadataAmendment } from './invocation-metadata.mjs';

const dir = dirname(fileURLToPath(import.meta.url));
const out = resolve(dir, '../../Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI');
const amendment = await createInvocationMetadataAmendment(dir);
await mkdir(out, { recursive: true });
const built = await build({ entryPoints: [resolve(dir, 'bridge.jsx')], bundle: true, minify: true, metafile: true,
  outfile: resolve(out, 'bridge.js'), format: 'iife', platform: 'browser', target: 'safari17',
  jsx: 'automatic', tsconfigRaw: '{}',
  plugins: [amendment.plugin],
  define: { 'process.env.NODE_ENV': '"production"' }, legalComments: 'linked',
  loader: { '.woff2': 'file', '.woff': 'file', '.ttf': 'file', '.svg': 'dataurl' } });
await amendment.verifyApplied();
const runtimeModules = {};
for (const name of Object.keys(amendment.provenance.modules)) {
  const inputs = Object.keys(built.metafile.inputs).map(path => path.replaceAll('\\', '/'))
    .filter(path => path.includes(`/${name}/dist/index`) && /\.(mjs|cjs)$/.test(path));
  if (inputs.length !== 1 || !inputs[0].endsWith(`/${name}/dist/index.mjs`)) {
    throw new Error(`Expected one amended original ${name} module; found: ${inputs.join(', ')}`);
  }
  runtimeModules[name] = inputs.map(path => path.slice(path.lastIndexOf(name + '/')));
}
const bridgeSHA256 = createHash('sha256').update(await readFile(resolve(out, 'bridge.js'))).digest('hex');
await writeFile(resolve(out, 'index.html'), `<!doctype html><html dir="auto"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src https: data: blob:; media-src https: blob:; connect-src 'none'"><link rel="stylesheet" href="bridge.css"></head><body><div id="root"></div><script src="bridge.js"></script></body></html>`);
const { outputFiles } = await build({ entryPoints: [resolve(dir, 'catalogs.jsx')], bundle: true,
  write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic' });
await writeFile(resolve(dir, '.catalogs.generated.mjs'), outputFiles[0].contents);
const { openuiLibrary, torahLibrary, nativeComponentNames, motionLibrary, motionNames, motionV2Library, motionV3Library } = await import('./.catalogs.generated.mjs');
const options = { inlineMode: true, bindings: true, builtinFunctions: true };
const routing = `Use ordinary Markdown for prose and fenced openui-lang for rich UI. Add renderTarget=react or renderTarget=swiftui on each fence header. You choose each block's renderer. A whole response may be one OpenUI block. Every block in this message shares the same $variables and form state, even across renderers. React includes the complete original catalog. SwiftUI supports: ${nativeComponentNames.join(', ')}. Select React for other original components. Do not output JavaScript or JSX. Use only real tools supplied by the host. Query/Mutation and @ToAssistant use the existing host permissions.`;
await writeFile(resolve(out, 'original-prompt.txt'), openuiLibrary.prompt({ ...options, preamble: routing }));
await writeFile(resolve(out, 'torah-prompt.txt'), torahLibrary.prompt({ ...options, preamble: routing + '\nTorah native additions: Title, Paragraph, SourceQuote, Comparison, Conclusion, Sources, FollowUps. Cite only real references supplied in context.' }));
await writeFile(resolve(out, 'motion-prompt.txt'), motionLibrary.prompt({ ...options,
  preamble: 'Native Hanlin Motion catalog. Use renderTarget=swiftui only. Keep prose in ordinary Markdown. ' +
    'Use the original MotionLibrary components with real supplied data or user-controlled local preview values. ' +
    'Never fabricate progress or status. All actions and bindings use the original host permission checks. ' +
    'The complete original React catalog remains a separate profile. Native motion types: ' + motionNames.join(', ') }));
await writeFile(resolve(out, 'motion-v2-prompt.txt'), motionV2Library.prompt({...options,
  preamble:'Native SwiftUI-only editorial catalog. Use ordinary Markdown for explanations. Use real data and sources, never fake actions or status. Use MotionParallaxPhotos for image browsing, MotionStudyCard for study questions and MotionProgressRing for actual measured progress. Existing model and permission contracts remain.'}));
await writeFile(resolve(out, 'motion-v3-prompt.txt'), motionV3Library.prompt({...options,
  preamble:'Native SwiftUI-only Motion catalog version 3. Includes the original version 2 components and MotionToggle for a real Boolean preference. Supply a localized visible label and use an existing reactive Boolean for shared state. Never invent actions, status or data. Existing host permissions and streaming guards remain.'}));
await writeFile(resolve(out, 'catalog-manifest.json'), JSON.stringify({
  original: { id: 'openui.original', version: 1, components: Object.keys(openuiLibrary.components) },
  native: nativeComponentNames,
  motion: { id: 'hanlin.motion', version: 1, components: Object.keys(motionLibrary.components) },
  motionV2: { id: 'hanlin.motion', version: 2, components: Object.keys(motionV2Library.components) },
  motionV3: { id: 'hanlin.motion', version: 3, components: Object.keys(motionV3Library.components) },
  torah: { id: 'hanlin.torah', version: 1, components: Object.keys(torahLibrary.components) },
  packages: JSON.parse(await readFile(resolve(dir, 'package.json'), 'utf8')).dependencies,
  invocationMetadata: { ...amendment.provenance, bridgeSHA256, runtimeModules },
}, null, 2));
let notices = '# Upstream notices\n\nThe pinned original OpenUI runtime and React component library are bundled with the maintained invocation-metadata amendment in Scripts/OpenUI/invocation-metadata.mjs. The original parser, query cache, mutation dispatch, renderer and components are retained. Exact upstream, lock, amendment and bundle provenance is recorded in catalog-manifest.json. Installed upstream files are not modified.\n\n';
for (const pkg of ['@openuidev/lang-core', '@openuidev/react-lang', '@openuidev/react-ui', 'react', 'react-dom']) {
  const root = resolve(dir, 'node_modules', pkg);
  const info = JSON.parse(await readFile(resolve(root, 'package.json'), 'utf8'));
  let license;
  for (const name of ['LICENSE', 'LICENSE.md', 'LICENSE.txt']) {
    try { license = await readFile(resolve(root, name), 'utf8'); break; } catch { /* Try upstream's other filename. */ }
  }
  if (!license) throw new Error(`Missing distribution license: ${pkg}`);
  notices += `## ${pkg} ${info.version}\n\n${license}\n\n`;
}
await writeFile(resolve(out, 'THIRD_PARTY_NOTICES.md'), notices.trimEnd() + '\n');
await amendment.verifyApplied();
console.log(`Built original OpenUI assets and versioned catalogs in ${out}`);
