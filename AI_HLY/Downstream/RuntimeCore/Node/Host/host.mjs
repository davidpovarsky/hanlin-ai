import {compileTypeScript, compileTypeScriptProject} from './typescript-compiler.mjs';
import {resolveMCPPackageRoot} from './mcp-package-generations.mjs';
import { globalNodeModules } from './global-package-state.mjs';
import { ExecutionJobs, resolveNodeCLIEntryPoint } from './execution-jobs.mjs';
import {MCPLineFrames} from './mcp-framing.mjs';
import {StringDecoder} from 'node:string_decoder';
import './fetch-compatibility.mjs';
import { traceRuntimeWarnings } from './warning-diagnostics.mjs';
import http from 'node:http';
import dns from 'node:dns';
if (typeof dns.setDefaultResultOrder === 'function') {
  dns.setDefaultResultOrder('ipv4first');
}
import {
  promises as fs,
  createWriteStream,
  createReadStream,
  realpathSync,
  statSync,
} from 'node:fs';
import path from 'node:path';
import { Worker } from 'node:worker_threads';
import { timingSafeEqual, randomUUID } from 'node:crypto';
import * as nodeModule from 'node:module';

const [root, readyPath, launchToken, logPath, debugFlag] = process.argv.slice(2);
if (!root || !readyPath || !launchToken || !logPath) throw new Error('Missing host launch arguments.');

const runtimeHome = path.join(root, 'runtime', 'home');
const npmCache = path.join(root, 'cache', 'npm');
const npmPrefix = path.join(root, 'runtime', 'npm-prefix');
const npmTemp = path.join(root, 'staging', 'tmp');
const xdgCache = path.join(root, 'cache', 'xdg');
const clientsRoot = path.join(root, 'clients');
const mcpPackagesRoot = path.join(root, 'packages', 'mcp');

await Promise.all([
  path.join(root, 'runtime'),
  path.join(root, 'registry'),
  path.join(root, 'packages'),
  mcpPackagesRoot,
  path.join(root, 'packages', 'node-global'),
  clientsRoot,
  path.join(root, 'staging'),
  path.join(root, 'cache'),
  runtimeHome,
  npmCache,
  npmPrefix,
  npmTemp,
  xdgCache,
].map(directory => fs.mkdir(directory, { recursive: true })));

process.env.HOME = runtimeHome;
process.env.USERPROFILE = runtimeHome;
process.env.TMPDIR = npmTemp;
process.env.TMP = npmTemp;
process.env.TEMP = npmTemp;
process.env.XDG_CACHE_HOME = xdgCache;
process.env.npm_config_cache = npmCache;
process.env.NPM_CONFIG_CACHE = npmCache;
process.env.npm_config_prefix = npmPrefix;
process.env.NPM_CONFIG_PREFIX = npmPrefix;
process.env.npm_config_tmp = npmTemp;
process.env.NPM_CONFIG_TMP = npmTemp;

const npmUserConfig = path.join(root, 'runtime', 'npmrc');
await fs.writeFile(npmUserConfig, [
  `cache=${npmCache}`,
  `prefix=${npmPrefix}`,
  'audit=false',
  'fund=false',
  'ignore-scripts=true',
].join('\n'), { flag: 'w', mode: 0o600 });
process.env.npm_config_userconfig = npmUserConfig;
process.env.NPM_CONFIG_USERCONFIG = npmUserConfig;

const DEBUG = debugFlag === '1';
const modulePolicyHooksAvailable = typeof nodeModule.registerHooks === 'function';
if (!modulePolicyHooksAvailable) {
  throw new Error(`Node ${process.versions.node} does not provide module.registerHooks; RuntimeCore refuses to start unguarded.`);
}
const logStream = createWriteStream(logPath, { flags: 'a' });
diagnostic('runtime_paths_configured', {
  home: runtimeHome,
  npmCache,
  npmPrefix,
  npmTemp,
  startupMilliseconds: Math.round(process.uptime() * 1000),
});

// Package managers and the original shell graph load on their authenticated routes.
// Cold Node startup must publish health without first initializing npm/Yarn;
// durable installs admit their job before waiting for those optional imports.

const workerURL = new URL('./server-worker.mjs', import.meta.url);
const executionWorkerURL = new URL('./execution-worker.mjs', import.meta.url);
const servers = new Map();
const serverRestarts = new Map();
const serverStarts = new Map();
const serverGenerations = new Map();
const executionJobs = new ExecutionJobs({ root: path.join(root, 'jobs', 'node'), workerURL: executionWorkerURL, diagnosticWorkerURL: new URL('./diagnostic-worker.mjs', import.meta.url), globalNodeModules: () => globalNodeModules(root),
  inputInbox:path.join(root,'runtime','node','requests'),validateInput:validateExecutionInput });
await executionJobs.initialize();
const installProgress = new Map();
const maximumBody = 10 * 1024 * 1024;
const gracefulStopTimeoutMilliseconds = 3_000;
const lifecycleCounters = {
  workerCreationCount: 0,
  activeWorkerCount: 0,
  maximumSimultaneousWorkers: 0,
  gracefulStopCount: 0,
  forcedTerminationCount: 0,
  finalizeCount: 0,
};
const lifecycleCountersByServer = new Map();

const server = http.createServer(async (request, response) => {
  try {
    if (!authorized(request)) return json(response, 401, { error: 'Unauthorized' });
    const url = new URL(request.url, 'http://127.0.0.1');
    if (request.method === 'GET' && url.pathname === '/v1/runtime/capabilities') {
      const {runtimeCapabilities} = await import('./runtime-capabilities.mjs');
      return json(response,200,runtimeCapabilities());
    }
    if (request.method === 'GET' && url.pathname === '/health') return json(response, 200, { ok: true, nodeVersion: process.versions.node, protocolVersion: 2, modulePolicyHooksAvailable });
    if (request.method === 'GET' && url.pathname === '/v1/runtime') {
      return json(response, 200, {
        nodeVersion: process.versions.node,
        protocolVersion: 2,
        modulePolicyHooksAvailable,
        workers: [...servers.values()].map(snapshot),
        executions: executionJobs.activeCount,
        lifecycle: lifecycleDiagnostics(),
      });
    }
    if (request.method === 'POST' && url.pathname === '/v1/executions') {
      const body = await readJSON(request);
      const stopTracing = body.environment?.HANLIN_NODE_TRACE_WARNINGS === '1' ? traceRuntimeWarnings() : () => {};
      try {
        return json(response, 200, await executeJavaScript(body));
      } finally {
        stopTracing();
      }
    }
    if (request.method === 'GET' && url.pathname === '/v1/commands/wait') {
      const controller=new AbortController();
      const close=()=>controller.abort();response.once('close',close);
      try {
        const pending=await executionJobs.waitForCommandRequests(controller.signal);
        if(!response.destroyed)json(response,200,pending);
      } finally {response.off('close',close);}
      return;
    }
    if (request.method === 'GET' && url.pathname === '/v1/commands') {
      return json(response, 200, await executionJobs.allCommandRequests());
    }
    const executionCommandFailure = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)\/commands\/([0-9a-f-]+)\/fail$/i);
    if (request.method === 'POST' && executionCommandFailure) {
      const body = await readJSON(request);
      if (typeof body.error !== 'string') throw new Error('Missing adapter error.');
      await executionJobs.failCommand(executionCommandFailure[1].toLowerCase(), executionCommandFailure[2].toLowerCase(), body.error);
      return json(response, 200, { acknowledged: true });
    }
    const executionCommands = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)\/commands$/i);
    if (request.method === 'GET' && executionCommands) {
      return json(response, 200, await executionJobs.commandRequests(executionCommands[1].toLowerCase()));
    }
    const executionPage = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)\/(stdout|stderr)$/i);
    if (request.method === 'GET' && executionPage) {
      const page = await executionJobs.readOutput(executionPage[1].toLowerCase(), executionPage[2], Number(url.searchParams.get('offset') ?? 0), Number(url.searchParams.get('limit') ?? 16_384));
      return json(response, page ? 200 : 404, page ?? { error: 'Execution not found.' });
    }
    const executionStatus = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)$/i);
    if (request.method === 'GET' && executionStatus) {
      const state = executionJobs.snapshot(executionStatus[1].toLowerCase());
      return json(response, state ? 200 : 404, state ?? { error: 'Execution not found.' });
    }
    const executionCancel = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)\/cancel$/i);
    if (request.method === 'POST' && executionCancel) {
      const state = await executionJobs.cancel(executionCancel[1].toLowerCase());
      return json(response, 200, { cancelled: state?.cancellationRequested ?? false });
    }
    const executionInterrupt = url.pathname.match(/^\/v1\/executions\/([0-9a-f-]+)\/interrupt$/i);
    if (request.method === 'POST' && executionInterrupt) {
      const body = await readJSON(request);
      const state = await executionJobs.interrupt(executionInterrupt[1].toLowerCase(), body.reason);
      return json(response, 200, { interruptionRequested: state?.interruptionReason != null });
    }
    if (request.method === 'POST' && url.pathname === '/v1/typescript/compile') {
      return json(response, 200, await compileTypeScript(await readJSON(request), {root}));
    }
    if (request.method === 'POST' && url.pathname === '/v1/typescript/project') {
      return json(response, 200, await compileTypeScriptProject(await readJSON(request)));
    }
    if (request.method === 'GET' && url.pathname === '/v1/packages/node') {
      const {listGlobalPackages} = await import('./global-package-manager.mjs');
      return json(response, 200, { packages: await listGlobalPackages({ root }) });
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/inspect') {
      const body = await readJSON(request);
      const {inspectGlobalPackageRequirements} = await import('./global-package-manager.mjs');
      return json(response, 200, await inspectGlobalPackageRequirements({ root, requirements: body.requirements }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/preview') {
      const body = await readJSON(request);
      const {previewGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await previewGlobalPackage({ root, name: body.name, version: body.version }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/lifecycle/verify') {
      const body = await readJSON(request);
      const {verifyLifecyclePlan} = await import('./lifecycle-planner.mjs');
      return json(response, 200, await verifyLifecyclePlan(body.packageRoot, body.plan));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/install') {
      const body = await readJSON(request);
      const {installGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await installGlobalPackage({ root, name: body.name, version: body.version }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/stage') {
      const body = await readJSON(request);
      const {stageGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await stageGlobalPackage({ root, name: body.name, version: body.version }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/stage-uninstall') {
      const body = await readJSON(request);
      const {stageUninstallGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await stageUninstallGlobalPackage({root,name:body.name}));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/commit') {
      const body = await readJSON(request);
      const {commitGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await commitGlobalPackage({ root, transactionID: body.transactionID }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/rollback') {
      const body = await readJSON(request);
      const {rollbackGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await rollbackGlobalPackage({ root, transactionID: body.transactionID }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/packages/node/uninstall') {
      const body = await readJSON(request);
      const {uninstallGlobalPackage} = await import('./global-package-manager.mjs');
      return json(response, 200, await uninstallGlobalPackage({ root, name: body.name }));
    }
    const installStatusMatch = url.pathname.match(/^\/v1\/install\/status\/([0-9a-f-]+)$/i);
    if (request.method === 'GET' && installStatusMatch) {
      const operationID = installStatusMatch[1].toLowerCase();
      if (!validID(operationID)) return json(response, 400, { error: 'Invalid operation ID' });
      const job=executionJobs.snapshot(operationID);
      let progress=installProgress.get(operationID)??job?.progress??null;
      if(job?.state==='interrupted'&&progress)progress={...progress,terminalError:{code:'interrupted',message:job.error}};
      return json(response, 200, { progress });
    }
    if (request.method === 'POST' && url.pathname === '/v1/install/preview') {
      const body = await readJSON(request);
      const {previewPackage} = await import('./package-installer.mjs');
      return json(response, 200, await previewPackage(body.source, { root, entryPointOverride: body.entryPointOverride }));
    }
    if (request.method === 'POST' && url.pathname === '/v1/install') {
      const control = await readJSON(request);
      const operation = await executionJobs.startOperation({...control,executionID:control.executionID??control.operationID},async({signal,emit,input:body})=>{
        body.operationID=String(body.operationID??body.executionID).toLowerCase();
        if(body.operationID!==body.executionID)throw new Error('Installation operation ID mismatch.');
        const progress=data=>{installProgress.set(body.operationID,data);const written=emit(data);emitGlobal('install',data);return written;};
        await progress({operationID:body.operationID,phase:'resolving',fraction:0});
        try {
          const {installPackage} = await import('./package-installer.mjs');
          signal.throwIfAborted();
          const descriptor = await installPackage({
            root,
            operationID: body.operationID,
            serverID: body.serverID,
            source: body.source,
            entryPointOverride: body.entryPointOverride,
            arguments: body.arguments,
            signal,
            executeLifecycle: async options=>{
              const {executeLifecycleInJobs} = await import('./lifecycle-executor.mjs');
              return executeLifecycleInJobs({...options,jobs:executionJobs,runtimeRoot:root,
                onProgress: detail=>{
                  progress({operationID:body.operationID,phase:'installingDependencies',fraction:0.68,lifecycle:detail});
                }});
            },
            emit: (channel, data) => {
              if (channel === 'install') return progress(data);
              else emitGlobal(channel, data);
            },
          });
          return descriptor;
        } catch (error) {
          error.operationID = body.operationID;
          const prior = installProgress.get(body.operationID);
          progress({
            operationID: body.operationID,
            phase: prior?.phase ?? 'checkingCompatibility',
            fraction: prior?.fraction ?? null,
            terminalError: {
              code: error.code ?? 'install_failed',
              message: redact(error.message),
              findings: error.findings ?? null,
            },
          });
          throw error;
        }
      });
      if(control.detached===true)return json(response,200,operation);
      const completed=await executionJobs.wait(operation.executionID);
      if(completed.state!=='completed')throw new Error(completed.error??completed.result?.stderr??'Installation failed.');
      return json(response,200,completed.result.value);
    }
    if (request.method === 'POST' && url.pathname === '/v1/install/cancel') {
      const body = await readJSON(request);
      await executionJobs.cancel(body.operationID);
      return json(response, 200, { cancelled: true });
    }
    if (request.method === 'POST' && url.pathname === '/v1/install/commit') {
      const body = await readJSON(request);
      const {commitInstall} = await import('./package-installer.mjs');
      await commitInstall({ root, operationID: body.operationID, serverID: body.serverID });
      installProgress.delete(body.operationID);
      return json(response, 200, { committed: true });
    }
    if (request.method === 'POST' && url.pathname === '/v1/install/rollback') {
      const body = await readJSON(request);
      const {rollbackInstall} = await import('./package-installer.mjs');
      await rollbackInstall({ root, operationID: body.operationID, serverID: body.serverID });
      installProgress.delete(body.operationID);
      return json(response, 200, { rolledBack: true });
    }

    const match = url.pathname.match(/^\/v1\/servers\/([0-9a-f-]+)(?:\/(start|stop|restart|stdin|events|logs))?$/i);
    if (!match || !validID(match[1])) return json(response, 404, { error: 'Not found' });
    const id = match[1].toLowerCase();
    const action = match[2];
    if (request.method === 'POST' && action === 'start') {
      const body=await readJSON(request);
      if(body.executionID)return json(response,200,await executionJobs.startOperation(body,
        ({signal,input})=>startServer(id,input,signal)));
      return json(response,200,await startServer(id,body));
    }
    if (request.method === 'POST' && action === 'stop') {
      const body=await readJSON(request);
      assertGeneration(servers.get(id),body.generation);
      return json(response,200,await stopServer(id));
    }
    if (request.method === 'POST' && action === 'restart') {
      return json(response, 200, await restartServer(id, await readJSON(request)));
    }
    if (request.method === 'POST' && action === 'stdin') {
      const body = await readJSON(request);
      if(body.executionID)return json(response,200,await executionJobs.startOperation(body,
        ({signal,input})=>writeServerInput(id,input,signal)));
      return json(response,200,await writeServerInput(id,body));
    }
    if (request.method === 'GET' && action === 'events') return attachEvents(id, request, response);
    if (request.method === 'GET' && action === 'logs') return sendLogs(id, response);
    if (request.method === 'DELETE' && !action) {
      await stopServer(id);
      const directory = safeServerDirectory(id);
      const trash = path.join(root, 'staging', `uninstall-${id}-${Date.now()}`);
      try { await fs.rename(directory, trash); await fs.rm(trash, { recursive: true, force: true }); } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
      return json(response, 200, { deleted: true });
    }
    return json(response, 404, { error: 'Not found' });
  } catch (error) {
    diagnostic('request_failed', { path: request.url, message: redact(error.message) });
    const status=Number.isInteger(error.status)&&error.status>=400&&error.status<=599
      ? error.status:error.name==='AbortError'?499:400;
    if (!response.headersSent) json(response, status, {
      error: redact(error.message),
      operationID: error.operationID ?? null,
      code: error.code ?? null,
    });
    else response.end();
  }
});

server.on('clientError', (err, socket) => {
  if (err.code === 'ECONNRESET' || !socket.writable) {
    socket.destroy();
    return;
  }
  socket.end('HTTP/1.1 400 Bad Request\r\n\r\n');
});

server.listen(0, '127.0.0.1', async () => {
  const address = server.address();
  const ready = { port: address.port, nodeVersion: process.versions.node, protocolVersion: 2, modulePolicyHooksAvailable };
  const temporary = `${readyPath}.tmp`;
  await fs.writeFile(temporary, JSON.stringify(ready), { mode: 0o600 });
  await fs.rename(temporary, readyPath);
  diagnostic('host_ready', { port: address.port, nodeVersion: process.versions.node, modulePolicyHooksAvailable,
    startupMilliseconds: Math.round(process.uptime() * 1000) });
});

function authorized(request) {
  const expected = Buffer.from(`Bearer ${launchToken}`);
  const actual = Buffer.from(request.headers.authorization ?? '');
  return actual.length === expected.length && timingSafeEqual(actual, expected);
}

async function executeJavaScript(body) {
  const header = await executionJobs.start(body);
  if (body.detached === true) return executionJobs.snapshot(header.executionID);
  const completed = await executionJobs.wait(header.executionID);
  if (!completed.result) throw new Error(completed.error ?? 'Execution did not produce a result.');
  return completed.result;
}

async function validateExecutionInput(body) {
  const id = String(body.executionID ?? '').toLowerCase();
  if (!validID(id)) throw new Error('Invalid execution ID.');
  if (body.executionMode != null && !['source', 'cli'].includes(body.executionMode)) throw new Error('Unsupported Node execution mode.');
  const cli = body.executionMode === 'cli';
  if (!cli && typeof body.source !== 'string') throw new Error('JavaScript source is missing.');
  if (!['esm', 'commonjs'].includes(body.moduleKind)) throw new Error('Unsupported JavaScript module kind.');
  // Resolve only an explicit path; an empty input would otherwise select the Host cwd.
  if (typeof body.workspace !== 'string' || body.workspace.length === 0) throw new Error('Execution workspace must be specified.');
  const workspace = path.resolve(body.workspace);
  let stat;
  try {
    stat = await fs.stat(workspace);
  } catch (err) {
    const error = new Error(`Execution workspace does not exist: ${err.message}`);
    error.status = 404;
    throw error;
  }
  if (!stat.isDirectory()) {
    const error = new Error('Execution workspace must be a directory.');
    error.status = 400;
    throw error;
  }
  if (cli) {
    if (typeof body.entryPoint !== 'string' || !path.isAbsolute(body.entryPoint)) throw new Error('CLI entryPoint must be an absolute file path.');
    body.entryPoint = await resolveNodeCLIEntryPoint(body.entryPoint);
    if (body.standardInputPath != null) {
      if (typeof body.standardInputPath !== 'string' || !path.isAbsolute(body.standardInputPath)) throw new Error('CLI stdin must be an absolute file path.');
      body.standardInputPath = await fs.realpath(body.standardInputPath);
      if (!(await fs.stat(body.standardInputPath)).isFile()) throw new Error('CLI stdin must be a regular file.');
    }
  } else rejectUnsafeSource(body.source);
  return {...body,workspace,environment:validatedEnvironment(body.environment)};
}


function validatedEnvironment(value) {
  const output = Object.create(null);
  if (value == null) return output;
  if (typeof value !== 'object' || Array.isArray(value)) throw new Error('Environment must be a dictionary.');
  for (const [name, item] of Object.entries(value)) {
    if ((!name || name.includes('=') || name.includes('\0'))) throw new Error(`Invalid environment name: ${name}`);
    const text = String(item);
    if (text.includes('\0')) throw new Error('Environment values cannot contain a NUL byte.');
    output[name] = text;
  }
  return output;
}

function rejectUnsafeSource(_source) {
  // R12: Removed word blocking. String/comments are not API calls.
}

function startServer(id,configuration,signal) {
  const pending=serverStarts.get(id);
  if(pending)return waitForSignal(pending,signal);
  const operation=startServerImpl(id,configuration,signal);
  serverStarts.set(id,operation);
  operation.finally(()=>{if(serverStarts.get(id)===operation)serverStarts.delete(id);}).catch(()=>{});
  return operation;
}

async function startServerImpl(id, configuration, signal) {
  signal?.throwIfAborted();
  if (configuration.serverID?.toLowerCase() !== id) throw new Error('Server ID mismatch.');
  const existing = servers.get(id);
  if (existing) {
    if (existing.state === 'running') return snapshot(existing);
    if (existing.state === 'starting') {
      await waitForSignal(existing.readyPromise,signal);
      return snapshot(existing);
    }
    if (existing.state === 'stopping') {
      await existing.stopPromise;
      return startServerImpl(id, configuration,signal);
    }
    await finalizeServerState(existing, {
      state: existing.state === 'failed' ? 'failed' : 'stopped',
      reason: 'stale-state-before-start',
    });
  }
  const packageRoot = await resolveMCPPackageRoot(root, id, configuration.packageRoot);
  const requestedEntryPoint = path.resolve(configuration.entryPoint);
  const entryPoint = realpathSync(requestedEntryPoint);
  if (!isInside(packageRoot, entryPoint)) throw new Error('Entry point is outside package root.');
  if (!statSync(entryPoint).isFile()) throw new Error('Entry point is not a regular file.');
  signal?.throwIfAborted();

  const generation = (serverGenerations.get(id) ?? 0) + 1;
  serverGenerations.set(id, generation);
  const ready = deferred();
  const exited = deferred();
  const state = {
    id,
    generation,
    state: 'starting',
    worker: null,
    readyPromise: ready.promise,
    resolveReady: ready.resolve,
    rejectReady: ready.reject,
    exitPromise: exited.promise,
    resolveExit: exited.resolve,
    stopPromise: null,
    finalizePromise: null,
    clients: new Set(),
    eventResponses: new Set(),
    stdoutSpool:path.join(npmTemp,`mcp-output-${id}-${randomUUID()}.ndjson`),
    stdoutTail:Promise.resolve(),
    outputAbort:new AbortController(),
    stdinTail:Promise.resolve(),
    stderr: [],
    frames:new MCPLineFrames(),
    stderrDecoder:new StringDecoder('utf8'),
    startedAt: new Date().toISOString(),
    moduleEdges: [],
    blockedAccesses: [],
    expectedStop: false,
    finalized: false,
    forcedTermination: false,
    stdinEnded: false,
    countedActive: true,
    handlers: {},
  };
  const worker = new Worker(workerURL, {
    workerData: { serverID: id, packageRoot, entryPoint, environment: validatedEnvironment(configuration.environment) },
    argv: Array.isArray(configuration.arguments) ? configuration.arguments : [],
    // Server values are applied after loading the wrapper, never as bootstrap
    // NODE_OPTIONS. The Host's launch identity/configuration stays immutable.
    env: { ...executionJobs.workerEnvironment, HANLIN_MCP_SERVER_ID: id },
    // Retain Node's default FD ownership tracking; never conceal regressions.
    stdin: true,
    stdout: true,
    stderr: true,
  });
  state.worker = worker;
  servers.set(id, state);
  lifecycleCounters.workerCreationCount += 1;
  lifecycleCounters.activeWorkerCount += 1;
  lifecycleCounters.maximumSimultaneousWorkers = Math.max(
    lifecycleCounters.maximumSimultaneousWorkers,
    lifecycleCounters.activeWorkerCount,
  );
  const serverCounters = lifecycleCountersByServer.get(id) ?? {
    workerCreationCount: 0,
    activeWorkerCount: 0,
    maximumSimultaneousWorkers: 0,
    gracefulStopCount: 0,
    forcedTerminationCount: 0,
    finalizeCount: 0,
  };
  serverCounters.workerCreationCount += 1;
  serverCounters.activeWorkerCount += 1;
  serverCounters.maximumSimultaneousWorkers = Math.max(
    serverCounters.maximumSimultaneousWorkers,
    serverCounters.activeWorkerCount,
  );
  lifecycleCountersByServer.set(id, serverCounters);
  state.handlers.stdout = chunk => handleStdout(state, chunk);
  state.handlers.stderr = chunk => {
    const message = redact(state.stderrDecoder.write(chunk));
    state.stderr.push(message);
    if (state.stderr.length > 500) state.stderr.shift();
    emit(state, 'stderr', { text: message });
  };
  state.handlers.message = message => {
    if (message?.type === 'module-edge') state.moduleEdges.push(message);
    if (message?.type === 'policy-blocked') state.blockedAccesses.push(message);
    if (message?.type === 'loaded' && state.state === 'starting') {
      state.state = 'running';
      state.resolveReady();
      emit(state, 'lifecycle', {
        event: 'server-ready',
        generation: state.generation,
        modulePolicyHooksAvailable: message.modulePolicyHooksAvailable === true,
      });
    }
  };
  state.handlers.error = error => {
    if (state.state === 'stopping') {
      diagnostic('server_error_during_stop', {
        serverID: state.id,
        generation: state.generation,
        message: redact(error.message),
      });
      return;
    }
    state.state = 'failed';
    state.rejectReady(error);
    emit(state, 'lifecycle', { event: 'error', message: redact(error.message) });
  };
  state.handlers.exit = code => {
    state.resolveExit({ code });
    if (state.state === 'starting') {
      state.rejectReady(new Error(`Server worker exited during startup with code ${code}.`));
    }
    void handleWorkerExit(state, code);
  };
  worker.stdout.on('data', state.handlers.stdout);
  worker.stderr.on('data', state.handlers.stderr);
  worker.on('message', state.handlers.message);
  worker.on('error', state.handlers.error);
  worker.on('exit', state.handlers.exit);

  const abort=()=>{void stopServerState(state,{expectedStop:true});};
  signal?.addEventListener('abort',abort,{once:true});
  if(signal?.aborted)abort();
  try {
    await state.readyPromise;
    signal?.throwIfAborted();
    return snapshot(state);
  } catch (error) {
    await stopServerState(state, {
      expectedStop: false,
      forceAfterTimeout: true,
      failure: error,
    });
    throw error;
  } finally {signal?.removeEventListener('abort',abort);}
}

async function stopServer(id) {
  const state = servers.get(id);
  if (!state) return stoppedSnapshot(id);
  return stopServerState(state, { expectedStop: true });
}

function stopServerState(state, options = {}) {
  if (state.stopPromise) return state.stopPromise;
  state.stopPromise = (async () => {
    state.rejectReady(new Error('Server startup was stopped by its owner.'));
    state.expectedStop ||= options.expectedStop === true;
    state.state = 'stopping';
    emit(state, 'lifecycle', {
      event: 'stopping',
      generation: state.generation,
      reason: options.failure ? redact(options.failure.message) : null,
    });
    finishEventClients(state, 'stopping');
    state.outputAbort.abort();
    if (!state.stdinEnded) {
      state.stdinEnded = true;
      try { state.worker.stdin?.end(); } catch (error) {
        diagnostic('server_stdin_end_failed', {
          serverID: state.id,
          generation: state.generation,
          message: redact(error.message),
        });
      }
    }

    let exitResult = options.forceImmediately
      ? null
      : await settleWithin(state.exitPromise, gracefulStopTimeoutMilliseconds);
    if (!exitResult && state.worker.threadId !== -1 && !state.forcedTermination) {
      state.forcedTermination = true;
      lifecycleCounters.forcedTerminationCount += 1;
      lifecycleCountersByServer.get(state.id).forcedTerminationCount += 1;
      let termination;
      try {
        termination = state.worker.terminate();
      } catch (error) {
        diagnostic('server_terminate_failed', {
          serverID: state.id,
          generation: state.generation,
          message: redact(error.message),
        });
      }
      if (termination) {
        exitResult = await settleWithin(
          Promise.race([
            state.exitPromise,
            termination.then(code => ({ code })),
          ]),
          gracefulStopTimeoutMilliseconds,
        ).catch(error => {
          diagnostic('server_terminate_failed', {
            serverID: state.id,
            generation: state.generation,
            message: redact(error.message),
          });
          return null;
        });
      }
      if (!exitResult) {
        state.worker.unref();
        diagnostic('server_termination_timeout', {
          serverID: state.id,
          generation: state.generation,
          timeoutMilliseconds: gracefulStopTimeoutMilliseconds,
        });
      }
    } else if (exitResult && state.expectedStop) {
      lifecycleCounters.gracefulStopCount += 1;
      lifecycleCountersByServer.get(state.id).gracefulStopCount += 1;
    }

    const result = {
      state: state.expectedStop ? 'stopped' : 'failed',
      code: exitResult?.code ?? null,
      reason: options.failure ? redact(options.failure.message) : null,
    };
    await finalizeServerState(state, result);
    return stoppedSnapshot(state.id, state.generation, result.state);
  })();
  return state.stopPromise;
}

function restartServer(id, configuration) {
  const existing = serverRestarts.get(id);
  if (existing) return existing;
  const operation = (async () => {
    await stopServer(id);
    return startServer(id, configuration);
  })();
  serverRestarts.set(id, operation);
  operation.finally(() => {
    if (serverRestarts.get(id) === operation) serverRestarts.delete(id);
  }).catch(() => {});
  return operation;
}

async function handleWorkerExit(state, code) {
  await state.stdoutTail;
  const expected = state.expectedStop || state.state === 'stopping';
  const resultState = expected ? 'stopped' : (code === 0 ? 'stopped' : 'failed');
  emit(state, 'lifecycle', {
    event: 'exit',
    code,
    generation: state.generation,
    expected,
  });
  await finalizeServerState(state, { state: resultState, code, reason: 'worker-exit' });
}

function finalizeServerState(state, result) {
  if (state.finalizePromise) return state.finalizePromise;
  state.finalizePromise = (async () => {
    state.finalized = true;
    state.state = result.state;
    state.rejectReady(new Error(result.reason ?? `Server worker finalized as ${result.state}.`));
    finishEventClients(state, result.state);
    state.outputAbort.abort();
    await state.stdoutTail;
    await fs.rm(state.stdoutSpool,{force:true});
    state.stderr = [];
    if (state.handlers.stdout) state.worker.stdout?.off('data', state.handlers.stdout);
    if (state.handlers.stderr) state.worker.stderr?.off('data', state.handlers.stderr);
    if (state.handlers.message) state.worker.off('message', state.handlers.message);
    if (state.handlers.error) state.worker.off('error', state.handlers.error);
    if (state.handlers.exit) state.worker.off('exit', state.handlers.exit);
    if (state.countedActive) {
      state.countedActive = false;
      lifecycleCounters.activeWorkerCount = Math.max(0, lifecycleCounters.activeWorkerCount - 1);
      const serverCounters = lifecycleCountersByServer.get(state.id);
      serverCounters.activeWorkerCount = Math.max(0, serverCounters.activeWorkerCount - 1);
    }
    lifecycleCounters.finalizeCount += 1;
    lifecycleCountersByServer.get(state.id).finalizeCount += 1;
    if (servers.get(state.id) === state) servers.delete(state.id);
    diagnostic('server_finalized', {
      serverID: state.id,
      generation: state.generation,
      state: result.state,
      forcedTermination: state.forcedTermination,
      code: result.code ?? null,
    });
  })();
  return state.finalizePromise;
}

function handleStdout(state, chunk) {
  if (state.finalized) return;
  state.worker.stdout.pause();
  state.stdoutTail=state.stdoutTail.then(async()=>{
    for(const bytes of state.frames.push(chunk)) {
      try{JSON.parse(bytes.toString('utf8'));}
      catch{emit(state,'diagnostic',{message:redact(bytes.toString('utf8'))});continue;}
      const line=JSON.stringify({channel:'stdout',serverID:state.id,generation:state.generation,data:bytes.toString('base64')})+'\n';
      if(!state.clients.size)await fs.appendFile(state.stdoutSpool,line,{mode:0o600});
      else {
        const delivered=await Promise.all([...state.clients].map(response=>writeEvent(response,line,state.outputAbort.signal)));
        if(!delivered.some(Boolean)&&!state.outputAbort.signal.aborted)await fs.appendFile(state.stdoutSpool,line,{mode:0o600});
      }
    }
  }).catch(error=>{
    if(!state.outputAbort.signal.aborted)void stopServerState(state,{failure:error,expectedStop:false,forceImmediately:true});
  }).finally(()=>{if(!state.finalized)state.worker.stdout.resume();});
}

function attachEvents(id, request, response) {
  const state = servers.get(id);
  const expected=new URL(request.url,'http://127.0.0.1').searchParams.get('generation');
  assertGeneration(state,expected==null?null:Number(expected));
  response.writeHead(200, { 'Content-Type': 'application/x-ndjson', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
  if (!state) { response.write(`${JSON.stringify({ channel: 'lifecycle', event: 'stopped' })}\n`); return response.end(); }
  // Own every admitted response before replay can yield. Live stdout delivery
  // remains separate so newer frames cannot overtake the disconnected spool.
  state.eventResponses.add(response);
  response.once('close', () => {
    state.clients.delete(response);
    state.eventResponses.delete(response);
  });
  response.write(`${JSON.stringify({ channel: 'lifecycle', event: state.state,generation:state.generation })}\n`);
  if (response.destroyed || response.writableEnded || state.state === 'stopping' || state.finalized || state.outputAbort.signal.aborted) {
    finishEventResponse(state, response, state.state);
    return;
  }
  // Serialize attachment with stdout. Disconnected output is private temporary
  // transport storage, never an evicting memory queue or a second runtime.
  state.stdoutTail=state.stdoutTail.then(async()=>{
    if(response.destroyed||response.writableEnded||state.state==='stopping'||state.finalized||state.outputAbort.signal.aborted) {
      finishEventResponse(state,response,state.state);
      return;
    }
    try {
      for await(const chunk of createReadStream(state.stdoutSpool)) {
        if(!await writeEvent(response,chunk,state.outputAbort.signal)) {
          finishEventResponse(state,response,state.state);
          return;
        }
      }
      await fs.rm(state.stdoutSpool,{force:true});
    } catch(error){if(error.code!=='ENOENT')throw error;}
    if(response.destroyed||response.writableEnded||state.state==='stopping'||state.finalized||state.outputAbort.signal.aborted) {
      finishEventResponse(state,response,state.state);
      return;
    }
    state.clients.add(response);
  }).catch(error=>{
    state.clients.delete(response);
    state.eventResponses.delete(response);
    response.destroy(error);
  });
}

function finishEventResponse(state, response, event) {
  state.clients.delete(response);
  state.eventResponses.delete(response);
  if (!response.destroyed && !response.writableEnded) {
    response.write(`${JSON.stringify({
      channel: 'lifecycle',
      serverID: state.id,
      generation: state.generation,
      event,
      timestamp: new Date().toISOString(),
    })}\n`);
    response.end();
  }
}

function finishEventClients(state, event) {
  for (const response of state.eventResponses) finishEventResponse(state, response, event);
  state.clients.clear();
  state.eventResponses.clear();
}

function emit(state, channel, payload) {
  const line = `${JSON.stringify({ channel, serverID: state.id, timestamp: new Date().toISOString(), ...payload })}\n`;
  for (const response of state.clients) response.write(line);
  if (channel !== 'stdout') diagnostic(`server_${channel}`, { serverID: state.id, ...payload });
}

function emitGlobal(channel, payload) { diagnostic(channel, payload); }

function assertGeneration(state,generation) {
  if(generation!=null&&(!Number.isSafeInteger(generation)||state?.generation!==generation))
    throw Object.assign(new Error('The MCP server generation has changed.'),{status:409});
}

async function writeServerInput(id,body,signal) {
  const state=servers.get(id);
  if(!state?.worker.stdin||state.state!=='running')throw Object.assign(new Error('Server is not running'),{status:409});
  assertGeneration(state,body.generation);
  if(typeof body.data!=='string')throw new Error('MCP stdin requires base64 data.');
  const data=Buffer.from(body.data,'base64');
  if(data.toString('base64')!==body.data)throw new Error('Invalid base64 MCP input.');
  // Reserve the stream position before yielding. Cancelling one queued request
  // never lets a later frame overtake an earlier write or kills another chat.
  const previous=state.stdinTail;
  let release;
  const slot=new Promise(resolve=>{release=resolve;});
  state.stdinTail=previous.then(()=>slot);
  try {
    await waitForSignal(previous,signal);
    signal?.throwIfAborted();
    assertGeneration(servers.get(id),state.generation);
    if(state.stdinEnded)throw new Error('MCP stdin is closed.');
    await new Promise((resolve,reject)=>state.worker.stdin.write(data,error=>error?reject(error):resolve()));
    return {accepted:data.length,generation:state.generation};
  } finally {release();}
}

function waitForSignal(promise,signal) {
  if(!signal)return promise;
  signal.throwIfAborted();
  let abort;
  const cancelled=new Promise((_,reject)=>{abort=()=>reject(signal.reason);signal.addEventListener('abort',abort,{once:true});});
  return Promise.race([promise,cancelled]).finally(()=>signal.removeEventListener('abort',abort));
}

function writeEvent(response,data,signal) {
  if(response.destroyed||response.writableEnded||signal.aborted)return Promise.resolve(false);
  return new Promise(resolve=>{
    const finish=ok=>{
      response.off('drain',drained);response.off('close',closed);response.off('error',closed);
      signal.removeEventListener('abort',closed);resolve(ok);
    };
    const drained=()=>finish(true),closed=()=>finish(false);
    response.once('drain',drained);response.once('close',closed);response.once('error',closed);
    signal.addEventListener('abort',closed,{once:true});
    if(response.write(data))finish(true);
  });
}

async function sendLogs(id, response) {
  const state = servers.get(id);
  json(response, 200, { lines: state?.stderr ?? [] });
}

function snapshot(state) {
  return {
    id: state.id,
    generation: state.generation,
    state: state.state,
    startedAt: state.startedAt,
    modulePolicyHooksAvailable,
    resolvedModuleCount: state.moduleEdges.length,
    blockedAccesses: state.blockedAccesses,
    forcedTermination: state.forcedTermination,
  };
}

function stoppedSnapshot(id, generation = serverGenerations.get(id) ?? 0, state = 'stopped') {
  return {
    id,
    generation,
    state,
    startedAt: null,
    modulePolicyHooksAvailable,
    resolvedModuleCount: 0,
    blockedAccesses: [],
    forcedTermination: false,
  };
}

function lifecycleDiagnostics() {
  const activeByServer = Object.fromEntries(
    [...servers.entries()].map(([id, state]) => [id, {
      generation: state.generation,
      state: state.state,
      activeWorkerCount: state.finalized ? 0 : 1,
    }]),
  );
  return {
    ...lifecycleCounters,
    activeByServer,
    byServer: Object.fromEntries(lifecycleCountersByServer),
  };
}

function withTimeout(promise, milliseconds, message) {
  let timer;
  return Promise.race([
    promise,
    new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error(message)), milliseconds);
    }),
  ]).finally(() => clearTimeout(timer));
}

function settleWithin(promise, milliseconds) {
  let timer;
  return Promise.race([
    promise,
    new Promise(resolve => {
      timer = setTimeout(() => resolve(null), milliseconds);
    }),
  ]).finally(() => clearTimeout(timer));
}

function deferred() {
  let resolve;
  let reject;
  let settled = false;
  const promise = new Promise((accept, decline) => {
    resolve = value => {
      if (!settled) {
        settled = true;
        accept(value);
      }
    };
    reject = error => {
      if (!settled) {
        settled = true;
        decline(error);
      }
    };
  });
  return { promise, resolve, reject };
}

async function readJSON(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > maximumBody) throw new Error('Request body is too large.');
    chunks.push(chunk);
  }
  if (!chunks.length) return {};
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}

function json(response, status, value) {
  if (response.writableEnded || response.destroyed) return;
  try {
    const body = JSON.stringify(value);
    response.writeHead(status, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body), 'Cache-Control': 'no-store' });
    response.end(body);
  } catch (error) {
    diagnostic('json_write_error', { message: redact(error.message) });
  }
}

function validID(value) { return /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value); }
function safeServerDirectory(id) { if (!validID(id)) throw new Error('Invalid server ID.'); return path.resolve(mcpPackagesRoot, id); }
function isInside(parent, child) { const relative = path.relative(path.resolve(parent), path.resolve(child)); return relative !== '..' && !relative.startsWith(`..${path.sep}`) && !path.isAbsolute(relative); }
function redact(value = '') { return String(value).replace(/(authorization|bearer|token|api[_-]?key|secret|password|cookie)\s*[:=]?\s*[^\s,;]+/gi, '$1=<redacted>'); }
function diagnostic(event, fields = {}) {
  const safeFields = Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, redact(typeof value === 'string' ? value : JSON.stringify(value))]));
  const line = JSON.stringify({ timestamp: new Date().toISOString(), event, fields: safeFields });
  logStream.write(`${line}\n`);
  if (DEBUG) process.stderr.write(`${event}\n`);
}

process.on('uncaughtException', error => diagnostic('uncaught_exception', { message: redact(error.message) }));
process.on('unhandledRejection', error => diagnostic('unhandled_rejection', { message: redact(error?.message ?? error) }));
