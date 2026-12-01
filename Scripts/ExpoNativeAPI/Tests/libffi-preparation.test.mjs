import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, rm, stat, symlink, utimes, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { materializeLibffi } from '../prepare-ios-dependencies.mjs';

const deviceLibrary = 'ios-arm64/libffi.a';
const simulatorLibrary = 'ios-arm64_x86_64-simulator/libffi.a';
const members = [
  'Info.plist',
  'ios-arm64/Headers/ffi.h',
  'ios-arm64/Headers/ffitarget.h',
  deviceLibrary,
  'ios-arm64_x86_64-simulator/Headers/ffi.h',
  'ios-arm64_x86_64-simulator/Headers/ffitarget.h',
  simulatorLibrary,
];

// File-system preparation fixtures only; native architecture validation uses
// the real pinned upstream archive and the original native artifact checks.
async function fixture(t, existing = members) {
  const root = await mkdtemp(join(tmpdir(), 'hanlin-libffi-preparation-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  const source = join(root, 'canonical');
  const destination = join(root, 'checkout');
  for (const member of members) {
    await mkdir(dirname(join(source, member)), { recursive: true });
    await writeFile(join(source, member), Buffer.from('canonical fixture: ' + member));
  }
  for (const member of existing) {
    await mkdir(dirname(join(destination, member)), { recursive: true });
    await writeFile(join(destination, member), await readFile(join(source, member)));
  }
  return { root, source, destination };
}

test('fresh checkout with only tracked plist and headers gains both ignored libraries', async (t) => {
  const { source, destination } = await fixture(t, members.filter((p) => !p.endsWith('.a')));
  const receipt = await materializeLibffi(source, destination);
  assert.deepEqual(receipt.filter((m) => m.action === 'created').map((m) => m.path),
    [deviceLibrary, simulatorLibrary]);
  assert.equal(receipt.filter((m) => m.action === 'retained').length, 5);
  for (const member of members) {
    assert.deepEqual(await readFile(join(destination, member)), await readFile(join(source, member)));
  }
});

test('one retained library and a missing other slice is repaired without replacing retained bytes', async (t) => {
  const { source, destination } = await fixture(t, members.filter((p) => p !== simulatorLibrary));
  const oldTime = new Date('2001-01-01T00:00:00Z');
  await utimes(join(destination, deviceLibrary), oldTime, oldTime);
  const before = await stat(join(destination, deviceLibrary));
  const receipt = await materializeLibffi(source, destination);
  assert.deepEqual(receipt.filter((m) => m.action === 'created').map((m) => m.path), [simulatorLibrary]);
  assert.equal((await stat(join(destination, deviceLibrary))).mtimeMs, before.mtimeMs);
});

test('complete matching framework is retained byte-for-byte including unrelated local files', async (t) => {
  const { source, destination } = await fixture(t);
  const extra = join(destination, 'local-provenance.txt');
  await writeFile(extra, 'retain unique local evidence');
  for (const member of members) {
    const oldTime = new Date('2001-01-01T00:00:00Z');
    await utimes(join(destination, member), oldTime, oldTime);
  }
  const before = await Promise.all(members.map((member) => stat(join(destination, member))));
  const receipt = await materializeLibffi(source, destination);
  assert.equal(receipt.every((m) => m.action === 'retained'), true);
  for (const [index, member] of members.entries()) {
    assert.equal((await stat(join(destination, member))).mtimeMs, before[index].mtimeMs);
  }
  assert.equal(await readFile(extra, 'utf8'), 'retain unique local evidence');
});

test('a mismatched existing library stops before any missing member is written', async (t) => {
  const { source, destination } = await fixture(t, members.filter((p) => p !== deviceLibrary));
  await writeFile(join(destination, simulatorLibrary), 'unique local incompatible library');
  await assert.rejects(materializeLibffi(source, destination), /Preserving mismatched existing Libffi member/);
  assert.equal(existsSync(join(destination, deviceLibrary)), false);
  assert.equal(await readFile(join(destination, simulatorLibrary), 'utf8'), 'unique local incompatible library');
});

test('an empty existing library is preserved and rejected rather than called complete', async (t) => {
  const { source, destination } = await fixture(t, members.filter((p) => p !== deviceLibrary));
  await writeFile(join(destination, simulatorLibrary), '');
  await assert.rejects(materializeLibffi(source, destination), /Preserving mismatched existing Libffi member/);
  assert.equal((await stat(join(destination, simulatorLibrary))).size, 0);
  assert.equal(existsSync(join(destination, deviceLibrary)), false);
});

test('an incomplete canonical framework cannot partially populate the checkout', async (t) => {
  const { source, destination } = await fixture(t, members.filter((p) => !p.endsWith('.a')));
  await rm(join(source, simulatorLibrary));
  await assert.rejects(materializeLibffi(source, destination), /Missing or invalid canonical Libffi member/);
  assert.equal(existsSync(join(destination, deviceLibrary)), false);
  assert.equal(existsSync(join(destination, simulatorLibrary)), false);
});

test('a destination library symlink is preserved without following or replacing it', async (t) => {
  const { root, source, destination } = await fixture(t, members.filter((p) => !p.endsWith('.a')));
  const outside = join(root, 'unique-library.a');
  await writeFile(outside, 'outside unique bytes');
  await symlink(outside, join(destination, simulatorLibrary));
  await assert.rejects(materializeLibffi(source, destination), /Preserving mismatched existing Libffi member/);
  assert.equal(await readFile(outside, 'utf8'), 'outside unique bytes');
  assert.equal(existsSync(join(destination, deviceLibrary)), false);
});

test('a linked destination slice directory is rejected before writes outside the framework', async (t) => {
  const { root, source, destination } = await fixture(t, ['Info.plist']);
  const outside = join(root, 'outside-slice');
  await mkdir(outside);
  await symlink(outside, join(destination, 'ios-arm64'));
  await assert.rejects(materializeLibffi(source, destination), /must be a real directory/);
  assert.equal(existsSync(join(outside, 'libffi.a')), false);
});

test('a missing framework is created from all seven verified members', async (t) => {
  const { source, destination } = await fixture(t, []);
  const receipt = await materializeLibffi(source, destination);
  assert.equal(receipt.length, 7);
  assert.equal(receipt.every((m) => m.action === 'created' && /^[a-f0-9]{64}$/.test(m.sha256)), true);
});
