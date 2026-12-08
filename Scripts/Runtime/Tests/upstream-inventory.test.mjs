import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtemp, mkdir, open, readFile, rm, symlink, unlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { INVENTORY_LIMITS, inventoryUpstreamDependencies } from '../inventory-upstream-dependencies.mjs';

function git(root, args, input) {
  return execFileSync('git', args, { cwd: root, input, maxBuffer: 16 * 1024 ** 2,
    stdio: ['pipe', 'pipe', 'pipe'], encoding: 'utf8', timeout: 15000 });
}
async function put(root, path, bytes) {
  await mkdir(dirname(join(root, path)), { recursive: true });
  await writeFile(join(root, path), bytes);
}
const fixtureFiles = {
  'package.json': '{"name":"root","dependencies":{"original":"1.0.0"}}',
  'RuntimeDependencies.lock.json': '{"schemaVersion":1,"native":"preserved"}',
  'Scripts/Runtime/upstream-sources.json': '{"schemaVersion":1,"sources":[]}',
  'Scripts/Runtime/DependencyUpdates/package.json': '{"name":"original-updater","engines":{"node":"24.22.1"}}',
  'Scripts/Runtime/DependencyUpdates/package-lock.json': '{"lockfileVersion":3,"packages":{"":{"version":"1.0.0"}}}',
  'Nested/Package.swift': '.package(url: "https://github.com/original/source", from: "1.0.0")\n.binaryTarget(name: "Existing")\n',
  'Nested/Package.resolved': '{"pins":[{"identity":"original","state":{"revision":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}]}',
  'Nested/dependency-lock.json': '{"dependencies":{"existing-native":"preserved"}}',
  'Vendor/invalid/package.json': 'not JSON and intentionally excluded',
  'Reference/invalid/Package.resolved': 'not JSON and intentionally excluded',
  'Some/Tests/Fixtures/invalid/package.json': 'not JSON and intentionally excluded',
  'Some/Resources/NativeScriptSharedRuntime/package.json': 'not JSON and intentionally excluded',
};
async function fixture(t, untrackedTooling = false) {
  const root = await mkdtemp(join(tmpdir(), 'hanlin-upstream-inventory-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  git(root, ['init', '-q', '-b', 'main']);
  git(root, ['config', 'user.name', 'Inventory fixture']);
  git(root, ['config', 'user.email', 'inventory@example.invalid']);
  for (const [path, value] of Object.entries(fixtureFiles)) {
    if (!untrackedTooling || !path.includes('/DependencyUpdates/')) await put(root, path, value);
  }
  git(root, ['add', '.']);
  git(root, ['commit', '-qm', 'Original inventory fixture']);
  if (untrackedTooling) for (const [path, value] of Object.entries(fixtureFiles)) {
    if (path.includes('/DependencyUpdates/')) await put(root, path, value);
  }
  return root;
}
const scan = root => inventoryUpstreamDependencies({ root, output: 'inventory.json' });

test('original full manifest kinds, exclusions, owners and native lock survive sparse Git reads', async t => {
  const root = await fixture(t);
  const full = await scan(root);
  assert.equal(full.manifests.length, 6);
  const sparse = ['Nested/Package.swift', 'Nested/Package.resolved', 'Nested/dependency-lock.json', 'RuntimeDependencies.lock.json'];
  git(root, ['update-index', '--skip-worktree', '--', ...sparse]);
  for (const path of sparse) await unlink(join(root, path));
  const report = await scan(root);
  assert.equal(report.sourceSHA, full.sourceSHA);
  assert.equal(report.readEvidence.gitBlobFallbackCount, 4);
  assert.equal(report.readEvidence.nativeLockContentSource, 'git-index-blob');
  assert.deepEqual(report.nativeLock, full.nativeLock);
  assert.deepEqual(report.manifests.map(({ path, sha256, kind, owner }) => ({ path, sha256, kind, owner })),
    full.manifests.map(({ path, sha256, kind, owner }) => ({ path, sha256, kind, owner })));
  assert.deepEqual(report.sourceMonitoring, { schemaVersion: 1, sourceCount: 0, monitors: [] });
});

test('a real Git tracked-name list over 1 MiB no longer overflows original inventory', async t => {
  const root = await fixture(t);
  const blob = git(root, ['hash-object', '-w', '--stdin'], 'fixture unrelated source\n').trim();
  const rows = [];
  for (let index = 0; index < 18000; index++) {
    rows.push('100644 ' + blob + '\tSources/Unrelated/' + String(index).padStart(5, '0') + '-'.repeat(96) + '.swift\0');
  }
  git(root, ['update-index', '-z', '--index-info'], rows.join(''));
  git(root, ['commit', '-qm', 'Large real tracked-name fixture']);
  const length = Buffer.byteLength(git(root, ['ls-files', '-z']));
  assert.ok(length > 1024 ** 2, 'fixture must reproduce the original default-buffer risk');
  assert.throws(() => execFileSync('git', ['ls-files', '-z'], { cwd: root, stdio: ['pipe', 'pipe', 'pipe'] }),
    error => error.code === 'ENOBUFS');
  const report = await scan(root);
  assert.equal(report.manifests.length, 6);
  assert.ok(report.readEvidence.filenameBytes < 4096);
  assert.equal(report.readEvidence.workingTreeOverrides.length, 0);
});

test('working-tree manifest overrides remain authoritative and are disclosed', async t => {
  const root = await fixture(t);
  const head = git(root, ['rev-parse', 'HEAD']).trim();
  await put(root, 'package.json', '{"name":"root","dependencies":{"original":"2.0.0"}}');
  const report = await scan(root);
  assert.equal(report.sourceSHA, head);
  const row = report.manifests.find(row => row.path === 'package.json');
  assert.equal(row.dependencies.original, '2.0.0');
  assert.equal(row.contentSource, 'working-tree');
  assert.equal(row.matchesIndex, false);
  assert.deepEqual(report.readEvidence.workingTreeOverrides, ['package.json']);
});

test('missing working-tree files are not silently restored unless Git marks them sparse', async t => {
  const root = await fixture(t);
  await unlink(join(root, 'Nested/Package.resolved'));
  await assert.rejects(scan(root), /Missing manifest without Git skip-worktree: Nested\/Package.resolved/);
});

test('malformed JSON in a sparse tracked blob still fails the complete inventory', async t => {
  const root = await fixture(t);
  await put(root, 'package.json', '{broken');
  git(root, ['add', 'package.json']);
  git(root, ['commit', '-qm', 'Malformed dependency fixture']);
  git(root, ['update-index', '--skip-worktree', '--', 'package.json']);
  await unlink(join(root, 'package.json'));
  await assert.rejects(scan(root), /Invalid JSON manifest package\.json/);
  await assert.rejects(readFile(join(root, 'inventory.json')), { code: 'ENOENT' });
});

test('symbolic manifest replacements are rejected before reading their target', async t => {
  const root = await fixture(t);
  await put(root, 'unrelated-fixture', '{}');
  await unlink(join(root, 'package.json'));
  await symlink(join(root, 'unrelated-fixture'), join(root, 'package.json'));
  await assert.rejects(scan(root), /regular file without symlink traversal/);
});

test('oversized manifests are bounded before reading their payload', async t => {
  const root = await fixture(t);
  const handle = await open(join(root, 'package.json'), 'w');
  await handle.truncate(INVENTORY_LIMITS.manifestBytes + 1);
  await handle.close();
  await assert.rejects(scan(root), /per-file byte limit/);
});

test('repeated sparse blobs count against the logical aggregate budget before payload extraction', async t => {
  const root = await fixture(t);
  const bytes = JSON.stringify({ padding: 'x'.repeat(1024 ** 2) });
  const blob = git(root, ['hash-object', '-w', '--stdin'], bytes).trim();
  const paths = Array.from({ length: 132 }, (_, index) => 'Large/' + index + '/package.json');
  git(root, ['update-index', '-z', '--index-info'], paths.map(path => '100644 ' + blob + '\t' + path + '\0').join(''));
  git(root, ['commit', '-qm', 'Oversized logical graph fixture']);
  git(root, ['update-index', '--skip-worktree', '-z', '--stdin'], paths.join('\0') + '\0');
  await assert.rejects(scan(root), /aggregate byte limit/);
});

test('new original updater manifests are retained before their first commit', async t => {
  const root = await fixture(t, true);
  const report = await scan(root);
  const rows = report.manifests.filter(row => row.path.includes('/DependencyUpdates/'));
  assert.equal(rows.length, 2);
  assert.ok(rows.every(row => row.contentSource === 'working-tree' && row.gitBlobID === null));
});

test('unmerged manifest index entries never become accepted inventory', async t => {
  const root = await fixture(t);
  const blob = git(root, ['rev-parse', 'HEAD:package.json']).trim();
  git(root, ['update-index', '--force-remove', '--', 'package.json']);
  git(root, ['update-index', '-z', '--index-info'], '100644 ' + blob + ' 1\tpackage.json\0');
  await assert.rejects(scan(root), /Unmerged or duplicate manifest/);
});
