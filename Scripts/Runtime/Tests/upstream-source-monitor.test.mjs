import assert from 'node:assert/strict';
import test from 'node:test';
import { createHash } from 'node:crypto';
import { mkdtemp, mkdir, readFile, writeFile, rm, symlink } from 'node:fs/promises';
import { execFileSync, spawnSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadUpstreamSourceMonitors, validateNativeMonitor } from '../upstream-source-monitor.mjs';
import { dependencyImpact, evaluateUpdate } from '../dependency-update-policy.mjs';

const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const sourceInventory = JSON.parse(await readFile(new URL('../upstream-sources.json', import.meta.url), 'utf8'));
const registrySource = sourceInventory.sources.find(s => s.repository === 'https://github.com/swipt-automation/SwiptermKit');
const registryCandidate = JSON.parse(await readFile(new URL('../UpstreamCandidates/swiptermkit.json', import.meta.url), 'utf8'));
// This historical candidate and its original R5 receipt must not follow the latest registry revision.
const original = JSON.parse(await readFile(new URL('./Fixtures/swiptermkit-0801.json', import.meta.url), 'utf8'));
const source = {...registrySource, revision: original.sourceRevision};
const candidatePath = 'Scripts/Runtime/UpstreamCandidates/swiptermkit.json';
const native0802 = JSON.parse(await readFile(new URL('./Fixtures/swiptermkit-0802-native.json', import.meta.url), 'utf8'));
const native0802Bytes = await readFile(join(repoRoot, native0802.gates.nativePOC.evidencePath));
assert.equal(createHash('sha256').update(native0802Bytes).digest('hex'), native0802.gates.nativePOC.evidenceSHA256);

async function fixture(t, src=source, manifest=original) {
  const root = await mkdtemp(join(tmpdir(), 'hanlin-upstream-monitor-'));
  t.after(() => rm(root, {recursive:true,force:true}));
  await mkdir(join(root, dirname(candidatePath)), {recursive:true});
  await writeFile(join(root, 'Scripts/Runtime/upstream-sources.json'), JSON.stringify({schemaVersion:1,sources:[src]}));
  await writeFile(join(root, candidatePath), JSON.stringify(manifest));
  for (const gate of Object.values(manifest.gates)) {
    if (!gate.evidencePath) continue;
    if (!/^[A-Za-z0-9_./-]+$/.test(gate.evidencePath)
        || gate.evidencePath.split('/').some(p => !p || p === '.' || p === '..')) continue;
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
  assert.equal(registryCandidate.components.find(c => c.id === 'rootfs').kind, 'unresolved');
  assert.equal(r.monitors[0].reportedGates.nativePOC.status, registryCandidate.gates.nativePOC.status);
  if (registryCandidate.gates.nativePOC.status === 'NOT_RUN') {
    assert.ok(r.monitors[0].evidenceChecks.every(check => check.gate !== 'nativePOC'));
  }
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


test('historical 0801 native observation is bound to its exact R5 release without promoting acceptance', async t => {
  const root = await fixture(t);
  const monitor = (await loadUpstreamSourceMonitors(root)).monitors[0];
  assert.equal(monitor.reportedGates.nativePOC.status, 'EXECUTED_PASS');
  assert.equal(monitor.evidenceChecks.length, 1);
  assert.equal(monitor.evidenceChecks[0].result, 'CONTENT_HASH_AND_RELEASE_VERIFIED');
  assert.equal(monitor.evidenceChecks[0].releaseRevision, original.release.revision);
  assert.notEqual(monitor.sourceRevision, monitor.evidenceChecks[0].releaseRevision);
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.nativeAcceptanceVerified, false);
  assert.equal(monitor.automaticPromotion, false);
  assert.equal(monitor.productDependency, false);
});

for (const status of ['EXECUTED_PASS', 'REUSED_VERIFIED_PASS']) {
  test('0802 cannot inherit hash-valid 0801 R5 evidence as ' + status, async t => {
    const changed = structuredClone(original);
    changed.release.tag = '0.2.2026120802';
    // Synthetic distinct identity: this test makes no claim about the current official 0802 ref.
    changed.release.revision = 'a'.repeat(40);
    changed.gates.nativePOC.status = status;
    const root = await fixture(t, source, changed);
    const bytes = await readFile(join(root, changed.gates.nativePOC.evidencePath));
    assert.equal(createHash('sha256').update(bytes).digest('hex'), changed.gates.nativePOC.evidenceSHA256);
    assert.equal(JSON.parse(bytes).upstream_revision, original.release.revision);
    await assert.rejects(loadUpstreamSourceMonitors(root), /native POC evidence release revision mismatch/);
  });
}

test('reused native observation requires the same explicit release identity and never grants acceptance', async t => {
  const changed = structuredClone(original);
  changed.gates.nativePOC.status = 'REUSED_VERIFIED_PASS';
  const root = await fixture(t, source, changed);
  const monitor = (await loadUpstreamSourceMonitors(root)).monitors[0];
  assert.equal(monitor.evidenceChecks[0].releaseRevision, original.release.revision);
  assert.equal(monitor.evidenceChecks[0].result, 'CONTENT_HASH_AND_RELEASE_VERIFIED');
  assert.equal(monitor.nativeAcceptanceVerified, false);
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.automaticPromotion, false);
  assert.equal(monitor.productDependency, false);
});

test('an opaque reused observation is refused without a supported release-bound receipt schema', async t => {
  const changed = structuredClone(original);
  changed.gates.physicalDevice = {...changed.gates.nativePOC, status: 'REUSED_VERIFIED_PASS'};
  const root = await fixture(t, source, changed);
  await assert.rejects(loadUpstreamSourceMonitors(root), /reused observation requires a supported release-bound receipt: physicalDevice/);
});

for (const [label, change, error] of [
  ['unknown receipt schema', r => r.schema_version = 2, /canonical executed pass/],
  ['failed receipt status', r => r.status = 'FAILED', /canonical executed pass/],
  ['unexecuted receipt status', r => r.status = 'NOT_RUN', /canonical executed pass/],
  ['noncanonical native result', r => r.canonical_full_native_probe_passed = false, /canonical executed pass/],
  ['truthy native result', r => r.canonical_full_native_probe_passed = 'true', /canonical executed pass/],
  ['missing canonical result', r => delete r.canonical_full_native_probe_passed, /canonical executed pass/],
  ['missing release identity', r => delete r.upstream_revision, /release revision mismatch/],
  ['monitor head used as release identity', r => r.upstream_revision = source.revision, /release revision mismatch/]
]) test('hash-valid native evidence rejects ' + label, async t => {
  const changed = structuredClone(original);
  const gate = changed.gates.nativePOC;
  const receipt = JSON.parse(await readFile(join(repoRoot, gate.evidencePath), 'utf8'));
  change(receipt);
  const bytes = JSON.stringify(receipt);
  gate.evidenceSHA256 = createHash('sha256').update(bytes).digest('hex');
  const root = await fixture(t, source, changed);
  await writeFile(join(root, gate.evidencePath), bytes);
  await assert.rejects(loadUpstreamSourceMonitors(root), error);
});

test('hash-valid native evidence must parse as a canonical JSON receipt', async t => {
  const changed = structuredClone(original);
  const gate = changed.gates.nativePOC, bytes = 'not a JSON receipt';
  gate.evidenceSHA256 = createHash('sha256').update(bytes).digest('hex');
  const root = await fixture(t, source, changed);
  await writeFile(join(root, gate.evidencePath), bytes);
  await assert.rejects(loadUpstreamSourceMonitors(root), /native POC evidence must be a JSON receipt/);
});

test('a latest candidate with NOT_RUN gates loads without borrowing the historical receipt', async t => {
  const latest = structuredClone(original);
  latest.sourceRevision = 'b'.repeat(40);
  latest.release.tag = '0.2.2026120802';
  latest.release.revision = 'c'.repeat(40);
  for (const [key, gate] of Object.entries(latest.gates)) {
    if (key !== 'license') gate.status = 'NOT_RUN';
    delete gate.evidencePath;
    delete gate.evidenceSHA256;
  }
  const root = await fixture(t, {...source, revision: latest.sourceRevision}, latest);
  await assert.rejects(readFile(join(root, original.gates.nativePOC.evidencePath)), /ENOENT/);
  const monitor = (await loadUpstreamSourceMonitors(root)).monitors[0];
  assert.equal(monitor.reportedGates.nativePOC.status, 'NOT_RUN');
  assert.deepEqual(monitor.evidenceChecks, []);
  assert.equal(monitor.nativeAcceptanceVerified, false);
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.automaticPromotion, false);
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

// Mutations below are confined to isolated test directories. The measured 0802
// summary and the current registry manifest are never edited by these controls.
async function candidate0802Fixture(t, changeReceipt, changeManifest) {
  const manifest = structuredClone(native0802);
  let bytes = native0802Bytes;
  if (changeReceipt) {
    const receipt = JSON.parse(bytes);
    changeReceipt(receipt);
    bytes = Buffer.from(JSON.stringify(receipt));
  }
  manifest.gates.nativePOC.evidenceSHA256 = createHash('sha256').update(bytes).digest('hex');
  changeManifest?.(manifest);
  const root = await fixture(t, {...registrySource, revision: manifest.sourceRevision}, manifest);
  await writeFile(join(root, manifest.gates.nativePOC.evidencePath), bytes);
  return root;
}

test('actual unmodified 0802 receipt binds release, producer and both assets without accepting the product', async t => {
  const root = await candidate0802Fixture(t);
  const monitor = (await loadUpstreamSourceMonitors(root)).monitors[0];
  const check = monitor.evidenceChecks[0];
  assert.equal(check.result, 'CONTENT_HASH_RELEASE_PRODUCER_AND_ASSETS_VERIFIED');
  assert.equal(check.releaseRevision, native0802.release.revision);
  assert.equal(check.producerRevision, native0802.sourceRevision);
  assert.equal(check.receiptSchema, 'candidate-native-poc-v1');
  assert.equal(check.validatedCheckCount, 12);
  assert.equal(check.sha256, '44af05943577496c6f6666ead828df596dc80237eea455bd3c0317d1b82eae2d');
  assert.deepEqual(check.assetChecks.map(row => row.component), ['runtime-library', 'kernel-framework']);
  assert.equal(monitor.nativeAcceptanceVerified, false);
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.automaticPromotion, false);
  assert.equal(monitor.productDependency, false);
  assert.equal(monitor.reportedGates.physicalDevice.status, 'NOT_RUN');
  assert.deepEqual(await readFile(join(repoRoot, native0802.gates.nativePOC.evidencePath)), native0802Bytes);
});

test('actual 0802 executed receipt can be explicitly reused only with the same release, producer and assets', async t => {
  const root = await candidate0802Fixture(t, null, manifest => manifest.gates.nativePOC.status = 'REUSED_VERIFIED_PASS');
  const monitor = (await loadUpstreamSourceMonitors(root)).monitors[0];
  assert.equal(monitor.evidenceChecks[0].producerRevision, native0802.sourceRevision);
  assert.equal(monitor.distributionAllowed, false);
  assert.equal(monitor.nativeAcceptanceVerified, false);
});

for (const [label, change, error] of [
  ['unknown schema', r => r.schema = 2, /unknown or ambiguous native POC receipt schema/],
  ['mixed schema markers', r => r.schema_version = 1, /unknown or ambiguous native POC receipt schema/],
  ['added canonical truth flag', r => r.canonical_full_native_probe_passed = true, /unknown or ambiguous native POC receipt schema/],
  ['borrowed R5 runs', r => r.runs = [], /unknown or ambiguous native POC receipt schema/],
  ['unexecuted status', r => r.status = 'NOT_RUN', /candidate native POC must report an executed pass/],
  ['reused receipt status', r => r.status = 'REUSED_VERIFIED_PASS', /candidate native POC must report an executed pass/],
  ['wrong release revision', r => r.upstream_revision = original.release.revision, /release identity mismatch/],
  ['wrong release tag', r => r.upstream_release = original.release.tag, /release identity mismatch/],
  ['missing producer', r => delete r.producer_revision, /producer identity mismatch/],
  ['wrong producer', r => r.producer_revision = 'a'.repeat(40), /producer identity mismatch/],
  ['unverified consumed identity', r => r.consumed_identity_verified = false, /identity or source verification/],
  ['truthy consumed identity', r => r.consumed_identity_verified = 'true', /identity or source verification/],
  ['changed source', r => r.source_hashes_unchanged = false, /identity or source verification/],
  ['missing source verification', r => delete r.source_hashes_unchanged, /identity or source verification/],
  ['missing consumed identity digest', r => delete r.consumed_identity_sha256, /identity digest/],
  ['missing runtime receipt digest', r => delete r.runtime_receipt_sha256, /identity digest/],
  ['missing canonical source hash', r => delete r.source_files_sha256['Sources/HanlinLinuxUpstreamPOC/main.swift'], /source or consumed binary identity incomplete/],
  ['rewritten native output', r => r.raw_native_output_rewritten = true, /identity or source verification/],
  ['enabled top-level JIT', r => r.jit_enabled = true, /JIT must be disabled/],
  ['prepared top-level JIT', r => r.jit_prepared = true, /JIT must be disabled/],
  ['missing JIT declaration', r => delete r.jit_enabled, /JIT must be disabled/],
  ['enabled row-level JIT', r => r.checks.find(x => x.check === 'jitless').enabled = true, /JIT must be disabled/],
  ['prepared row-level JIT', r => r.checks.find(x => x.check === 'jitless').prepared = true, /JIT must be disabled/],
  ['wrong declared count', r => r.check_count = 11, /twelve unique passed checks/],
  ['nonzero failures', r => r.failed_checks = 1, /twelve unique passed checks/],
  ['truthy zero failures', r => r.failed_checks = '0', /twelve unique passed checks/],
  ['duplicate check replacing shutdown', r => r.checks[r.checks.findIndex(x => x.check === 'shutdown')] = structuredClone(r.checks[0]), /twelve unique passed checks/],
  ['failed row with zero declared failures', r => r.checks.find(x => x.check === 'guest_loopback').status = 'failed', /twelve unique passed checks/],
  ['contradictory passed row with error', r => r.checks.find(x => x.check === 'guest_loopback').error = 'failed', /twelve unique passed checks/],
  ['unknown passed row', r => r.checks.find(x => x.check === 'shutdown').check = 'fixture-only', /twelve unique passed checks/],
  ['null row', r => r.checks[0] = null, /twelve unique passed checks/],
  ['substituted kernel mode', r => r.checks.find(x => x.check === 'native_boot').kernel_mode = 'mock', /native macOS host boot/],
  ['device result relabel', r => r.checks.find(x => x.check === 'native_boot').device_kind = 'physical_iOS', /native macOS host boot/],
  ['unreleased readiness barrier', r => r.checks.find(x => x.check === 'concurrent_process_barrier').all_ready_before_release = false, /eight-process readiness barrier/],
  ['different barrier count', r => r.checks.find(x => x.check === 'concurrent_process_barrier').count = 4, /eight-process readiness barrier/],
  ['different barrier scope', r => r.checks.find(x => x.check === 'concurrent_process_barrier').scope = 'eight_runtime_instances', /eight-process readiness barrier/],
  ['missing worker output', r => r.checks.find(x => x.check === 'concurrent_process_barrier').output.pop(), /eight-process readiness barrier/],
  ['duplicate worker output', r => r.checks.find(x => x.check === 'concurrent_process_barrier').output[7] = 'CONCURRENT_0_OK\r\n', /eight-process readiness barrier/],
  ['missing asset inventory', r => delete r.assets, /candidate assets/],
  ['unknown additional asset', r => r.assets.extra = structuredClone(r.assets.LibSwipterm), /candidate assets/],
]) test('hash-valid 0802 receipt rejects ' + label, async t => {
  const root = await candidate0802Fixture(t, change);
  await assert.rejects(loadUpstreamSourceMonitors(root), error);
});

for (const name of ['jitless', 'rootfs', 'native_boot', 'concurrent_process_barrier', 'process_pty_exit',
                    'file_roundtrip', 'host_mount_boundary', 'guest_loopback', 'cancel_process',
                    'suspend_resume', 'shutdown', 'poc']) {
  test('0802 cannot omit required native check ' + name, async t => {
    const root = await candidate0802Fixture(t, r => r.checks = r.checks.filter(row => row.check !== name));
    await assert.rejects(loadUpstreamSourceMonitors(root), /twelve unique passed checks/);
  });
}

for (const asset of ['LibSwipterm', 'LibSwiptermKernel']) {
  for (const [field, value] of [['url', 'https://github.com/unrelated/source/archive.zip'], ['sha256', 'a'.repeat(64)], ['bytes', 1]]) {
    test('0802 receipt rejects mismatched ' + asset + ' ' + field, async t => {
      const root = await candidate0802Fixture(t, r => r.assets[asset][field] = value);
      await assert.rejects(loadUpstreamSourceMonitors(root), /candidate assets do not match manifest/);
    });
  }
}

for (const field of ['distribution_admitted', 'g0_accepted', 'g1_accepted', 'native_acceptance_verified',
                     'physical_device_acceptance', 'production_integration', 'security_clearance']) {
  test('0802 receipt cannot promote ' + field, async t => {
    const root = await candidate0802Fixture(t, r => r[field] = true);
    await assert.rejects(loadUpstreamSourceMonitors(root), /candidate receipt cannot authorize/);
  });
}

test('hash-valid historical R5 cannot qualify the actual current 0802 manifest', async t => {
  const m = structuredClone(native0802);
  m.gates.nativePOC = structuredClone(original.gates.nativePOC);
  const root = await fixture(t, {...registrySource, revision: m.sourceRevision}, m);
  await assert.rejects(loadUpstreamSourceMonitors(root), /native POC evidence release revision mismatch/);
});

test('unchanged candidate receipt cannot follow a changed binary producer pin', async t => {
  const root = await candidate0802Fixture(t, null, m => m.release.binaryTagRevision = 'f'.repeat(40));
  await assert.rejects(loadUpstreamSourceMonitors(root), /producer identity mismatch/);
});

test('unchanged candidate receipt cannot follow a changed manifest artifact', async t => {
  const root = await candidate0802Fixture(t, null, m => m.components.find(c => c.id === 'runtime-library').sha256 = 'f'.repeat(64));
  await assert.rejects(loadUpstreamSourceMonitors(root), /candidate assets do not match manifest/);
});

test('candidate-native receipt still requires retained bytes to match the gate hash', async t => {
  const root = await candidate0802Fixture(t);
  await writeFile(join(root, native0802.gates.nativePOC.evidencePath), native0802Bytes.toString() + '\n');
  await assert.rejects(loadUpstreamSourceMonitors(root), /gate evidence hash or size mismatch/);
});

test('R5 receipt with a candidate schema marker is ambiguous even if its R5 flag passes', async t => {
  const m = structuredClone(original);
  const receipt = JSON.parse(await readFile(join(repoRoot, m.gates.nativePOC.evidencePath), 'utf8'));
  receipt.schema = 1;
  const bytes = JSON.stringify(receipt);
  m.gates.nativePOC.evidenceSHA256 = createHash('sha256').update(bytes).digest('hex');
  const root = await fixture(t, source, m);
  await writeFile(join(root, m.gates.nativePOC.evidencePath), bytes);
  await assert.rejects(loadUpstreamSourceMonitors(root), /unknown or ambiguous native POC receipt schema/);
});
