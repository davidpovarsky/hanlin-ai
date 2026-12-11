// Metadata admission for original upstream tracking. This never admits a runtime binary.
import { createHash } from 'node:crypto';
import { lstat, open, readFile, realpath } from 'node:fs/promises';
import { isAbsolute, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const revision = value => typeof value === 'string' && /^[a-f0-9]{40}$/.test(value);
const digest = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const repository = value => typeof value === 'string' && /^https:\/\/github\.com\/[\w.-]+\/[\w.-]+$/.test(value);
const states = new Set(['NOT_RUN', 'BLOCKED', 'FAILED', 'IN_PROGRESS', 'EXECUTED_PASS', 'REUSED_VERIFIED_PASS']);
const fail = message => { throw new Error('UPSTREAM_SOURCE_MONITOR: ' + message); };
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const canonicalChecks = ['jitless', 'rootfs', 'native_boot', 'concurrent_process_barrier',
  'process_pty_exit', 'file_roundtrip', 'host_mount_boundary', 'guest_loopback',
  'cancel_process', 'suspend_resume', 'shutdown', 'poc'];
const candidateAssets = [['LibSwipterm', 'runtime-library'], ['LibSwiptermKernel', 'kernel-framework']];

export function validateNativeMonitor(source, manifest) {
  if (manifest?.schemaVersion !== 1 || manifest?.kind !== 'native-runtime-monitor') fail('unknown monitor schema');
  if (manifest.repository !== source.repository || manifest.sourceRevision !== source.revision) fail('source revision/repository mismatch');
  if (manifest.mode !== 'monitor-only' || manifest.productDependency !== false
      || manifest.automaticPromotion !== false || manifest.otaCodeUpdates !== false) fail('monitor cannot authorize product promotion');
  if (!revision(manifest.sourceRevision) || !repository(manifest.repository)) fail('invalid immutable source');
  if (!manifest.release || !revision(manifest.release.revision) || !/^[\w.-]+$/.test(manifest.release.tag ?? '')) fail('release identity missing');
  if (!revision(manifest.release.binaryTagRevision) || !/^[\w.-]+$/.test(manifest.release.binaryTag ?? '')
      || typeof manifest.release.immutable !== 'boolean') fail('binary release identity missing');
  if (!Array.isArray(manifest.components) || manifest.components.length === 0) fail('component inventory missing');
  const ids = new Set();
  for (const component of manifest.components) {
    if (!/^[a-z][a-z0-9-]+$/.test(component.id ?? '') || ids.has(component.id)) fail('invalid/duplicate component identity');
    ids.add(component.id);
    if (!['archive', 'git', 'unresolved'].includes(component.kind)) fail('unknown component kind');
    if (component.kind === 'archive') {
      if (!digest(component.sha256) || !Number.isSafeInteger(component.sizeBytes) || component.sizeBytes < 1) fail('archive identity incomplete');
      let url;
      try { url = new URL(component.url); } catch { fail('invalid archive URL'); }
      if (url.protocol !== 'https:' || url.username || url.password || url.search || url.hash) fail('unsafe archive URL');
      if (!['github.com', 'nodejs.org', 'www.kernel.org', 'cdn.kernel.org'].includes(url.hostname)) fail('unreviewed archive host');
      if (['runtime-library', 'kernel-framework'].includes(component.id)
          && !component.url.startsWith(manifest.repository + '/releases/download/' + manifest.release.binaryTag + '/')) fail('binary archive does not belong to the pinned upstream release');
    } else if (component.kind === 'git') {
      if (!revision(component.revision) || !repository(component.repository)) fail('component source identity incomplete');
    } else if (component.sha256 != null || component.revision != null || !component.reason) {
      fail('unresolved component must not imply an immutable pin');
    }
    if (!component.license || typeof component.license !== 'string') fail('component license state missing');
  }
  if (!['runtime-library', 'kernel-framework', 'kernel-source', 'rootfs'].every(id => ids.has(id))) fail('runtime/kernel/rootfs inventory incomplete');
  const requiredGates = ['license', 'sourceToBinary', 'nativePOC', 'guestBoundaries', 'physicalDevice', 'updateRollback'];
  for (const key of requiredGates) {
    const gate = manifest.gates?.[key];
    if (!gate || !states.has(gate.status) || typeof gate.reason !== 'string' || !gate.reason.trim()) fail('missing/unknown gate: ' + key);
    if (['EXECUTED_PASS', 'REUSED_VERIFIED_PASS'].includes(gate.status)
        && (!digest(gate.evidenceSHA256) || typeof gate.evidencePath !== 'string' || !gate.evidencePath)) {
      fail('passed observation requires retained evidence: ' + key);
    }
  }
  return {
    repository: source.repository,
    sourceRevision: source.revision,
    release: manifest.release,
    metadataStatus: 'MONITOR_ONLY',
    productDependency: false,
    distributionAllowed: false,
    automaticPromotion: false,
    nativeAcceptanceVerified: false,
    reportedGates: manifest.gates,
    limitation: 'Structural provenance metadata only; source-to-binary, license and physical evidence require independent acceptance.'
  };
}


function verifyCandidateNativeReceipt(receipt, manifest) {
  if (receipt.status !== 'EXECUTED_PASS') fail('candidate native POC must report an executed pass');
  if (receipt.upstream_revision !== manifest.release.revision || receipt.upstream_release !== manifest.release.tag) {
    fail('candidate native POC release identity mismatch');
  }
  if (receipt.producer_revision !== manifest.sourceRevision
      || receipt.producer_revision !== manifest.release.binaryTagRevision) fail('candidate native POC producer identity mismatch');
  if (receipt.consumed_identity_verified !== true || receipt.source_hashes_unchanged !== true
      || receipt.raw_native_output_rewritten !== false) fail('candidate native POC identity or source verification missing');
  for (const key of ['consumed_identity_sha256', 'consumer_manifest_sha256', 'resolved_sha256',
    'runtime_receipt_sha256', 'upstream_manifest_sha256', 'binary_sha256']) {
    if (!digest(receipt[key])) fail('candidate native POC identity digest missing: ' + key);
  }
  if (!revision(receipt.source_commit) || !Number.isSafeInteger(receipt.binary_bytes) || receipt.binary_bytes < 1
      || !Number.isSafeInteger(receipt.consumed_archive_members) || receipt.consumed_archive_members < 1
      || !record(receipt.source_files_sha256) || Object.keys(receipt.source_files_sha256).length === 0
      || ['Package.swift', 'Sources/HanlinLinuxUpstreamPOC/main.swift', 'candidate_identity.py', 'run_poc.py']
        .some(path => !digest(receipt.source_files_sha256[path]))
      || Object.values(receipt.source_files_sha256).some(value => !digest(value))) {
    fail('candidate native POC source or consumed binary identity incomplete');
  }
  for (const key of ['distribution_admitted', 'g0_accepted', 'g1_accepted', 'native_acceptance_verified',
    'physical_device_acceptance', 'production_integration', 'security_clearance', 'full_source_rebuild', 'performance_comparison']) {
    if (receipt[key] !== false) fail('candidate receipt cannot authorize ' + key);
  }
  if (receipt.jit_enabled !== false || receipt.jit_prepared !== false) fail('candidate native POC JIT must be disabled and unprepared');
  if (receipt.check_count !== canonicalChecks.length || receipt.failed_checks !== 0
      || !Array.isArray(receipt.checks) || receipt.checks.length !== canonicalChecks.length) {
    fail('candidate native POC requires twelve unique passed checks and zero failures');
  }
  const checks = new Map();
  for (const row of receipt.checks) {
    if (!record(row) || !canonicalChecks.includes(row.check) || checks.has(row.check)
        || row.status !== 'passed' || Object.hasOwn(row, 'error')) {
      fail('candidate native POC requires twelve unique passed checks and zero failures');
    }
    checks.set(row.check, row);
  }
  const jitless = checks.get('jitless');
  if (jitless.enabled !== false || jitless.prepared !== false) fail('candidate native POC JIT must be disabled and unprepared');
  const boot = checks.get('native_boot');
  if (boot.kernel_mode !== 'native' || boot.device_kind !== 'macOS_host_not_iOS') fail('candidate receipt requires original native macOS host boot');
  const barrier = checks.get('concurrent_process_barrier');
  if (barrier.all_ready_before_release !== true || barrier.count !== 8
      || barrier.scope !== 'one_native_runtime_eight_guest_processes'
      || !Array.isArray(barrier.output) || barrier.output.length !== 8
      || barrier.output.some((output, index) => output !== `CONCURRENT_${index}_OK\r\n`)) {
    fail('candidate receipt requires the original eight-process readiness barrier and worker outputs');
  }
  if (!record(receipt.assets) || Object.keys(receipt.assets).length !== candidateAssets.length
      || candidateAssets.some(([asset]) => !Object.hasOwn(receipt.assets, asset))) fail('candidate assets must contain exactly the runtime and kernel archives');
  const assetChecks = candidateAssets.map(([asset, componentID]) => {
    const observed = receipt.assets[asset], expected = manifest.components.find(component => component.id === componentID);
    if (!record(observed) || expected?.kind !== 'archive' || observed.url !== expected.url
        || observed.sha256 !== expected.sha256 || observed.bytes !== expected.sizeBytes) {
      fail('candidate assets do not match manifest: ' + componentID);
    }
    return { component: componentID, url: observed.url, sha256: observed.sha256, bytes: observed.bytes };
  });
  return { result: 'CONTENT_HASH_RELEASE_PRODUCER_AND_ASSETS_VERIFIED', receiptSchema: 'candidate-native-poc-v1',
    releaseRevision: receipt.upstream_revision, producerRevision: receipt.producer_revision,
    validatedCheckCount: checks.size, assetChecks };
}

function verifyNativeReceipt(receipt, manifest) {
  if (!record(receipt)) fail('unknown or ambiguous native POC receipt schema');
  const r5 = Object.hasOwn(receipt, 'schema_version'), candidate = Object.hasOwn(receipt, 'schema');
  if (r5 && !candidate) {
    if (['assets', 'checks', 'producer_revision', 'consumed_identity_verified', 'source_hashes_unchanged']
      .some(key => Object.hasOwn(receipt, key))) fail('unknown or ambiguous native POC receipt schema');
    // Keep the historical R5 schema and its release binding separate. A newer
    // candidate receipt must not gain compatibility by adding this truth flag.
    if (receipt.schema_version !== 1 || receipt.status !== 'EXECUTED_PASS'
        || receipt.canonical_full_native_probe_passed !== true) fail('native POC evidence must report a canonical executed pass');
    if (receipt.upstream_revision !== manifest.release.revision) fail('native POC evidence release revision mismatch');
    return { result: 'CONTENT_HASH_AND_RELEASE_VERIFIED', releaseRevision: receipt.upstream_revision };
  }
  if (candidate && !r5 && receipt.schema === 1
      && !['canonical_full_native_probe_passed', 'canonical_run', 'runs'].some(key => Object.hasOwn(receipt, key))) {
    return verifyCandidateNativeReceipt(receipt, manifest);
  }
  fail('unknown or ambiguous native POC receipt schema');
}

async function verifyReportedGateEvidence(root, gates, manifest) {
  const checks = [];
  const canonicalRoot = await realpath(resolve(root));
  for (const [key, gate] of Object.entries(gates)) {
    if (!['EXECUTED_PASS', 'REUSED_VERIFIED_PASS'].includes(gate.status)) continue;
    if (gate.status === 'REUSED_VERIFIED_PASS' && key !== 'nativePOC') {
      fail('reused observation requires a supported release-bound receipt: ' + key);
    }
    const name = gate.evidencePath;
    if (typeof name !== 'string' || !/^[A-Za-z0-9_./-]+$/.test(name)
        || isAbsolute(name) || name.split('/').some(p => !p || p === '.' || p === '..')) fail('unsafe gate evidence path: ' + key);
    const path = resolve(root, name);
    const child = relative(canonicalRoot, await realpath(path));
    if (isAbsolute(child) || child.startsWith('..') || child.split(sep).join('/') !== name) fail('gate evidence escaped its source directory: ' + key);
    const info = await lstat(path);
    const limit = 1048576;
    if (!info.isFile() || info.isSymbolicLink() || info.size < 1 || info.size > limit) fail('gate evidence must be a bounded regular file: ' + key);
    const handle = await open(path, 'r');
    const hash = createHash('sha256');
    const chunks = key === 'nativePOC' ? [] : null;
    let total = 0;
    try {
      for await (const chunk of handle.createReadStream({ autoClose: false, highWaterMark: 65536 })) {
        total += chunk.length;
        if (total > limit || total > info.size) fail('gate evidence grew during read: ' + key);
        hash.update(chunk);
        chunks?.push(chunk);
      }
    } finally {
      await handle.close();
    }
    if (total !== info.size || hash.digest('hex') !== gate.evidenceSHA256) fail('gate evidence hash or size mismatch: ' + key);
    let binding;
    if (chunks) {
      let receipt;
      try { receipt = JSON.parse(Buffer.concat(chunks, total).toString('utf8')); }
      catch { fail('native POC evidence must be a JSON receipt'); }
      binding = verifyNativeReceipt(receipt, manifest);
    }
    checks.push({ gate: key, path: name, sha256: gate.evidenceSHA256, bytes: total,
      ...(binding ?? { result: 'CONTENT_HASH_VERIFIED' }),
      limitation: binding
        ? 'Bounded content and supported receipt declarations only; no independent issuer, binary equivalence, physical-device or product admission is inferred.'
        : 'Content binding only; no independent issuer or product admission is inferred.' });
  }
  return checks;
}

export async function loadUpstreamSourceMonitors(root = process.cwd()) {
  const sourcePath = resolve(root, 'Scripts/Runtime/upstream-sources.json');
  const inventory = JSON.parse(await readFile(sourcePath, 'utf8'));
  if (inventory.schemaVersion !== 1 || !Array.isArray(inventory.sources)) fail('invalid source inventory');
  const monitors = [], seen = new Set();
  for (const source of inventory.sources) {
    if (!repository(source.repository) || !revision(source.revision) || typeof source.ref !== 'string' || !source.ref) fail('invalid tracked source');
    const identity = source.repository + '#' + source.ref;
    if (seen.has(identity)) fail('duplicate source');
    seen.add(identity);
    if (source.candidateManifest == null) continue;
    if (typeof source.candidateManifest !== 'string'
        || !/^Scripts\/Runtime\/UpstreamCandidates\/[a-z][a-z0-9-]+\.json$/.test(source.candidateManifest)) fail('unsafe candidate path');
    const path = resolve(root, source.candidateManifest);
    const info = await lstat(path);
    if (!info.isFile() || info.isSymbolicLink() || info.size > 262144) fail('candidate must be a bounded regular file');
    const canonicalRoot = await realpath(resolve(root));
    const child = relative(canonicalRoot, await realpath(path));
    if (isAbsolute(child) || child.startsWith('..') || child.split(sep).join('/') !== source.candidateManifest) fail('candidate escaped its source directory');
    const bytes = await readFile(path);
    const manifest = JSON.parse(bytes);
    const monitor = validateNativeMonitor(source, manifest);
    const evidenceChecks = await verifyReportedGateEvidence(root, monitor.reportedGates, manifest);
    monitors.push({ ...monitor, evidenceChecks, manifestPath: source.candidateManifest,
      manifestSHA256: createHash('sha256').update(bytes).digest('hex') });
  }
  return { schemaVersion: 1, sourceCount: inventory.sources.length, monitors };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const result = await loadUpstreamSourceMonitors(process.argv[2] ?? process.cwd());
  console.log(JSON.stringify(result, null, 2));
}
