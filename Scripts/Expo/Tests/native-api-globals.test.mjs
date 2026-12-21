import {mkdtemp, mkdir, rm, writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {verifyInstalledGraph} from '../../MiniApps/install-tooling.mjs';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';

test('actual Host global installer preserves C values when struct names collide', async () => {
  const source = await readFile(new URL('../../../Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPICore/nativescript/native-api/ffi/objc/shared/bridge/Install.mm', import.meta.url), 'utf8');
  const installer = source.match(/R"Engine_GLOBALS\(([\s\S]*?)\)Engine_GLOBALS"/)[1];
  const ranges = {sharedRegionsCount: 0};
  const api = {timezone: 3600, dyld_shared_cache_ranges: ranges,
    metadata: Object.fromEntries(['classNames','functionNames','constantNames','protocolNames','enumNames','structNames','unionNames']
      .map(name => [name, () => ['constantNames','structNames'].includes(name) ? ['timezone','dyld_shared_cache_ranges'] : []])),
    getStruct() { return initial => ({...initial}); }};
  const context = vm.createContext({__fixtureNativeAPI: api});
  vm.runInContext(installer + '("__fixtureNativeAPI");', context);
  assert.equal(vm.runInContext('timezone', context), 3600);
  assert.equal(vm.runInContext('dyld_shared_cache_ranges', context), ranges);
  assert.throws(() => vm.runInContext('new timezone()', context), /not a constructor/);
});

test('declaration preparation validates every pinned input before writing declarations', async t => {
  const root = fileURLToPath(new URL('../../../', import.meta.url));
  const toolingRoot = path.join(root, 'Scripts/Expo');
  // Require the genuine installed graph; these negative fixtures never forge a receipt.
  await verifyInstalledGraph(toolingRoot);
  const source = await readFile(path.join(toolingRoot, 'prepare-types.mjs'), 'utf8');
  const table = source.match(/const patches = (\[[\s\S]*?\n\]);/);
  assert.ok(table, 'read the actual preparation script patch table');
  const patches = vm.runInNewContext(table[1]);
  assert.equal(patches.length, 5);
  assert.equal(patches[4].file, 'UIKit.d.ts');
  assert.equal(patches[4].source, 'native-api/ffi/objc/shared/bridge/host_objects/Object.mm');
  const sha = bytes => createHash('sha256').update(bytes).digest('hex');
  const files = new Map();
  const declarations = [];
  for (const relative of [
    'Scripts/Expo/prepare-types.mjs',
    'Scripts/Expo/sync-original-ui-exports.mjs',
    'Scripts/MiniApps/install-tooling.mjs',
    'Scripts/Expo/node_modules/react-native/package.json',
    'Scripts/Expo/node_modules/@nativescript/react-native/package.json',
  ]) files.set(relative, await readFile(path.join(root, relative)));
  for (const patch of patches) {
    const base = 'Scripts/Expo/node_modules/' + (patch.package ?? 'react-native');
    const implementationPath = path.join(base, patch.source);
    const implementation = await readFile(path.join(root, implementationPath));
    assert.equal(sha(implementation), patch.sourceSHA256, implementationPath);
    files.set(implementationPath, implementation);
    const declarationPath = path.join(base, patch.package ? 'types/ios' : 'types_generated', patch.file);
    let original = await readFile(path.join(root, declarationPath), 'utf8');
    // Installed declarations may already be prepared. Restore only the exact pinned
    // originals so the baseline script must perform its earlier declaration writes.
    if (sha(original) !== patch.originalSHA256) {
      for (const [before, after] of patch.replacements) {
        assert.equal(original.split(after).length, 2, 'unique reverse: ' + declarationPath);
        original = original.replace(after, before);
      }
    }
    assert.equal(sha(original), patch.originalSHA256, declarationPath);
    files.set(declarationPath, original);
    declarations.push({path: declarationPath, sha256: patch.originalSHA256});
    if (patch.package) {
      const hostPath = path.join('Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPICore/nativescript', patch.source);
      const hostSource = await readFile(path.join(root, hostPath));
      assert.equal(sha(hostSource), patch.sourceSHA256, hostPath);
      files.set(hostPath, hostSource);
    }
  }
  const lastHostPath = path.join('Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPICore/nativescript', patches[4].source);
  for (const fault of ['missing', 'mismatched']) {
    await t.test(fault + ' later native input leaves all five declarations untouched', async () => {
      const fixture = await mkdtemp(path.join(tmpdir(), 'hanlin-prepare-types-validation-'));
      try {
        for (const [relative, bytes] of files) {
          const destination = path.join(fixture, relative);
          await mkdir(path.dirname(destination), {recursive: true});
          await writeFile(destination, bytes);
        }
        const lastHost = path.join(fixture, lastHostPath);
        if (fault === 'missing') await rm(lastHost);
        else await writeFile(lastHost, Buffer.concat([files.get(lastHostPath), Buffer.from('\n')]));
        const run = spawnSync(process.execPath, [path.join(fixture, 'Scripts/Expo/prepare-types.mjs')], {
          cwd: fixture, encoding: 'utf8', timeout: 10000, maxBuffer: 1024 * 1024,
        });
        assert.equal(run.error, undefined, 'child must finish without a transport or timeout error');
        assert.equal(run.signal, null, 'child must reject the input naturally');
        assert.equal(run.status, 1);
        if (fault === 'missing') {
          assert.match(run.stderr, /ENOENT/);
          assert.ok(run.stderr.includes(lastHost), 'failure identifies the actual later input');
        } else {
          assert.ok(run.stderr.includes('Host/native API declaration dependency drift: ' + patches[4].source));
        }
        assert.equal(run.stdout, '');
        await assert.rejects(readFile(path.join(fixture, 'Scripts/Expo/node_modules/.hanlin-miniapp-install.json')), {code: 'ENOENT'});
        await assert.rejects(readFile(path.join(fixture, 'build/acceptance/expo-type-declarations/corrections.json')), {code: 'ENOENT'});
        const after = await Promise.all(declarations.map(async declaration => ({
          path: declaration.path, sha256: sha(await readFile(path.join(fixture, declaration.path))),
        })));
        assert.deepEqual(after, declarations, 'a later input failure must not mutate earlier declarations');
      } finally {
        await rm(fixture, {recursive: true, force: true});
      }
    });
  }
});
