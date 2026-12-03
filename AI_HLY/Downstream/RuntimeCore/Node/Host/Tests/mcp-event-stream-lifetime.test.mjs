import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {promises as fs} from 'node:fs';
import {randomUUID} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import os from 'node:os';
import {MCPLineFrames} from '../mcp-framing.mjs';

// Hold an actual Host filesystem await, never replace its HTTP/Worker/lifecycle code.
async function fixture(t, barrierOperation, output) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-mcp-event-lifetime-'));
  const id = randomUUID(), token = randomUUID();
  const packageRoot = path.join(root, 'packages', 'mcp', id);
  const entryPoint = path.join(packageRoot, 'server.mjs');
  const readyPath = path.join(root, 'ready.json');
  const preload = path.join(root, 'replay-barrier.mjs');
  const hostEntry = fileURLToPath(new URL('../host.mjs', import.meta.url));
  const framingURL = new URL('../mcp-framing.mjs', import.meta.url).href;
  let child, childExit, exitRecord, releaseSent = false, spawnError, diagnostics = '';
  const requests = new AbortController();
  const release = () => {
    if (releaseSent || !child?.connected) return;
    releaseSent = true;
    child.send({kind: 'release-replay-barrier'}, error => {
      if (error) diagnostics += '\nBarrier release: ' + error.message;
    });
  };
  t.signal.addEventListener('abort', release, {once: true});
  t.after(async () => {
    release();
    requests.abort();
    const closure = {pid: child?.pid ?? null, signals: [], exit: exitRecord ?? null,
      spawnError: spawnError?.code ?? null, closed: false, forced: false};
    const waitForOwnedExit = async () => {
      if (exitRecord) return true;
      let timer;
      try {
        return await Promise.race([childExit,
          new Promise(resolve => { timer = setTimeout(() => resolve(false), 5_000); })]);
      } finally { clearTimeout(timer); }
    };
    const signalOwnedChild = signal => {
      if (exitRecord) return;
      try { closure.signals.push({signal, accepted: child.kill(signal)}); }
      catch (error) { closure.signals.push({signal, error: error.code ?? error.name}); }
    };
    try {
      closure.closed = !child || (!child.pid && Boolean(spawnError)) || Boolean(exitRecord);
      if (!closure.closed && child.pid) {
        signalOwnedChild('SIGTERM');
        closure.closed = await waitForOwnedExit();
        if (!closure.closed) {
          closure.forced = true;
          signalOwnedChild('SIGKILL');
          closure.closed = await waitForOwnedExit();
        }
      }
      closure.exit = exitRecord ?? null;
      t.diagnostic('Owned Host fixture closure: ' + JSON.stringify(closure));
      if (!closure.closed || closure.forced) {
        await fs.writeFile(path.join(root, 'test-cleanup.json'), JSON.stringify(closure, null, 2));
        throw new Error('Host fixture cleanup failed; preserved ' + root);
      }
      await fs.rm(root, {recursive: true, force: true});
    } finally {
      t.signal.removeEventListener('abort', release);
    }
  }, {timeout: 15_000});
  await fs.mkdir(packageRoot, {recursive: true});
  await fs.writeFile(path.join(packageRoot, 'package.json'),
    JSON.stringify({name: 'event-lifetime-fixture', version: '1.0.0', type: 'module'}));
  // A single real Worker stdout write makes the two-frame ordering precondition observable.
  await fs.writeFile(entryPoint,
    'process.stdout.write(' + JSON.stringify(output.map(value => JSON.stringify(value)).join('\n') + '\n') +
    ');\nprocess.stdin.resume();\n');
  await fs.writeFile(preload, `
    import {promises as fs} from 'node:fs';
    import {isMainThread} from 'node:worker_threads';
    import path from 'node:path';
    import {MCPLineFrames} from ${JSON.stringify(framingURL)};
    if (isMainThread) {
      const spoolRoot = ${JSON.stringify(path.join(root, 'staging', 'tmp'))};
      const operation = ${JSON.stringify(barrierOperation)};
      const original = fs[operation], push = MCPLineFrames.prototype.push;
      let batchFrames = 0, held = false, release;
      const gate = new Promise(resolve => { release = resolve; });
      process.on('message', message => {
        if (message?.kind === 'release-replay-barrier') release();
      });
      MCPLineFrames.prototype.push = function(chunk) {
        const frames = push.call(this, chunk);
        batchFrames = frames.length;
        return frames;
      };
      fs[operation] = async function(target, ...args) {
        const ownSpool = typeof target === 'string' &&
          path.dirname(target) === spoolRoot &&
          path.basename(target).startsWith('mcp-output-');
        if (!held && ownSpool) {
          held = true;
          // appendFile completes real persistence before holding its promise;
          // rm is held before unlink so the replay's original boundary stays pending.
          const result = operation === 'appendFile' ? await original.call(this, target, ...args) : undefined;
          process.send({kind: 'replay-barrier-entered', operation, batchFrames});
          await gate;
          return operation === 'appendFile' ? result : original.call(this, target, ...args);
        }
        return original.call(this, target, ...args);
      };
    }
  `);
  child = spawn(process.execPath, ['--import', preload, hostEntry, root, readyPath,
    token, path.join(root, 'host.log'), '0'], {stdio: ['ignore', 'ignore', 'pipe', 'ipc']});
  // Register the actual exit observation immediately, including before readiness.
  childExit = new Promise(resolve => {
    child.once('exit', (code, signal) => {
      exitRecord = {code, signal};
      resolve(true);
    });
  });
  child.stderr.on('data', chunk => { diagnostics += chunk.toString('utf8'); });
  child.on('error', error => { spawnError = error; });
  const barrier = new Promise((resolve, reject) => {
    child.on('message', message => {
      if (message?.kind === 'replay-barrier-entered') resolve(message);
    });
    child.once('exit', () => reject(new Error('Host exited before replay barrier: ' + diagnostics)));
    child.once('error', reject);
  });
  barrier.catch(() => {});
  let port;
  const untilReady = performance.now() + 15_000;
  while (!port) {
    if (spawnError) throw spawnError;
    assert.equal(child.exitCode, null, diagnostics);
    assert.equal(child.signalCode, null, diagnostics);
    assert.ok(performance.now() < untilReady, 'Original Host did not publish readiness: ' + diagnostics);
    try { port = JSON.parse(await fs.readFile(readyPath, 'utf8')).port; }
    catch (error) { if (error.code !== 'ENOENT') throw error; }
    if (!port) await new Promise(resolve => setTimeout(resolve, 10));
  }
  const request = (route, body) => fetch('http://127.0.0.1:' + port + route, {
    method: body === undefined ? 'GET' : 'POST',
    headers: {Authorization: 'Bearer ' + token, 'Content-Type': 'application/json'},
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.any([requests.signal, t.signal, AbortSignal.timeout(20_000)]),
  });
  const post = async (route, body) => {
    const response = await request(route, body);
    assert.equal(response.status, 200, await response.clone().text());
    return response.json();
  };
  const configuration = {serverID: id, packageRoot, entryPoint, arguments: [], environment: {}};
  const started = await post('/v1/servers/' + id + '/start', configuration);
  assert.equal(started.state, 'running');
  const waitForSpool = async () => {
    const spoolRoot = path.join(root, 'staging', 'tmp');
    const deadline = performance.now() + 15_000;
    while (true) {
      const files = await fs.readdir(spoolRoot);
      for (const name of files.filter(value => value.startsWith('mcp-output-'))) {
        if ((await fs.stat(path.join(spoolRoot, name))).size > 0) return;
      }
      assert.ok(performance.now() < deadline, 'Original Worker output did not reach its real spool.');
      await new Promise(resolve => setTimeout(resolve, 10));
    }
  };
  const events = async () => {
    const response = await request('/v1/servers/' + id + '/events?generation=' + started.generation);
    assert.equal(response.status, 200);
    const values = [], frames = new MCPLineFrames();
    let changed, streamFinished = false, streamError;
    const ended = (async () => {
      try {
        for await (const chunk of response.body) {
          for (const bytes of frames.push(Buffer.from(chunk))) {
            const event = JSON.parse(bytes);
            if (event.channel === 'stdout') values.push(JSON.parse(Buffer.from(event.data, 'base64')));
          }
          changed?.();
        }
      } catch (error) { streamError = error; throw error; }
      finally { streamFinished = true; changed?.(); }
    })();
    ended.catch(() => {});
    const count = async wanted => {
      while (values.length < wanted) {
        if (streamError) throw streamError;
        assert.equal(streamFinished, false, 'Event stream ended before original stdout arrived.');
        await new Promise(resolve => { changed = resolve; });
      }
      return values.slice();
    };
    return {values, count, ended, isFinished: () => streamFinished};
  };
  const waitUntilStopping = async () => {
    const deadline = performance.now() + 10_000;
    while (true) {
      const response = await request('/v1/runtime');
      assert.equal(response.status, 200);
      const runtime = await response.json();
      const state = runtime.workers.find(worker => worker.id === id);
      if (state?.generation === started.generation && ['stopping', 'stopped'].includes(state.state)) return;
      assert.ok(performance.now() < deadline, 'Original owner Stop did not enter the held generation.');
      await new Promise(resolve => setTimeout(resolve, 10));
    }
  };
  return {barrier, events, release, waitForSpool, waitUntilStopping,
    stop: () => post('/v1/servers/' + id + '/stop', {generation: started.generation})};
}

test('pending MCP replay reaches natural HTTP EOF when Stop overlaps spool removal', {timeout: 60_000}, async t => {
  const original = [{id: 'before-stop', value: 'שלום 😀'}];
  const f = await fixture(t, 'rm', original);
  await f.waitForSpool();
  const stream = await f.events();
  const held = await f.barrier;
  assert.equal(held.operation, 'rm');
  assert.deepEqual(await stream.count(1), original);
  assert.equal(stream.isFinished(), false, 'Replay must still own an open HTTP response before Stop.');
  const stopped = f.stop();
  stopped.catch(() => {});
  try {
    await f.waitUntilStopping();
    // No client abort is used as success: this resolves only on actual server EOF.
    await stream.ended;
  } finally {
    f.release();
  }
  assert.equal((await stopped).state, 'stopped');
  assert.deepEqual(stream.values, original);
});

test('pending MCP attachment preserves older spool before the next frame in the same Worker batch', {timeout: 60_000}, async t => {
  const original = [{id: 'older-spool', value: 'ראשון'}, {id: 'next-frame', value: 'שני 😀'}];
  const f = await fixture(t, 'appendFile', original);
  const held = await f.barrier;
  assert.equal(held.operation, 'appendFile');
  assert.equal(held.batchFrames, 2, 'Scheduling precondition: two genuine frames in one Worker stdout batch.');
  const stream = await f.events();
  assert.deepEqual(stream.values, []);
  f.release();
  assert.deepEqual(await stream.count(2), original);
  assert.equal((await f.stop()).state, 'stopped');
  await stream.ended;
  assert.deepEqual(stream.values, original);
});
