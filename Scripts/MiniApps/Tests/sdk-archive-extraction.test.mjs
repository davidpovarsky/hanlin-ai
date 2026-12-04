import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {spawnSync} from 'node:child_process';

const extractorURL = new URL('../check-authoring-examples.mjs', import.meta.url);
const deadline = {timeout: 30_000};
const member = (filename, bytes = '') => ({
  filename,
  base64: Buffer.from(bytes).toString('base64')
});

async function fixture(t, members) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-sdk-archive-identity-'));
  t.after(() => fs.rm(root, {recursive: true, force: true}));
  const archive = path.join(root, 'input.zip');
  const created = spawnSync('python3', ['-c', [
    'import base64, json, sys, zipfile',
    'with zipfile.ZipFile(sys.argv[1], "w", compression=zipfile.ZIP_STORED) as archive:',
    '    for item in json.load(sys.stdin):',
    '        info = zipfile.ZipInfo(item["filename"], date_time=(2026, 1, 1, 0, 0, 0))',
    '        archive.writestr(info, base64.b64decode(item["base64"], validate=True))'
  ].join('\n'), archive], {
    input: JSON.stringify(members), encoding: 'utf8', timeout: 10_000, maxBuffer: 1_048_576
  });
  assert.ifError(created.error);
  assert.equal(created.signal, null);
  assert.equal(created.status, 0, created.stderr);
  return {root, archive, destination: path.join(root, 'output')};
}

function extract(input) {
  // Invoke the actual exported function in its original module. Capturing the
  // process keeps expected Python diagnostics available without replacing I/O.
  const source = 'const {extractOriginalSDKArchive} = await import('
    + JSON.stringify(extractorURL.href) + ');\nextractOriginalSDKArchive('
    + JSON.stringify(input.archive) + ', ' + JSON.stringify(input.destination) + ');';
  const result = spawnSync(process.execPath, ['--input-type=module', '-e', source], {
    encoding: 'utf8', timeout: 15_000, maxBuffer: 1_048_576
  });
  assert.ifError(result.error);
  assert.equal(result.signal, null);
  return result;
}

async function preserveSentinel(input) {
  await fs.mkdir(input.destination);
  await fs.writeFile(path.join(input.destination, 'sentinel.txt'), 'unrelated existing bytes');
  return fs.readFile(input.archive);
}

async function requireNoExtraction(input, archiveBefore) {
  assert.deepEqual(await fs.readdir(input.destination), ['sentinel.txt']);
  assert.equal(await fs.readFile(path.join(input.destination, 'sentinel.txt'), 'utf8'),
    'unrelated existing bytes');
  assert.deepEqual(await fs.readFile(input.archive), archiveBefore);
}

const ambiguousMembers = [
  {name: 'exact duplicate with different bytes', left: 'MiniAppSDK/member.txt', right: 'MiniAppSDK/member.txt', second: 'second'},
  {name: 'exact duplicate with identical bytes', left: 'MiniAppSDK/member.txt', right: 'MiniAppSDK/member.txt', second: 'first'},
  {name: 'dot segment alias', left: 'MiniAppSDK/member.txt', right: 'MiniAppSDK/./member.txt', second: 'second'},
  {name: 'parent segment alias', left: 'MiniAppSDK/member.txt', right: 'MiniAppSDK/inner/../member.txt', second: 'second'},
  {name: 'repeated separator alias', left: 'MiniAppSDK/member.txt', right: 'MiniAppSDK//member.txt', second: 'second'},
  {name: 'Unicode alias', left: 'MiniAppSDK/כותרת.txt', right: 'MiniAppSDK/./כותרת.txt', second: 'second'},
  {name: 'two noncanonical names converge', left: 'MiniAppSDK/left/../member.txt', right: 'MiniAppSDK/right/../member.txt', second: 'second'}
];

for (const row of ambiguousMembers) {
  test('rejects ambiguous SDK member identity: ' + row.name, deadline, async t => {
    const input = await fixture(t, [
      member('MiniAppSDK/earlier.txt', 'must not be extracted before admission'),
      member(row.left, 'first'),
      member(row.right, row.second)
    ]);
    const archiveBefore = await preserveSentinel(input);
    const result = extract(input);
    assert.notEqual(result.status, 0, 'Ambiguous archive unexpectedly succeeded.');
    assert.match(result.stderr, /SDK archive members resolve to the same path/);
    await requireNoExtraction(input, archiveBefore);
  });
}

for (const filename of [
  'MiniAppSDK/../escaped.txt',
  'MiniAppSDK/nested/../../escaped.txt',
  'MiniAppSDK/../../escaped.txt'
]) {
  test('retains original path containment before extraction: ' + filename, deadline, async t => {
    const input = await fixture(t, [
      member('MiniAppSDK/earlier.txt', 'must not be extracted before admission'),
      member(filename, 'outside')
    ]);
    const archiveBefore = await preserveSentinel(input);
    const result = extract(input);
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /SDK archive path leaves extraction root/);
    await requireNoExtraction(input, archiveBefore);
    await assert.rejects(fs.stat(path.join(input.root, 'escaped.txt')), {code: 'ENOENT'});
  });
}

for (const alias of [false, true]) {
  test('rejects existing output overwrite: ' + (alias ? 'resolved in-root symlink' : 'regular file'),
    deadline, async t => {
      const filename = alias ? 'alias.txt' : 'protected.txt';
      const input = await fixture(t, [member('MiniAppSDK/' + filename, 'replacement')]);
      const sdk = path.join(input.destination, 'MiniAppSDK');
      await fs.mkdir(sdk, {recursive: true});
      await fs.writeFile(path.join(sdk, 'protected.txt'), 'existing bytes');
      if (alias) await fs.symlink('protected.txt', path.join(sdk, 'alias.txt'));
      const archiveBefore = await fs.readFile(input.archive);
      const result = extract(input);
      assert.notEqual(result.status, 0, 'Existing file was silently overwritten.');
      assert.match(result.stderr, /FileExistsError/);
      assert.equal(await fs.readFile(path.join(sdk, 'protected.txt'), 'utf8'), 'existing bytes');
      assert.deepEqual((await fs.readdir(sdk)).sort(),
        alias ? ['alias.txt', 'protected.txt'] : ['protected.txt']);
      if (alias) assert.equal(await fs.readlink(path.join(sdk, 'alias.txt')), 'protected.txt');
      assert.deepEqual(await fs.readFile(input.archive), archiveBefore);
    });
}

test('preserves original selected bytes, Unicode, directories and ignored host members',
  deadline, async t => {
    const files = [
      ['MiniAppSDK/first.bin', Buffer.from([0, 255, 17, 128])],
      ['MiniAppSDK/תיקייה/כותרת.txt', Buffer.from('עברית and UTF-8 😀')],
      ['MiniAppSDK/one/module.mjs', Buffer.from('one')],
      ['MiniAppSDK/two/module.mjs', Buffer.from('two')],
      ['MiniAppSDK/folder/../normalized.txt', Buffer.from('unique normalized name')]
    ];
    const input = await fixture(t, [
      member('MiniAppSDK/'), member('MiniAppSDK/תיקייה/'),
      ...files.map(([name, bytes]) => member(name, bytes)),
      member('Host-only.txt', 'first ignored payload'),
      member('Host-only.txt', 'second ignored payload'),
      member('Other/../Host-only.txt', 'ignored non-SDK alias'),
      member('MiniAppSDK-other/file.txt', 'not the selected prefix')
    ]);
    const archiveBefore = await fs.readFile(input.archive);
    const result = extract(input);
    assert.equal(result.status, 0, result.stderr);
    for (const [name, bytes] of files)
      assert.deepEqual(await fs.readFile(path.resolve(input.destination, name)), bytes);
    assert.deepEqual(await fs.readdir(input.destination), ['MiniAppSDK']);
    assert.deepEqual((await fs.readdir(path.join(input.destination, 'MiniAppSDK'))).sort(),
      ['first.bin', 'normalized.txt', 'one', 'two', 'תיקייה'].sort());
    assert.deepEqual(await fs.readFile(input.archive), archiveBefore);
  });

test('preserves empty selection behavior without declaring the archive a valid SDK',
  deadline, async t => {
    const input = await fixture(t, [
      member('MiniAppSDK/'), member('MiniAppSDK/nested/'),
      member('Host-only.txt', 'outside selected prefix')
    ]);
    const archiveBefore = await fs.readFile(input.archive);
    const result = extract(input);
    assert.equal(result.status, 0, result.stderr);
    await assert.rejects(fs.stat(input.destination), {code: 'ENOENT'});
    assert.deepEqual(await fs.readFile(input.archive), archiveBefore);
  });

test('retains original malformed ZIP rejection', deadline, async t => {
  const input = await fixture(t, []);
  await fs.writeFile(input.archive, 'not a ZIP archive');
  const archiveBefore = await preserveSentinel(input);
  const result = extract(input);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /BadZipFile/);
  await requireNoExtraction(input, archiveBefore);
});

test('retains original CRC failure before creating the current output file', deadline, async t => {
  const payload = Buffer.from('unique original ZIP CRC fixture payload');
  const input = await fixture(t, [member('MiniAppSDK/member.txt', payload)]);
  const archive = await fs.readFile(input.archive);
  const offset = archive.indexOf(payload);
  assert.notEqual(offset, -1);
  assert.equal(archive.lastIndexOf(payload), offset);
  archive[offset] ^= 0xff;
  await fs.writeFile(input.archive, archive);
  const result = extract(input);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /BadZipFile: Bad CRC-32/);
  assert.deepEqual(await fs.readdir(path.join(input.destination, 'MiniAppSDK')), []);
  await assert.rejects(fs.stat(path.join(input.destination, 'MiniAppSDK/member.txt')), {code: 'ENOENT'});
  assert.deepEqual(await fs.readFile(input.archive), archive);
});

for (const [label, first, second] of [
  ['case', 'Case.txt', 'case.txt'],
  ['Unicode normalization', '\u00e9.txt', 'e\u0301.txt']
]) {
  test('uses actual filesystem identity without imposed ' + label + ' folding',
    deadline, async t => {
      const input = await fixture(t, [
        member('MiniAppSDK/' + first, 'first'),
        member('MiniAppSDK/' + second, 'second')
      ]);
      const probe = path.join(input.root, 'filesystem-probe');
      await fs.mkdir(probe);
      await fs.writeFile(path.join(probe, first), 'identity witness', {flag: 'wx'});
      const aliases = await fs.access(path.join(probe, second)).then(() => true, error => {
        assert.equal(error.code, 'ENOENT');
        return false;
      });
      const archiveBefore = await fs.readFile(input.archive);
      const result = extract(input);
      const sdk = path.join(input.destination, 'MiniAppSDK');
      if (aliases) {
        assert.notEqual(result.status, 0, 'Filesystem alias was silently overwritten.');
        assert.match(result.stderr, /FileExistsError/);
        assert.equal(await fs.readFile(path.join(sdk, first), 'utf8'), 'first');
        assert.equal(await fs.readFile(path.join(sdk, second), 'utf8'), 'first');
      } else {
        assert.equal(result.status, 0, result.stderr);
        assert.equal(await fs.readFile(path.join(sdk, first), 'utf8'), 'first');
        assert.equal(await fs.readFile(path.join(sdk, second), 'utf8'), 'second');
      }
      assert.deepEqual(await fs.readFile(input.archive), archiveBefore);
    });
}
