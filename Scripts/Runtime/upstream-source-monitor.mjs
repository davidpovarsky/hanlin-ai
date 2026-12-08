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


async function verifyReportedGateEvidence(root, gates, release) {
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
    let releaseRevision;
    if (chunks) {
      let receipt;
      try { receipt = JSON.parse(Buffer.concat(chunks, total).toString('utf8')); }
      catch { fail('native POC evidence must be a JSON receipt'); }
      if (receipt?.schema_version !== 1 || receipt.status !== 'EXECUTED_PASS'
          || receipt.canonical_full_native_probe_passed !== true) {
        fail('native POC evidence must report a canonical executed pass');
      }
      if (receipt.upstream_revision !== release.revision) fail('native POC evidence release revision mismatch');
      releaseRevision = receipt.upstream_revision;
    }
    checks.push({ gate: key, path: name, sha256: gate.evidenceSHA256, bytes: total,
      result: releaseRevision ? 'CONTENT_HASH_AND_RELEASE_VERIFIED' : 'CONTENT_HASH_VERIFIED',
      ...(releaseRevision ? { releaseRevision } : {}),
      limitation: releaseRevision
        ? 'Content and declared release identity only; no independent issuer, binary equivalence or product admission is inferred.'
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
    const monitor = validateNativeMonitor(source, JSON.parse(bytes));
    const evidenceChecks = await verifyReportedGateEvidence(root, monitor.reportedGates, monitor.release);
    monitors.push({ ...monitor, evidenceChecks, manifestPath: source.candidateManifest,
      manifestSHA256: createHash('sha256').update(bytes).digest('hex') });
  }
  return { schemaVersion: 1, sourceCount: inventory.sources.length, monitors };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const result = await loadUpstreamSourceMonitors(process.argv[2] ?? process.cwd());
  console.log(JSON.stringify(result, null, 2));
}
