#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { constants } from 'node:fs';
import { lstat, open, realpath, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadUpstreamSourceMonitors } from './upstream-source-monitor.mjs';

export const INVENTORY_LIMITS = Object.freeze({ filenameBytes: 8 * 1024 ** 2,
  manifestBytes: 16 * 1024 ** 2, aggregateBytes: 128 * 1024 ** 2,
  reportBytes: 128 * 1024 ** 2, manifests: 20000 });
const names = ['Package.swift', 'Package.resolved', 'package.json', 'package-lock.json', 'dependency-lock.json'];
const tooling = ['Scripts/Runtime/DependencyUpdates/package.json', 'Scripts/Runtime/DependencyUpdates/package-lock.json'];
const nativePath = 'RuntimeDependencies.lock.json';
const pathspecs = [...names.map(name => ':(glob)**/' + name), ':(top)' + nativePath];
// Keep the original exclusions; the query narrows names, not authoritative source roots.
const excluded = path => /(?:^|\/)(?:node_modules|Vendor|Reference|Prepared|Artifacts)(?:\/|$)/.test(path)
  || /\/Resources\/NativeScriptSharedRuntime\//.test(path) || /\/Tests\/(?:DownstreamFixtures|Fixtures)\//.test(path);
const fail = message => { throw new Error('UPSTREAM_INVENTORY: ' + message); };

function git(root, args, { input, maxBuffer = INVENTORY_LIMITS.filenameBytes } = {}) {
  try {
    return execFileSync('git', ['--no-optional-locks', ...args],
      { cwd: root, input, maxBuffer, timeout: 45000, stdio: ['pipe', 'pipe', 'pipe'] });
  } catch (error) {
    fail('Git ' + args[0] + ' failed (' + (error.code ?? error.status ?? 'unknown') + '): '
      + String(error.message).slice(0, 500));
  }
}

function indexSnapshot(root) {
  return git(root, ['ls-files', '-t', '--stage', '-z', '--', ...pathspecs]);
}

function indexEntries(snapshot) {
  const text = new TextDecoder('utf-8', { fatal: true }).decode(snapshot);
  const entries = new Map();
  for (const record of text.split('\0').filter(Boolean)) {
    const match = /^([A-Z?]) ([0-7]{6}) ([a-f0-9]{40}(?:[a-f0-9]{24})?) ([0-3])\t([\s\S]+)$/.exec(record);
    if (!match) fail('Malformed Git index response');
    const [, tag, mode, objectID, stage, path] = match;
    if (excluded(path)) continue;
    if (stage !== '0' || entries.has(path)) fail('Unmerged or duplicate manifest: ' + path);
    if (!['100644', '100755'].includes(mode)) fail('Manifest is not a tracked regular file: ' + path);
    entries.set(path, { path, objectID, skipWorktree: tag === 'S' });
  }
  if (entries.size > INVENTORY_LIMITS.manifests) fail('Manifest count exceeds the bounded inventory budget');
  return entries;
}

function gitBlobID(bytes, objectID) {
  return createHash(objectID.length === 64 ? 'sha256' : 'sha1')
    .update('blob ' + bytes.length + '\0').update(bytes).digest('hex');
}

async function workingBytes(root, entry) {
  const path = resolve(root, entry.path);
  let info;
  try { info = await lstat(path); } catch (error) {
    if (error.code === 'ENOENT' && entry.skipWorktree && entry.objectID) return null;
    if (error.code === 'ENOENT') fail('Missing manifest without Git skip-worktree: ' + entry.path);
    throw error;
  }
  if (!info.isFile() || await realpath(path) !== path) fail('Manifest must be a regular file without symlink traversal: ' + entry.path);
  if (info.size > INVENTORY_LIMITS.manifestBytes) fail('Manifest exceeds the per-file byte limit: ' + entry.path);
  const handle = await open(path, constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0) | (constants.O_NONBLOCK ?? 0));
  try {
    const stat = await handle.stat();
    if (!stat.isFile() || stat.size > INVENTORY_LIMITS.manifestBytes) fail('Manifest changed type or exceeded its byte limit: ' + entry.path);
    // One extra byte detects growth without allowing readFile() to allocate unbounded data.
    const bytes = Buffer.alloc(stat.size + 1);
    let length = 0;
    while (true) {
      const result = await handle.read(bytes, length, bytes.length - length, null);
      if (!result.bytesRead) break;
      length += result.bytesRead;
      if (length > stat.size) fail('Manifest grew while reading: ' + entry.path);
    }
    if (length !== stat.size) fail('Manifest changed size while reading: ' + entry.path);
    return bytes.subarray(0, length);
  } finally { await handle.close(); }
}

function sparseBlobs(root, entries, workingSize) {
  if (!entries.length) return new Map();
  const ids = [...new Set(entries.map(entry => entry.objectID))];
  const input = ids.join('\n') + '\n';
  const metadata = git(root, ['cat-file', '--batch-check'], { input, maxBuffer: 4 * 1024 ** 2 }).toString('ascii').trim().split('\n');
  if (metadata.length !== ids.length) fail('Incomplete Git blob metadata response');
  const sizes = new Map();
  for (const [index, line] of metadata.entries()) {
    const match = /^([a-f0-9]{40}(?:[a-f0-9]{24})?) blob ([0-9]+)$/.exec(line);
    if (!match || match[1] !== ids[index]) fail('Missing or non-blob sparse manifest object');
    const size = Number(match[2]);
    if (!Number.isSafeInteger(size) || size > INVENTORY_LIMITS.manifestBytes) fail('Sparse manifest exceeds the per-file byte limit');
    sizes.set(ids[index], size);
  }
  const logicalSize = entries.reduce((total, entry) => total + sizes.get(entry.objectID), workingSize);
  if (logicalSize > INVENTORY_LIMITS.aggregateBytes) fail('Manifest contents exceed the aggregate byte limit');
  const uniqueSize = [...sizes.values()].reduce((total, size) => total + size, 0);
  const raw = git(root, ['cat-file', '--batch'], { input, maxBuffer: uniqueSize + ids.length * 128 + 1 });
  const blobs = new Map();
  let offset = 0;
  for (const id of ids) {
    const end = raw.indexOf(10, offset);
    if (end < 0 || raw.subarray(offset, end).toString('ascii') !== id + ' blob ' + sizes.get(id)) fail('Malformed Git blob header');
    offset = end + 1;
    const bytes = raw.subarray(offset, offset + sizes.get(id));
    offset += sizes.get(id);
    if (bytes.length !== sizes.get(id) || raw[offset++] !== 10 || gitBlobID(bytes, id) !== id) fail('Git blob content or identity mismatch');
    blobs.set(id, bytes);
  }
  if (offset !== raw.length) fail('Unexpected trailing Git blob output');
  return blobs;
}

export async function inventoryUpstreamDependencies({ root = process.cwd(), output = 'build/upstream-updates/inventory.json' } = {}) {
  root = await realpath(resolve(root));
  const sourceSHA = git(root, ['rev-parse', 'HEAD']).toString().trim();
  if (!/^[a-f0-9]{40}(?:[a-f0-9]{24})?$/.test(sourceSHA)) fail('Missing immutable source HEAD');
  const snapshot = indexSnapshot(root);
  const entries = indexEntries(snapshot);
  // Preserve inventory of newly introduced original tooling before its first commit.
  for (const path of [...tooling, nativePath]) if (!entries.has(path)) entries.set(path, { path, objectID: null, skipWorktree: false });
  const content = new Map(), missing = [];
  let aggregate = 0;
  for (const entry of entries.values()) {
    const bytes = await workingBytes(root, entry);
    if (bytes === null) { missing.push(entry); continue; }
    aggregate += bytes.length;
    if (aggregate > INVENTORY_LIMITS.aggregateBytes) fail('Manifest contents exceed the aggregate byte limit');
    content.set(entry.path, { bytes, contentSource: 'working-tree', gitBlobID: entry.objectID,
      matchesIndex: entry.objectID === null ? null : gitBlobID(bytes, entry.objectID) === entry.objectID });
  }
  const blobs = sparseBlobs(root, missing, aggregate);
  for (const entry of missing) {
    const bytes = blobs.get(entry.objectID);
    aggregate += bytes.length;
    content.set(entry.path, { bytes, contentSource: 'git-index-blob', gitBlobID: entry.objectID, matchesIndex: true });
  }
  const manifests = [];
  for (const path of entries.keys()) {
    if (path === nativePath) continue;
    const value = content.get(path);
    const { bytes, ...origin } = value;
    const row = { path, sha256: createHash('sha256').update(bytes).digest('hex'), ...origin };
    if (path.endsWith('Package.swift')) {
      row.kind = 'swift-manifest-source';
      // Source inventory only; Renovate/SwiftPM, not this scanner, owns resolution.
      row.remoteDeclarations = [...bytes.toString().matchAll(/\.package\([\s\S]*?url:\s*"([^"]+)"[\s\S]*?\)/g)].map(match => match[0]);
      row.binaryTargets = [...bytes.toString().matchAll(/\.binaryTarget\(/g)].length;
    } else {
      let data;
      try { data = JSON.parse(bytes); } catch (error) { fail('Invalid JSON manifest ' + path + ': ' + error.message); }
      if (!data || typeof data !== 'object' || Array.isArray(data)) fail('Manifest must be a JSON object: ' + path);
      row.kind = path.endsWith('Package.resolved') ? 'swift-resolution' : path.endsWith('package-lock.json') ? 'npm-resolution' : 'npm-or-native-manifest';
      row.pins = data.pins ?? data.object?.pins;
      row.dependencies = data.dependencies;
      row.devDependencies = data.devDependencies;
      row.engines = data.engines;
      row.packageManager = data.packageManager;
      if (data.packages) row.resolvedPackages = Object.entries(data.packages).map(([location, value]) => ({ location,
        version: value.version, resolved: value.resolved, integrity: value.integrity, license: value.license, engines: value.engines }));
    }
    row.owner = path.startsWith('AI_HLY.xcodeproj/') ? 'INTEGRATOR_XCODE_SHARED_PROJECT_MANUAL'
      : /(?:Expo|NativeScript|ScriptingCompiler)/.test(path) ? 'COUPLED_RUNTIME_MANUAL'
      : path.includes('/Node/Host/') ? 'EXISTING_RUNTIME_UPDATER' : 'RENOVATE_WITH_FOCUSED_ACCEPTANCE';
    manifests.push(row);
  }
  let native;
  try { native = JSON.parse(content.get(nativePath).bytes); } catch (error) { fail('Invalid native lock: ' + error.message); }
  if (!native || typeof native !== 'object' || Array.isArray(native)) fail('Native lock must be a JSON object');
  const sourceMonitoring = await loadUpstreamSourceMonitors(root);
  if (git(root, ['rev-parse', 'HEAD']).toString().trim() !== sourceSHA || !indexSnapshot(root).equals(snapshot)) fail('Source HEAD or manifest index changed during inventory');
  const report = { schemaVersion: 1, sourceSHA, nodeTool: process.version, manifests, nativeLock: native, sourceMonitoring,
    readEvidence: { filenameQuery: 'original manifest basenames and native lock only', filenameBytes: snapshot.length,
      eligibleFilesIncludingNativeLock: content.size, gitBlobFallbackCount: missing.length,
      workingTreeOverrides: [...content].filter(([, value]) => value.matchesIndex === false).map(([path]) => path),
      aggregateManifestBytes: aggregate, nativeLockContentSource: content.get(nativePath).contentSource,
      nativeLockSHA256: createHash('sha256').update(content.get(nativePath).bytes).digest('hex'), limits: INVENTORY_LIMITS },
    distinction: 'Automation Node is independent of the embedded ABI. An upstream release never changes an installed IPA.' };
  const encoded = JSON.stringify(report, null, 2) + '\n';
  if (Buffer.byteLength(encoded) > INVENTORY_LIMITS.reportBytes) fail('Inventory report exceeds the bounded output budget');
  await writeFile(resolve(root, output), encoded);
  return report;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const output = process.argv[2] ?? 'build/upstream-updates/inventory.json';
  inventoryUpstreamDependencies({ output }).then(report => {
    console.log(JSON.stringify({ path: output, manifests: report.manifests.length, sourceSHA: report.sourceSHA,
      gitBlobFallbackCount: report.readEvidence.gitBlobFallbackCount }));
  }).catch(error => { console.error(String(error.message)); process.exitCode = 1; });
}
