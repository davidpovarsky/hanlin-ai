import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { resolve, join } from 'node:path';
import { pathToFileURL } from 'node:url';
const [root, tooling, output] = process.argv.slice(2).map(x => resolve(x));
const sha = data => createHash('sha256').update(data).digest('hex');
const originalBytes = await readFile(join(root, '.renovaterc.json'));
const original = JSON.parse(originalBytes);
const candidate = structuredClone(original);
const protectedPrefixes = ['Scripts/Runtime/linux-poc/evidence/', 'docs/runtime/linux/'];
for (const prefix of protectedPrefixes) {
  const pattern = prefix + '**';
  if (!candidate.ignorePaths.includes(pattern)) candidate.ignorePaths.push(pattern);
}
const matcherPath = join(tooling, 'dist/workers/repository/extract/file-match.js');
const { getMatchingFiles } = await import(pathToFileURL(matcherPath).href);
const swift = await import(pathToFileURL(join(tooling, 'dist/modules/manager/swift/index.js')).href);
const npm = await import(pathToFileURL(join(tooling, 'dist/modules/manager/npm/index.js')).href);
const query = ['ls-files', '-z', '--', ':(glob)**/Package.swift', ':(glob)**/package.json',
  ':(top)Scripts/Runtime/upstream-sources.json'];
const raw = execFileSync('git', query, { cwd: root, maxBuffer: 8 * 1024 ** 2, timeout: 30000 });
const files = raw.toString('utf8').split('\0').filter(Boolean);
const defaults = { swift: swift.defaultConfig, npm: npm.defaultConfig };
const results = [];
for (const name of ['swift','npm']) {
  const before = getMatchingFiles({ ...defaults[name], ...original, manager:name }, files);
  const after = getMatchingFiles({ ...defaults[name], ...candidate, manager:name }, files);
  const protectedFile = file => protectedPrefixes.some(prefix => file.startsWith(prefix));
  const frozenBefore = before.filter(protectedFile);
  const frozenAfter = after.filter(protectedFile);
  assert.equal(frozenAfter.length, 0);
  assert.deepEqual(after.filter(x => !protectedFile(x)), before.filter(x => !protectedFile(x)));
  results.push({manager:name,managerFilePatterns:defaults[name].managerFilePatterns,
    beforeCount:before.length,afterCount:after.length,frozenBefore,frozenAfter,
    unchangedOutsideEvidence:true,activePOCRemainsIncluded:after.includes('Scripts/Runtime/linux-poc/Package.swift'),
    originalNodeHostRemainsIncluded:after.includes('AI_HLY/Downstream/RuntimeCore/Node/Host/package.json')});
}
assert(results.some(row => row.frozenBefore.length > 0));
const custom = original.customManagers[0];
const sourceBefore = getMatchingFiles({...original,...custom,manager:'custom.regex'},files);
const sourceAfter = getMatchingFiles({...candidate,...custom,manager:'custom.regex'},files);
assert.deepEqual(sourceBefore,sourceAfter);
assert.deepEqual(sourceAfter,['Scripts/Runtime/upstream-sources.json']);
assert(results.find(x=>x.manager==='swift').activePOCRemainsIncluded);
assert(results.find(x=>x.manager==='npm').originalNodeHostRemainsIncluded);
const candidateBytes = Buffer.from(JSON.stringify(candidate,null,2)+'\n');
await writeFile(join(output,'original-renovate.json'),originalBytes);
await writeFile(join(output,'candidate-renovate.json'),candidateBytes);
const report={schemaVersion:1,status:'ORIGINAL_RENOVATE_MATCHER_RED_AND_GREEN_VERIFIED',
  observedAtUTC:new Date().toISOString(),sourceSHA:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),
  node:process.version,renovate:JSON.parse(await readFile(join(tooling,'package.json'),'utf8')).version,
  matcherPath,matcherSHA256:sha(await readFile(matcherPath)),scriptSHA256:sha(await readFile(process.argv[1])),
  originalConfigSHA256:sha(originalBytes),candidateConfigSHA256:sha(candidateBytes),
  filenameQuery:query,filenameCount:files.length,filenameBytes:raw.length,results,
  customSourceFiles:sourceAfter,protectedPrefixes,unrelatedConsumersChanged:false,
  networkRequests:0,updaterExecution:false,nativeExecutions:0,productionAdmission:false};
await writeFile(join(output,'matching-proof.json'),JSON.stringify(report,null,2)+'\n');
process.stdout.write(JSON.stringify(report)+'\n');
