import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { promises as fs } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';

const hostDirectory = fileURLToPath(new URL('../', import.meta.url));
const deferredModules = {
  'package-installer.mjs': ['commitInstall', 'installPackage', 'previewPackage', 'rollbackInstall'],
  'global-package-manager.mjs': ['commitGlobalPackage', 'installGlobalPackage', 'listGlobalPackages',
    'previewGlobalPackage', 'rollbackGlobalPackage', 'stageGlobalPackage',
    'stageUninstallGlobalPackage', 'uninstallGlobalPackage'],
  'runtime-capabilities.mjs': ['runtimeCapabilities'],
  'lifecycle-planner.mjs': ['verifyLifecyclePlan'],
  'lifecycle-executor.mjs': ['executeLifecycleInJobs'],
};

async function exists(file) {
  try { await fs.access(file); return true; }
  catch (error) { if (error.code === 'ENOENT') return false; throw error; }
}

async function waitFor(predicate, description, diagnostics = () => '') {
  const deadline = performance.now() + 5_000;
  while (performance.now() < deadline) {
    const value = await predicate();
    if (value) return value;
    await delay(10);
  }
  assert.fail(`${description}\n${diagnostics()}`);
}

// Run the actual Host graph in its own process. Each optional module has an
// explicit import barrier, followed by its original implementation. A barrier
// proves readiness does not depend on that module without timing a fast cache.
async function startHost(t, { failingModule } = {}) {
  const sandbox = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-host-bootstrap-'));
  const stagedHost = path.join(sandbox, 'host');
  const gates = path.join(sandbox, 'gates');
  const root = path.join(sandbox, 'runtime');
  await Promise.all([stagedHost, gates, root].map(directory => fs.mkdir(directory)));
  for (const entry of await fs.readdir(hostDirectory, { withFileTypes: true })) {
    if (entry.isFile()) await fs.copyFile(path.join(hostDirectory, entry.name), path.join(stagedHost, entry.name));
  }
  await fs.symlink(path.join(hostDirectory, 'node_modules'), path.join(stagedHost, 'node_modules'), 'dir');
  for (const [name, exports] of Object.entries(deferredModules)) {
    const entered = path.join(gates, `${name}.entered`);
    const released = path.join(gates, `${name}.released`);
    const original = pathToFileURL(path.join(hostDirectory, name)).href;
    await fs.writeFile(path.join(stagedHost, name), `
      import { promises as fs } from 'node:fs';
      import { setTimeout as delay } from 'node:timers/promises';
      await fs.writeFile(${JSON.stringify(entered)}, 'entered');
      while (true) {
        try { await fs.access(${JSON.stringify(released)}); break; }
        catch (error) { if (error.code !== 'ENOENT') throw error; }
        await delay(10);
      }
      ${name === failingModule ? "throw new Error('fixture module initialization failed');" : ''}
      const original = await import(${JSON.stringify(original)});
      export const { ${exports.join(', ')} } = original;
    `);
  }
  const readyPath = path.join(root, 'ready.json');
  const token = randomUUID();
  const child = spawn(process.execPath, [
    ...process.execArgv.filter(argument => ['--jitless', '--wasm-jitless'].includes(argument)),
    path.join(stagedHost, 'host.mjs'), root, readyPath, token, path.join(root, 'runtime.log'), '0',
  ], { stdio: ['ignore', 'pipe', 'pipe'] });
  let output = '', exit;
  child.stdout.on('data', chunk => { output += chunk; });
  child.stderr.on('data', chunk => { output += chunk; });
  const exited = new Promise(resolve => {
    child.once('exit', (code, signal) => { exit = { code, signal }; resolve(); });
    child.once('error', error => { exit = { error: String(error) }; resolve(); });
  });
  const requests = new AbortController();
  t.after(async () => {
    requests.abort();
    if (!exit) child.kill('SIGKILL');
    await exited;
    await fs.rm(sandbox, { recursive: true, force: true });
  });
  await waitFor(async () => {
    assert.equal(exit, undefined, `Host exited before readiness: ${JSON.stringify(exit)}\n${output}`);
    return exists(readyPath);
  }, 'Host must become ready while every optional import barrier is closed', () => output);
  const ready = JSON.parse(await fs.readFile(readyPath, 'utf8'));
  const request = (route, body, { authorized = true } = {}) => {
    const response = fetch(`http://127.0.0.1:${ready.port}${route}`, {
      method: body === undefined ? 'GET' : 'POST',
      headers: { ...(authorized ? { Authorization: `Bearer ${token}` } : {}), 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: requests.signal,
    }).then(async response => ({ status: response.status, body: await response.json() }));
    // Cleanup may abort a request whose test assertion failed before awaiting it.
    response.catch(() => {});
    return response;
  };
  return {
    root, sandbox, ready, request,
    entered: name => waitFor(() => exists(path.join(gates, `${name}.entered`)), `Expected ${name} import`, () => output),
    release: name => fs.writeFile(path.join(gates, `${name}.released`), 'released'),
    untouched: async () => assert.deepEqual(await fs.readdir(gates), []),
    job: id => request(`/v1/executions/${id}`),
  };
}

test('Host readiness and unauthorized requests do not initialize optional package or shell modules', async t => {
  const host = await startHost(t);
  assert.equal(host.ready.nodeVersion, process.versions.node);
  assert.equal(host.ready.protocolVersion, 2);
  assert.equal(host.ready.modulePolicyHooksAvailable, true);
  const health = await host.request('/health');
  assert.equal(health.status, 200);
  assert.equal(health.body.ok, true);
  const runtime = await host.request('/v1/runtime');
  assert.equal(runtime.status, 200);
  assert.equal(runtime.body.executions, 0);
  for (const [route, body] of [
    ['/v1/runtime/capabilities', undefined], ['/v1/packages/node', undefined],
    ['/v1/packages/lifecycle/verify', {}], ['/v1/install/preview', {}], ['/v1/install', {}],
  ]) {
    assert.equal((await host.request(route, body, { authorized: false })).status, 401);
  }
  await host.untouched();
});

test('A delayed package import leaves health responsive and then runs original package and capability routes', async t => {
  const host = await startHost(t);
  const packageRoot = path.join(host.sandbox, 'package');
  await fs.mkdir(packageRoot);
  const manifest = {
    name: 'hanlin-bootstrap-package', version: '1.0.0', type: 'module', main: 'server.mjs',
    scripts: { postinstall: 'echo READY > marker.txt' },
  };
  await fs.writeFile(path.join(packageRoot, 'package.json'), JSON.stringify(manifest));
  await fs.writeFile(path.join(packageRoot, 'server.mjs'), `
    import {readFileSync} from 'node:fs';
    import {createInterface} from 'node:readline';
    if (readFileSync(new URL('./marker.txt', import.meta.url), 'utf8') !== 'READY\\n')
      throw new Error('Original lifecycle output is missing');
    createInterface({input: process.stdin}).on('line', line => {
      const request = JSON.parse(line);
      const result = request.method === 'initialize'
        ? {protocolVersion: request.params.protocolVersion, capabilities: {tools: {}},
           serverInfo: {name: 'bootstrap', version: '1.0.0'}}
        : request.method === 'tools/list' ? {tools: []} : undefined;
      if (result) process.stdout.write(JSON.stringify({jsonrpc: '2.0', id: request.id, result}) + '\\n');
    });
  `);
  const { default: pacote } = await import('pacote');
  const { default: Arborist } = await import('@npmcli/arborist');
  const archive = path.join(host.sandbox, 'package.tgz');
  await fs.writeFile(archive, await pacote.tarball(`file:${packageRoot}`, {
    Arborist, cache: path.join(host.sandbox, 'fixture-cache'), ignoreScripts: true,
  }));
  const preview = host.request('/v1/install/preview', { source: { kind: 'file', path: archive } });
  await host.entered('package-installer.mjs');
  assert.equal((await host.request('/health')).body.ok, true);
  assert.equal((await host.request('/v1/runtime')).body.executions, 0);
  await host.release('package-installer.mjs');
  const result = await preview;
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.packageName, 'hanlin-bootstrap-package');

  const {planLifecycle} = await import('../lifecycle-planner.mjs');
  const verification = host.request('/v1/packages/lifecycle/verify', {
    packageRoot, plan: planLifecycle(manifest),
  });
  await host.entered('lifecycle-planner.mjs');
  await host.release('lifecycle-planner.mjs');
  assert.deepEqual(await verification, {status: 200, body: {verified: true}});

  const operationID = randomUUID(), serverID = randomUUID();
  const installation = host.request('/v1/install', {
    operationID, serverID, source: {kind: 'file', path: archive},
  });
  await host.entered('lifecycle-executor.mjs');
  assert.equal((await host.request('/health')).body.ok, true);
  await host.release('lifecycle-executor.mjs');
  const installed = await installation;
  assert.equal(installed.status, 200, JSON.stringify(installed.body));
  assert.equal(installed.body.compatibility.runtimeProbePassed, true);
  assert.equal(await fs.readFile(path.join(installed.body.packageRoot, 'marker.txt'), 'utf8'), 'READY\n');
  assert.deepEqual(await host.request('/v1/install/commit', {operationID, serverID}), {
    status: 200, body: {committed: true},
  });

  const packages = host.request('/v1/packages/node');
  await host.entered('global-package-manager.mjs');
  await host.release('global-package-manager.mjs');
  assert.deepEqual(await packages, { status: 200, body: { packages: [] } });

  const capabilities = host.request('/v1/runtime/capabilities');
  await host.entered('runtime-capabilities.mjs');
  await host.release('runtime-capabilities.mjs');
  const actual = await capabilities;
  assert.equal(actual.status, 200);
  assert.equal(actual.body.observed.node, process.versions.node);
  assert.equal(actual.body.observed.portableShellAdapterVersion, 1);
});

test('A durable install is admitted and cancellable while its original package module is still loading', async t => {
  const host = await startHost(t);
  const id = randomUUID(), serverID = randomUUID();
  const admitted = await host.request('/v1/install', {
    executionID: id, operationID: id, serverID,
    source: { kind: 'file', path: path.join(host.sandbox, 'must-not-be-read.tgz') },
    detached: true,
  });
  assert.equal(admitted.status, 200);
  assert.equal(admitted.body.executionID, id);
  await host.entered('package-installer.mjs');
  const pending = await host.job(id);
  assert.equal(pending.status, 200);
  assert.equal(pending.body.state, 'running');
  assert.deepEqual(await host.request('/v1/install/cancel', { operationID: id }), {
    status: 200, body: { cancelled: true },
  });
  assert.equal((await host.job(id)).body.cancellationRequested, true);
  await host.release('package-installer.mjs');
  const terminal = await waitFor(async () => {
    const { body } = await host.job(id);
    return body.state === 'cancelled' ? body : false;
  }, 'The cancelled import must settle without executing installation');
  assert.equal(terminal.result.wasCancelled, true);
  assert.equal(await exists(path.join(host.root, 'packages', 'mcp', serverID)), false);
  assert.equal((await host.request('/health')).body.ok, true);
});

test('An optional module initialization failure settles its admitted job and preserves the ready Host', async t => {
  const host = await startHost(t, { failingModule: 'package-installer.mjs' });
  const id = randomUUID();
  const admitted = await host.request('/v1/install', {
    executionID: id, operationID: id, serverID: randomUUID(),
    source: { kind: 'file', path: path.join(host.sandbox, 'unused.tgz') }, detached: true,
  });
  assert.equal(admitted.status, 200);
  await host.entered('package-installer.mjs');
  await host.release('package-installer.mjs');
  const terminal = await waitFor(async () => {
    const { body } = await host.job(id);
    return body.state === 'failed' ? body : false;
  }, 'The real operation journal must retain the module failure');
  assert.match(terminal.error, /fixture module initialization failed/);
  const repeated = await host.request('/v1/install/preview', { source: { kind: 'file', path: 'unused' } });
  assert.equal(repeated.status, 400);
  assert.match(repeated.body.error, /fixture module initialization failed/);
  assert.equal((await host.request('/health')).body.ok, true);
  assert.equal((await host.request('/v1/runtime')).body.executions, 0);
});


for (const mode of ['generated', 'uppercase']) test('Install HTTP progress uses the admitted journal identity: ' + mode, async t => {
  const host = await startHost(t, {failingModule: 'package-installer.mjs'});
  const expected = mode === 'generated' ? undefined : randomUUID();
  const admitted = await host.request('/v1/install', {
    ...(expected ? {executionID: expected.toUpperCase(), operationID: expected.toUpperCase()} : {}),
    serverID: randomUUID(), source: {kind: 'file', path: path.join(host.sandbox, 'unused.tgz')}, detached: true,
  });
  assert.equal(admitted.status, 200);
  const id = admitted.body.executionID;
  if (expected) assert.equal(id, expected);
  await host.entered('package-installer.mjs');
  const progress = await host.request('/v1/install/status/' + id);
  assert.equal(progress.status, 200);
  assert.equal(progress.body.progress.operationID, id);
  assert.equal(progress.body.progress.phase, 'resolving');
  await host.release('package-installer.mjs');
  const terminal = await waitFor(async () => {
    const {body} = await host.job(id);
    return body.state === 'failed' ? body : false;
  }, 'The same original journal must retain the controlled import failure');
  assert.match(terminal.error, /fixture module initialization failed/);
  assert.equal(terminal.progress.operationID, id);
  const persisted = JSON.parse(await fs.readFile(path.join(host.root, 'jobs', 'node', id, 'job.json'), 'utf8'));
  assert.equal(persisted.executionID, id);
  assert.equal(persisted.progress.operationID, id);
});

for (const [label, workspace] of [
  ['omitted', undefined], ['empty', ''], ['null', null], ['array', []],
]) test('Execution HTTP requires a declared workspace: ' + label, async t => {
  const host = await startHost(t);
  const id = randomUUID();
  const response = await host.request('/v1/executions', {
    executionID: id, workspace, moduleKind: 'esm',
    source: 'console.log("UNDECLARED_WORKSPACE_EXECUTED"); export default process.cwd();',
  });
  assert.equal(response.status, 400, JSON.stringify(response.body));
  assert.match(response.body.error, /Execution workspace must be specified/);
  const rejected = await host.job(id);
  assert.equal(rejected.status, 200);
  assert.equal(rejected.body.state, 'failed');
  assert.equal(rejected.body.result, null);
  assert.equal(rejected.body.stdoutBytes, 0);
  assert.equal(rejected.body.stderrBytes, 0);
  const persisted = JSON.parse(await fs.readFile(path.join(host.root, 'jobs', 'node', id, 'job.json'), 'utf8'));
  assert.equal(persisted.state, 'failed');
  assert.match(persisted.error, /Execution workspace must be specified/);
  assert.equal((await host.request('/v1/runtime')).body.executions, 0);
  assert.equal((await host.request('/health')).body.ok, true);
  await host.untouched();
});

test('Execution HTTP keeps explicit external, relative and linked workspaces available', async t => {
  const host = await startHost(t);
  const workspace = path.join(host.sandbox, 'external workspace');
  const linked = path.join(host.sandbox, 'linked workspace');
  await fs.mkdir(workspace);
  await fs.symlink(workspace, linked, 'dir');
  for (const declared of [workspace, path.relative(process.cwd(), workspace), linked]) {
    const response = await host.request('/v1/executions', {
      executionID: randomUUID(), workspace: declared, moduleKind: 'esm',
      source: 'console.log("declared workspace"); export default 42;',
    });
    assert.equal(response.status, 200, JSON.stringify(response.body));
    assert.equal(response.body.stdout, 'declared workspace\n');
    assert.equal(response.body.value, 42);
  }
  await host.untouched();
});
