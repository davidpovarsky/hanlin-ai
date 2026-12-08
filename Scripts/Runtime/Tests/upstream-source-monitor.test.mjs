import assert from 'node:assert/strict';
import test from 'node:test';
import { mkdtemp, mkdir, readFile, writeFile, rm, symlink } from 'node:fs/promises';
import { execFileSync, spawnSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadUpstreamSourceMonitors, validateNativeMonitor } from '../upstream-source-monitor.mjs';
import { dependencyImpact, evaluateUpdate } from '../dependency-update-policy.mjs';

const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const sourceInventory = JSON.parse(await readFile(new URL('../upstream-sources.json', import.meta.url), 'utf8'));
const source = sourceInventory.sources.find(s => s.repository === 'https://github.com/swipt-automation/SwiptermKit');
const original = JSON.parse(await readFile(new URL('../UpstreamCandidates/swiptermkit.json', import.meta.url), 'utf8'));
const candidatePath = 'Scripts/Runtime/UpstreamCandidates/swiptermkit.json';

async function fixture(t, src=source, manifest=original) {
  const root = await mkdtemp(join(tmpdir(), 'hanlin-upstream-monitor-'));
  t.after(() => rm(root, {recursive:true,force:true}));
  await mkdir(join(root, dirname(candidatePath)), {recursive:true});
  await writeFile(join(root, 'Scripts/Runtime/upstream-sources.json'), JSON.stringify({schemaVersion:1,sources:[src]}));
  await writeFile(join(root, candidatePath), JSON.stringify(manifest));
  for (const gate of Object.values(original.gates)) {
    if (!gate.evidencePath) continue;
    await mkdir(join(root, dirname(gate.evidencePath)), {recursive:true});
    await writeFile(join(root, gate.evidencePath), await readFile(join(repoRoot, gate.evidencePath)));
  }
  return root;
}

test('original registry exposes one monitor and never claims native/distribution acceptance', async () => {
  const r = await loadUpstreamSourceMonitors(repoRoot);
  assert.equal(r.sourceCount, 5);
  assert.equal(r.monitors.length, 1);
  assert.equal(r.monitors[0].metadataStatus, 'MONITOR_ONLY');
  assert.equal(r.monitors[0].distributionAllowed, false);
  assert.equal(r.monitors[0].nativeAcceptanceVerified, false);
  assert.match(r.monitors[0].manifestSHA256, /^[a-f0-9]{64}$/);
  assert.equal(original.components.find(c => c.id === 'rootfs').kind, 'unresolved');
});

test('original four non-native source records retain their existing metadata', async t => {
  const root = await fixture(t);
  await writeFile(join(root,'Scripts/Runtime/upstream-sources.json'), JSON.stringify({schemaVersion:1,sources:sourceInventory.sources.slice(0,4)}));
  assert.deepEqual(await loadUpstreamSourceMonitors(root), {schemaVersion:1,sourceCount:4,monitors:[]});
});

for (const [label, change, error] of [
  ['product dependency', m=>m.productDependency=true, /cannot authorize/],
  ['automatic promotion', m=>m.automaticPromotion=true, /cannot authorize/],
  ['OTA engine updates', m=>m.otaCodeUpdates=true, /cannot authorize/],
  ['accepted mode', m=>m.mode='accepted', /cannot authorize/],
  ['drifted source', m=>m.sourceRevision='a'.repeat(40), /source revision/],
  ['unbound release', m=>m.release.revision='main', /release identity/],
  ['unbound binary release', m=>m.release.binaryTagRevision='main', /binary release identity/],
  ['foreign binary repository', m=>m.components[0].url='https://github.com/other/repo/releases/download/'+m.release.binaryTag+'/runtime.zip', /pinned upstream release/],
  ['wrong binary tag', m=>m.components[0].url=m.repository+'/releases/download/other/runtime.zip', /pinned upstream release/],
  ['missing kernel', m=>m.components=m.components.filter(c=>c.id!=='kernel-source'), /inventory incomplete/],
  ['duplicate component', m=>m.components.push(m.components[0]), /duplicate component/],
  ['missing archive digest', m=>m.components[0].sha256='', /archive identity/],
  ['unbounded archive size', m=>m.components[0].sizeBytes=Infinity, /archive identity/],
  ['credential-bearing URL', m=>m.components[0].url='https://user:secret@github.com/x/y.zip', /unsafe archive URL/],
  ['unknown artifact host', m=>m.components[0].url='https://example.com/runtime.zip', /unreviewed archive host/],
  ['fabricated rootfs pin', m=>m.components.find(c=>c.id==='rootfs').sha256='a'.repeat(64), /must not imply/],
  ['unknown gate', m=>m.gates.physicalDevice.status='PASS', /missing\/unknown gate/],
  ['unbacked device pass', m=>m.gates.physicalDevice.status='EXECUTED_PASS', /retained evidence/]
]) test('monitor rejects '+label, () => {
  const m=structuredClone(original);change(m);
  assert.throws(()=>validateNativeMonitor(source,m),error);
});

test('even reported pass observations cannot promote monitor metadata', () => {
  const m=structuredClone(original);
  for(const gate of Object.values(m.gates)) {
    gate.status='EXECUTED_PASS';gate.evidenceSHA256='a'.repeat(64);gate.evidencePath='fixture-only.json';
  }
  const r=validateNativeMonitor(source,m);
  assert.equal(r.distributionAllowed,false);
  assert.equal(r.nativeAcceptanceVerified,false);
  assert.equal(r.automaticPromotion,false);
});

test('unsafe candidate paths fail before reading outside the repository', async t => {
  for(const path of ['../private.json','/tmp/private.json','Scripts/Runtime/UpstreamCandidates/../private.json']) {
    const root=await fixture(t,{...source,candidateManifest:path});
    await assert.rejects(loadUpstreamSourceMonitors(root),/unsafe candidate path/);
  }
});

test('candidate symlink and symlinked parent cannot escape source ownership', async t => {
  const root=await fixture(t), external=await fixture(t);
  const path=join(root,candidatePath);
  await rm(path);await symlink(join(external,candidatePath),path);
  await assert.rejects(loadUpstreamSourceMonitors(root),/bounded regular file/);
  await rm(join(root,dirname(candidatePath)),{recursive:true});
  await symlink(join(external,dirname(candidatePath)),join(root,dirname(candidatePath)));
  await assert.rejects(loadUpstreamSourceMonitors(root),/escaped its source directory/);
});

test('oversized metadata is rejected before parsing', async t => {
  const root=await fixture(t);
  await writeFile(join(root,candidatePath),' '.repeat(262145));
  await assert.rejects(loadUpstreamSourceMonitors(root),/bounded regular file/);
});

test('duplicate tracked upstream identities are rejected', async t => {
  const root=await fixture(t);
  await writeFile(join(root,'Scripts/Runtime/upstream-sources.json'),JSON.stringify({schemaVersion:1,sources:[source,source]}));
  await assert.rejects(loadUpstreamSourceMonitors(root),/duplicate source/);
});

test('the original bot rejects broken monitor metadata before credentials or updater execution', async t => {
  const root=await fixture(t,{...source,candidateManifest:'../private.json'});
  const script=fileURLToPath(new URL('../run-upstream-bot.mjs',import.meta.url));
  const result=spawnSync(process.execPath,[script,'davidpovarsky/hanlin-ai','fixture-only','extract'],{
    cwd:root,encoding:'utf8',env:{PATH:process.env.PATH,TMPDIR:tmpdir()},timeout:10000});
  assert.equal(result.status,1);
  assert.match(result.stderr,/UPSTREAM_SOURCE_MONITOR: unsafe candidate path/);
  assert.doesNotMatch(result.stderr,/gh auth|Pinned Renovate|ENOENT.*renovate/);
});

test('existing merge policy still refuses a monitor/native candidate despite passing Host evidence', () => {
  const paths=['Scripts/Runtime/upstream-sources.json',candidatePath],head='a'.repeat(40);
  assert.equal(dependencyImpact(paths),'native-or-unknown');
  const result=evaluateUpdate({head,evidenceHead:head,impact:dependencyImpact(paths),updateType:'patch',
    sourceIntegrity:true,licensesReviewed:true,rollback:{parent:'b'.repeat(40)},consumerEvidenceVerified:true,
    autoMergeEnabled:true,required:['gate'],effectiveRules:[],
    checks:[{name:'gate',head,status:'completed',conclusion:'success',app:'github-actions',appId:15368}],
    protection:{required_status_checks:{strict:true,contexts:['gate'],checks:[{context:'gate',app_id:15368}]}}});
  assert.equal(result.validationPassed,false);assert.equal(result.mergeEligible,false);
  assert.ok(result.reasons.includes('NATIVE_OR_UNKNOWN_IMPACT_REQUIRES_REVIEW'));
});

test('a real isolated metadata update fails on drift then rolls back exact original bytes', async t => {
  const root=await fixture(t);
  const git=(...args)=>execFileSync('git',['-C',root,...args],{encoding:'utf8',stdio:['ignore','pipe','pipe']});
  git('init','--quiet');git('add','Scripts');
  git('-c','user.name=Hanlin metadata test','-c','user.email=metadata-test@example.invalid','commit','-qm','Original metadata fixture');
  const paths=['Scripts/Runtime/upstream-sources.json',candidatePath];
  const before=await Promise.all(paths.map(path=>readFile(join(root,path))));
  const nextSource={...source,revision:'f'.repeat(40)};
  await writeFile(join(root,paths[0]),JSON.stringify({schemaVersion:1,sources:[nextSource]}));
  await assert.rejects(loadUpstreamSourceMonitors(root),/source revision/);
  const next=structuredClone(original);next.sourceRevision=nextSource.revision;
  await writeFile(join(root,candidatePath),JSON.stringify(next));
  const updated=await loadUpstreamSourceMonitors(root);
  assert.equal(updated.monitors[0].distributionAllowed,false);
  assert.equal(updated.monitors[0].reportedGates.updateRollback.status,'NOT_RUN');
  const diff=git('diff','--binary');
  execFileSync('git',['-C',root,'apply','--reverse','-'],{input:diff,stdio:['pipe','pipe','pipe']});
  for(let i=0;i<paths.length;i++)assert.deepEqual(await readFile(join(root,paths[i])),before[i]);
  assert.equal(git('status','--porcelain'),'');
  assert.equal((await loadUpstreamSourceMonitors(root)).monitors[0].sourceRevision,source.revision);
});


test('reported native observation has exact retained content without promoting acceptance', async () => {
  const monitor = (await loadUpstreamSourceMonitors(repoRoot)).monitors[0];
  assert.equal(monitor.reportedGates.nativePOC.status, 'EXECUTED_PASS');
  assert.equal(monitor.evidenceChecks.length, 1);
  assert.equal(monitor.evidenceChecks[0].result, 'CONTENT_HASH_VERIFIED');
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.nativeAcceptanceVerified, false);
});

test('reported pass cannot reference a missing retained receipt', async t => {
  const root = await fixture(t);
  await rm(join(root, original.gates.nativePOC.evidencePath));
  await assert.rejects(loadUpstreamSourceMonitors(root), /ENOENT/);
});

test('reported pass rejects changed receipt bytes', async t => {
  const root = await fixture(t);
  await writeFile(join(root, original.gates.nativePOC.evidencePath), '{}');
  await assert.rejects(loadUpstreamSourceMonitors(root), /gate evidence hash or size mismatch/);
});

test('reported pass rejects symlink evidence', async t => {
  const root = await fixture(t), other = await fixture(t);
  const name = original.gates.nativePOC.evidencePath;
  await rm(join(root, name));
  await symlink(join(other, name), join(root, name));
  await assert.rejects(loadUpstreamSourceMonitors(root), /gate evidence escaped/);
});

test('reported pass rejects traversal evidence paths', async t => {
  const changed = structuredClone(original);
  changed.gates.nativePOC.evidencePath = '../private.json';
  const root = await fixture(t, source, changed);
  await assert.rejects(loadUpstreamSourceMonitors(root), /unsafe gate evidence path/);
});

test('reported pass rejects oversized evidence before hashing', async t => {
  const root = await fixture(t);
  await writeFile(join(root, original.gates.nativePOC.evidencePath), ' '.repeat(1048577));
  await assert.rejects(loadUpstreamSourceMonitors(root), /bounded regular file/);
});
