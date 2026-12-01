import {Readable} from 'node:stream';
import {promises as fs,createReadStream} from 'node:fs';
import {requestNativeCommand,nativeCommandConnected} from './runtime-command-client.mjs';

/** Explicit finite-command API. No ChildProcess, PID, TTY or IPC emulation. */
export function capabilities() {
  return Object.freeze({
    version:1,
    finiteCommandsConnected:nativeCommandConnected(),
    engines:['node','python','linked-bsd'],
    input:'finite-stream-or-file', output:'durable-files',
    cancellation:'owning-parent-job',
    operatingSystemProcess:false, pid:false, tty:false, ipc:false,
  });
}

/** Returns the actual native exit code, execution ID and full output paths.
 * A nonzero exit is data; an unavailable adapter/disconnected owner is an error.
 */
export async function runCommand(command,args=[],options={}) {
  if(typeof command!=='string'||!command||command.includes('\0')||!Array.isArray(args)||!args.every(value=>typeof value==='string'&&!value.includes('\0'))) {
    throw new TypeError('runCommand requires a command and an array of NUL-free string arguments.');
  }
  if(!options||typeof options!=='object'||Array.isArray(options))throw new TypeError('Command options must be an object.');
  for(const key of Object.keys(options)) {
    if(!['cwd','env','stdin','stdinFile'].includes(key))throw new TypeError(`Unsupported native-command option: ${key}. Parent-job cancellation is available; process signals and IPC are not emulated.`);
  }
  if(!capabilities().finiteCommandsConnected) {
    throw Object.assign(new Error('No native command receipt port is attached to this Worker. Persistent MCP servers do not inherit a chat job owner. Use a managed execution job or an explicitly configured owner server.'), {code:'HANLIN_NATIVE_COMMAND_ADAPTER_UNAVAILABLE'});
  }
  const cwd=options.cwd??process.cwd(),environment=options.env??{...process.env};
  if(typeof cwd!=='string'||!cwd||cwd.includes('\0'))throw new TypeError('cwd must be a nonempty NUL-free path string.');
  if(!environment||typeof environment!=='object'||Array.isArray(environment)||
    !Object.entries(environment).every(([name,value])=>name.length>0&&!name.includes('=')&&!name.includes('\0')&&typeof value==='string'&&!value.includes('\0'))) {
    throw new TypeError('Environment names must be OS-valid and values must be NUL-free strings.');
  }
  if(options.stdin!=null&&options.stdinFile!=null)throw new TypeError('Choose stdin or stdinFile, not both.');
  let input=options.stdin;
  if(options.stdinFile!=null) {
    if(typeof options.stdinFile!=='string'||options.stdinFile.includes('\0'))throw new TypeError('stdinFile must be a file path.');
    const file=await fs.realpath(options.stdinFile);
    if(!(await fs.stat(file)).isFile())throw new TypeError('stdinFile must name a regular file.');
    input=createReadStream(file);
  } else if(typeof input==='string'||Buffer.isBuffer(input))input=Readable.from([input]);
  else if(ArrayBuffer.isView(input))input=Readable.from([Buffer.from(input.buffer,input.byteOffset,input.byteLength)]);
  return requestNativeCommand({command,arguments:args,cwd,environment,stdin:input});
}

export function openOutput(receipt,channel='stdout') {
  if(!['stdout','stderr'].includes(channel))throw new TypeError('Output channel must be stdout or stderr.');
  const file=receipt?.[channel+'Path'];
  if(typeof file!=='string')throw new TypeError('The actual command receipt has no output file for this channel.');
  return createReadStream(file);
}


/** Native Apple services through the original per-execution command port.
 * Available in broker-managed Node/TypeScript jobs; no extra MiniApp is created.
 * Missing account, permission, hardware or parent scope remains a native error.
 */
export const apple = Object.freeze({
  async invoke(operationID, parameters = {}, options = {}) {
    if (typeof operationID !== 'string' || !operationID || operationID.includes('\0'))
      throw new TypeError('Apple operationID must be a nonempty string.');
    if (!parameters || typeof parameters !== 'object' || Array.isArray(parameters))
      throw new TypeError('Apple parameters must be an object.');
    if (!options || typeof options !== 'object' || Array.isArray(options)
        || Object.keys(options).some(key => key !== 'schemaRevision'))
      throw new TypeError('Apple options accept only schemaRevision.');
    const schemaRevision = options.schemaRevision ?? 1;
    if (!Number.isSafeInteger(schemaRevision) || schemaRevision < 1)
      throw new TypeError('Apple schemaRevision must be a positive integer.');
    return invokeHostTransport('apple.invoke', {operationID, parameters, schemaRevision});
  },
  async catalog(query = {}) {
    if (!query || typeof query !== 'object' || Array.isArray(query))
      throw new TypeError('Apple catalog query must be an object.');
    return invokeHostTransport('apple.catalog', query);
  },
});

/** Access is issued to the original execution by its Session; JSON cannot choose an owner. */
export const workspace = Object.freeze({
  async invoke(command) {
    if (!command || typeof command !== 'object' || Array.isArray(command))
      throw new TypeError('Workspace command must be a JSON object.');
    return invokeHostTransport('agent.workspace', command);
  },
});

async function invokeHostTransport(operation, payload) {
  validateAppleJSON(payload);
  const encoded = JSON.stringify(payload);
  const isApple = operation.startsWith('apple.');
  const receipt = await runCommand(isApple ? 'hanlin-apple' : 'hanlin-host', [operation, encoded]);
  if (receipt.exitCode !== 0) {
    const detail = receipt.stderrPath ? await fs.readFile(receipt.stderrPath, 'utf8').catch(() => 'Native error receipt is unavailable.') : 'No native error receipt.';
    const failure = Object.assign(new Error(detail.trim()), {
      code: isApple ? 'HANLIN_APPLE_API_FAILED' : 'HANLIN_HOST_API_FAILED', commandID: receipt.commandID,
      parentExecutionID: receipt.parentExecutionID, exitCode: receipt.exitCode,
      requiresReconciliation: receipt.requiresReconciliation === true,
      stdoutPath: receipt.stdoutPath, stderrPath: receipt.stderrPath,
    });
    if (failure.requiresReconciliation && typeof receipt.stdoutPath === 'string') {
      // A native effect was acknowledged before its durable receipt failed.
      // Keep the response (or its unavailable path); never replay the command.
      try { failure.nativeResult = JSON.parse(await fs.readFile(receipt.stdoutPath, 'utf8')); }
      catch (error) { failure.nativeResultReadError = String(error); }
    }
    throw failure;
  }
  if (typeof receipt.stdoutPath !== 'string') throw new Error('Host API returned no native result artifact.');
  return JSON.parse(await fs.readFile(receipt.stdoutPath, 'utf8'));
}

function validateAppleJSON(value, ancestors = new Set()) {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new TypeError('Apple payload requires finite JSON numbers.');
    return;
  }
  if (typeof value !== 'object' || Object.prototype.toString.call(value) !== '[object Object]' && !Array.isArray(value)
      || typeof value.toJSON === 'function')
    throw new TypeError('Apple payload must contain only plain JSON objects and values.');
  if (ancestors.has(value)) throw new TypeError('Apple payload cannot contain a JSON cycle.');
  ancestors.add(value);
  for (const item of Array.isArray(value) ? value : Object.values(value)) validateAppleJSON(item, ancestors);
  ancestors.delete(value);
}
