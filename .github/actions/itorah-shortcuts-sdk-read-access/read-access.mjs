import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

export const SDK_HTTPS_URL = 'https://github.com/davidpovarsky/iTorahShortcutsKit';
export const SDK_SSH_ALIAS = 'hanlin-itorah-shortcuts-sdk';
export const AUTH_DIRECTORY_VARIABLE = 'ITORAH_SHORTCUTS_SDK_AUTH_DIRECTORY';
export const STATE_DIRECTORY_VARIABLE = 'itorahSdkReadDirectory';
export const DIRECTORY_PREFIX = 'hanlin-itorah-sdk-read-';
// GitHub's published Ed25519 host key; changes require a reviewed source update.
// https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
export const GITHUB_KNOWN_HOST = 'github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl\n';
export const GITHUB_HOST_FINGERPRINT = 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU';
const MODULE_PATH = fileURLToPath(import.meta.url);
const READ_COMMANDS = new Set([
  "git-upload-pack 'davidpovarsky/iTorahShortcutsKit'",
  "git-upload-pack 'davidpovarsky/iTorahShortcutsKit.git'",
  "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'",
  "git-upload-pack '/davidpovarsky/iTorahShortcutsKit.git'",
]);

// Both targets use this one transport, custody and post-cleanup implementation.
// The original SDK namespace is retained for compatibility; only one target may
// be configured in a job, enforced by the original transport-conflict checks.
const TARGET_VARIABLE = 'HANLIN_PRIVATE_DEPENDENCY_READ_TARGET';
const READ_TARGETS = Object.freeze({
  'itorah-shortcuts-sdk': Object.freeze({
    name: 'itorah-shortcuts-sdk',
    httpsURL: SDK_HTTPS_URL,
    sshAlias: SDK_SSH_ALIAS,
    repository: 'davidpovarsky/iTorahShortcutsKit',
    secretName: 'ITORAH_SHORTCUTS_SDK_READ_KEY',
    readCommands: READ_COMMANDS,
    configuredMessage: 'Configured Git read transport for the pinned iTorahShortcutsKit repository.',
  }),
  'task-visualization-kit': Object.freeze({
    name: 'task-visualization-kit',
    httpsURL: 'https://github.com/davidpovarsky/task-visualization-kit',
    sshAlias: 'hanlin-task-visualization-kit',
    repository: 'davidpovarsky/task-visualization-kit',
    secretName: 'TASK_VISUALIZATION_KIT_READ_KEY',
    readCommands: new Set([
      "git-upload-pack 'davidpovarsky/task-visualization-kit'",
      "git-upload-pack 'davidpovarsky/task-visualization-kit.git'",
      "git-upload-pack '/davidpovarsky/task-visualization-kit'",
      "git-upload-pack '/davidpovarsky/task-visualization-kit.git'",
    ]),
    configuredMessage: 'Configured Git read transport for the pinned TaskVisualizationKit repository.',
  }),
});

function fail(code) {
  const error = new Error(code);
  error.name = 'SDKReadAccessError';
  throw error;
}

function readTarget(name = 'itorah-shortcuts-sdk') {
  const selected = name === '' ? 'itorah-shortcuts-sdk' : name;
  if (typeof selected !== 'string' || !Object.hasOwn(READ_TARGETS, selected)) {
    fail('SDK_READ_ACCESS_TARGET_REJECTED');
  }
  return READ_TARGETS[selected];
}

function singleLine(value) {
  if (typeof value !== 'string' || /[\0\r\n]/.test(value)) fail('SDK_READ_ACCESS_INVALID_PATH_OR_ENVIRONMENT');
  return value;
}

function shellQuote(value) {
  return "'" + singleLine(value).replaceAll("'", "'\\''") + "'";
}

export function verifyPublishedHostKey() {
  const fields = GITHUB_KNOWN_HOST.trim().split(' ');
  const digest = crypto.createHash('sha256').update(Buffer.from(fields[2], 'base64')).digest('base64').replace(/=+$/, '');
  if (fields[0] !== 'github.com' || fields[1] !== 'ssh-ed25519'
      || 'SHA256:' + digest !== GITHUB_HOST_FINGERPRINT) fail('SDK_READ_ACCESS_HOST_KEY_MISMATCH');
}

function inheritedConfigCount(env) {
  const raw = env.GIT_CONFIG_COUNT === undefined ? '0' : env.GIT_CONFIG_COUNT;
  if (!/^(0|[1-9][0-9]*)$/.test(raw) || Number(raw) > 128) fail('SDK_READ_ACCESS_INVALID_GIT_CONFIG_COUNT');
  const count = Number(raw);
  for (let index = 0; index < count; index += 1) {
    if (env['GIT_CONFIG_KEY_' + index] === undefined || env['GIT_CONFIG_VALUE_' + index] === undefined) {
      fail('SDK_READ_ACCESS_INCOMPLETE_INHERITED_GIT_CONFIG');
    }
  }
  return count;
}

export function assertDefaultSSHConfiguration(env, invoke = spawnSync) {
  for (const name of ['core.sshCommand', 'ssh.variant']) {
    const result = invoke('git', ['config', '--get', name], {
      env, encoding: 'utf8', timeout: 3000, maxBuffer: 65536,
    });
    if (result.error || result.signal || (result.status !== 0 && result.status !== 1)) {
      fail('SDK_READ_ACCESS_GIT_CONFIG_QUERY_FAILED');
    }
    if (result.status === 0 && name === 'core.sshCommand' && result.stdout.trim()) {
      fail('SDK_READ_ACCESS_EXISTING_SSH_COMMAND');
    }
    if (result.status === 0 && name === 'ssh.variant' && result.stdout.trim() !== 'ssh') {
      fail('SDK_READ_ACCESS_EXISTING_SSH_VARIANT');
    }
  }
}

function runnerDirectory(env) {
  if (!env.RUNNER_TEMP || !path.isAbsolute(singleLine(env.RUNNER_TEMP))) fail('SDK_READ_ACCESS_RUNNER_TEMP_REQUIRED');
  return fs.realpathSync(env.RUNNER_TEMP);
}

function commandFile(env, name) {
  const filename = env[name];
  if (!filename || !path.isAbsolute(singleLine(filename))) fail('SDK_READ_ACCESS_ACTION_COMMAND_FILE_REQUIRED');
  const stat = fs.lstatSync(filename);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.uid !== process.getuid()) {
    fail('SDK_READ_ACCESS_ACTION_COMMAND_FILE_INVALID');
  }
  return filename;
}

function ownDirectory(directory, env, allowAbsent = false) {
  if (!directory || !path.isAbsolute(singleLine(directory))) fail('SDK_READ_ACCESS_OWNED_DIRECTORY_REQUIRED');
  const parent = runnerDirectory(env);
  if (path.dirname(directory) !== parent || !path.basename(directory).startsWith(DIRECTORY_PREFIX)
      || !/^[a-zA-Z0-9]+$/.test(path.basename(directory).slice(DIRECTORY_PREFIX.length))) {
    fail('SDK_READ_ACCESS_DIRECTORY_SCOPE_MISMATCH');
  }
  let stat;
  try {
    stat = fs.lstatSync(directory);
  } catch (error) {
    if (allowAbsent && error.code === 'ENOENT') return false;
    throw error;
  }
  if (!stat.isDirectory() || stat.isSymbolicLink() || stat.uid !== process.getuid()
      || (stat.mode & 0o777) !== 0o700) fail('SDK_READ_ACCESS_DIRECTORY_IDENTITY_MISMATCH');
  return true;
}

function ownFile(filename) {
  const stat = fs.lstatSync(filename);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.uid !== process.getuid()
      || stat.nlink !== 1 || (stat.mode & 0o777) !== 0o600) fail('SDK_READ_ACCESS_FILE_IDENTITY_MISMATCH');
}

export function setup(env = process.env, inspectSSH = assertDefaultSSHConfiguration) {
  const target = readTarget(env.INPUT_TARGET);
  const supplied = env.INPUT_READ_KEY;
  if (typeof supplied !== 'string' || supplied.length === 0) {
    fail('SDK_READ_KEY_MISSING: approved ' + target.secretName + ' secret is required');
  }
  if (Buffer.byteLength(supplied, 'utf8') > 16384 || supplied.includes('\0')) fail('SDK_READ_KEY_FORMAT_INVALID');
  const key = supplied.replace(/\r\n/g, '\n').trim() + '\n';
  if (!/^-----BEGIN OPENSSH PRIVATE KEY-----\n[A-Za-z0-9+/=\n]+\n-----END OPENSSH PRIVATE KEY-----\n$/.test(key)) {
    fail('SDK_READ_KEY_FORMAT_INVALID');
  }
  // Never export or save the private input in GITHUB_ENV, GITHUB_STATE or a log.
  const cleanEnv = { ...env };
  delete cleanEnv.INPUT_READ_KEY;
  for (const name of ['GIT_SSH', 'GIT_SSH_COMMAND', 'GIT_SSH_VARIANT', 'GIT_CONFIG_PARAMETERS', AUTH_DIRECTORY_VARIABLE, TARGET_VARIABLE]) {
    if (cleanEnv[name]) fail('SDK_READ_ACCESS_EXISTING_TRANSPORT_CONFIGURATION');
  }
  const count = inheritedConfigCount(cleanEnv);
  inspectSSH(cleanEnv);
  verifyPublishedHostKey();
  const runner = runnerDirectory(cleanEnv);
  const environmentFile = commandFile(cleanEnv, 'GITHUB_ENV');
  const stateFile = commandFile(cleanEnv, 'GITHUB_STATE');
  const directory = fs.mkdtempSync(path.join(runner, DIRECTORY_PREFIX));
  try {
    fs.chmodSync(directory, 0o700);
    // Register cleanup before writing any key material.
    fs.appendFileSync(stateFile, STATE_DIRECTORY_VARIABLE + '=' + directory + '\n');
    fs.writeFileSync(path.join(directory, 'identity'), key, { mode: 0o600, flag: 'wx' });
    fs.writeFileSync(path.join(directory, 'known_hosts'), GITHUB_KNOWN_HOST, { mode: 0o600, flag: 'wx' });
    const entries = [
      [AUTH_DIRECTORY_VARIABLE, directory],
      ['GIT_CONFIG_KEY_' + count, 'url.ssh://git@' + target.sshAlias + '/' + target.repository + '.insteadOf'],
      ['GIT_CONFIG_VALUE_' + count, target.httpsURL],
      ['GIT_CONFIG_KEY_' + (count + 1), 'core.sshCommand'],
      ['GIT_CONFIG_VALUE_' + (count + 1), shellQuote(process.execPath) + ' ' + shellQuote(MODULE_PATH) + ' ssh'],
      ['GIT_CONFIG_KEY_' + (count + 2), 'ssh.variant'],
      ['GIT_CONFIG_VALUE_' + (count + 2), 'ssh'],
      ['GIT_CONFIG_COUNT', String(count + 3)],
    ];
    if (target.name !== 'itorah-shortcuts-sdk') entries.push([TARGET_VARIABLE, target.name]);
    // Git insteadOf is prefix-based. classifySSH below is the exact-repository
    // and read-operation boundary, including lookalike/suffix/path rejection.
    fs.appendFileSync(environmentFile, entries.map(([name, value]) => name + '=' + singleLine(value) + '\n').join(''));
    return { directory, inheritedConfigCount: count, exportedNames: entries.map(([name]) => name) };
  } catch (error) {
    fs.rmSync(directory, { recursive: true, force: true });
    throw error;
  }
}

export function cleanup(env = process.env) {
  const directory = env['STATE_' + STATE_DIRECTORY_VARIABLE];
  if (!directory || !ownDirectory(directory, env, true)) return;
  fs.rmSync(directory, { recursive: true });
  if (fs.existsSync(directory)) fail('SDK_READ_ACCESS_CLEANUP_INCOMPLETE');
  // GIT_CONFIG_COUNT/KEY/VALUE are job-local environment only; no Git config,
  // HOME, SSH agent, repository, package URL or lock file was changed.
}

export function classifySSH(args, targetName = 'itorah-shortcuts-sdk') {
  const target = readTarget(targetName);
  if (!Array.isArray(args) || args.some(value => typeof value !== 'string' || /[\0\r\n]/.test(value))) {
    fail('SDK_READ_ACCESS_INVALID_SSH_ARGUMENTS');
  }
  if (!args.some(value => value.includes(target.sshAlias))) {
    if (args.some(value => Object.values(READ_TARGETS).some(other => value.includes(other.sshAlias)))) {
      fail('SDK_READ_ACCESS_TARGET_MISMATCH');
    }
    return { sdk: false };
  }
  let index = 0;
  while (index < args.length && args[index].startsWith('-')) {
    if (args[index] === '-o' && args[index + 1] === 'SendEnv=GIT_PROTOCOL') index += 2;
    else if (args[index] === '-oSendEnv=GIT_PROTOCOL') index += 1;
    else if (args[index] === '-p' && args[index + 1] === '22') index += 2;
    else fail('SDK_READ_ACCESS_SSH_OPTIONS_REJECTED');
  }
  if (args[index] !== 'git@' + target.sshAlias || args.length !== index + 2 || !target.readCommands.has(args[index + 1])) {
    fail('SDK_READ_ACCESS_REPOSITORY_OR_OPERATION_REJECTED');
  }
  return { sdk: true, command: args[index + 1] };
}

export function sshCommand(args, env = process.env) {
  const invocation = classifySSH(args, env[TARGET_VARIABLE]);
  if (!invocation.sdk) return { sdk: false, executable: '/usr/bin/ssh', args: [...args] };
  const directory = env[AUTH_DIRECTORY_VARIABLE];
  ownDirectory(directory, env);
  const identity = path.join(directory, 'identity');
  const knownHosts = path.join(directory, 'known_hosts');
  ownFile(identity);
  ownFile(knownHosts);
  if (fs.readFileSync(knownHosts, 'utf8') !== GITHUB_KNOWN_HOST) fail('SDK_READ_ACCESS_HOST_KEY_MISMATCH');
  return {
    sdk: true,
    executable: '/usr/bin/ssh',
    args: [
      '-F', '/dev/null',
      '-o', 'BatchMode=yes',
      '-o', 'IdentitiesOnly=yes',
      '-o', 'IdentityAgent=none',
      '-o', 'IdentityFile=' + identity,
      '-o', 'AddKeysToAgent=no',
      '-o', 'PreferredAuthentications=publickey',
      '-o', 'PasswordAuthentication=no',
      '-o', 'KbdInteractiveAuthentication=no',
      '-o', 'ForwardAgent=no',
      '-o', 'ClearAllForwardings=yes',
      '-o', 'ControlMaster=no',
      '-o', 'ControlPath=none',
      '-o', 'ProxyCommand=none',
      '-o', 'ProxyJump=none',
      '-o', 'StrictHostKeyChecking=yes',
      '-o', 'HostKeyAlias=github.com',
      '-o', 'HostKeyAlgorithms=ssh-ed25519',
      '-o', 'UserKnownHostsFile=' + knownHosts,
      '-o', 'GlobalKnownHostsFile=/dev/null',
      '-o', 'UpdateHostKeys=no',
      '-o', 'VerifyHostKeyDNS=no',
      '-o', 'ConnectTimeout=15',
      '-o', 'ConnectionAttempts=1',
      '-o', 'SendEnv=GIT_PROTOCOL',
      '-o', 'LogLevel=ERROR',
      'git@github.com', invocation.command,
    ],
  };
}

export function runSSH(args, env = process.env) {
  const command = sshCommand(args, env);
  const childEnv = command.sdk
    ? Object.fromEntries(['PATH', 'LANG', 'LC_ALL', 'LC_CTYPE', 'TMPDIR', 'GIT_PROTOCOL']
      .filter(name => env[name] !== undefined).map(name => [name, env[name]]))
    : { ...env };
  delete childEnv.INPUT_READ_KEY;
  const result = spawnSync(command.executable, command.args, { env: childEnv, stdio: 'inherit' });
  if (result.error || result.signal || result.status === null) return 255;
  return result.status;
}

export function reportFailure(error) {
  console.error(error?.name === 'SDKReadAccessError' ? error.message : 'SDK_READ_ACCESS_FAILED');
  process.exitCode = 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === MODULE_PATH) {
  try {
    if (process.argv[2] === 'ssh') process.exitCode = runSSH(process.argv.slice(3));
    else if (process.argv.length === 2) {
      setup();
      console.log(readTarget(process.env.INPUT_TARGET).configuredMessage);
    } else fail('SDK_READ_ACCESS_ARGUMENTS_REJECTED');
  } catch (error) {
    reportFailure(error);
  }
}
