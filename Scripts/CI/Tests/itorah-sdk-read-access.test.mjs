import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  AUTH_DIRECTORY_VARIABLE, DIRECTORY_PREFIX, GITHUB_KNOWN_HOST,
  GITHUB_HOST_FINGERPRINT, SDK_HTTPS_URL, SDK_SSH_ALIAS,
  STATE_DIRECTORY_VARIABLE, setup, cleanup, classifySSH, sshCommand,
  verifyPublishedHostKey, assertDefaultSSHConfiguration,
} from '../../../.github/actions/itorah-shortcuts-sdk-read-access/read-access.mjs';

// Deliberately not an SSH key: this is only a format-shaped, non-credential
// fixture for local file custody. No test calls SSH, GitHub or a native build.
const FORMAT_ONLY_KEY = '-----BEGIN OPENSSH PRIVATE KEY-----\n'
  + Buffer.from('not-an-ssh-key-or-authorized-credential').toString('base64')
  + '\n-----END OPENSSH PRIVATE KEY-----\n';

function fixture(t) {
  const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'itorah-read-test-')));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const environmentFile = path.join(root, 'environment');
  const stateFile = path.join(root, 'state');
  fs.writeFileSync(environmentFile, '', { mode: 0o600 });
  fs.writeFileSync(stateFile, '', { mode: 0o600 });
  const env = {
    RUNNER_TEMP: root,
    GITHUB_ENV: environmentFile,
    GITHUB_STATE: stateFile,
    INPUT_READ_KEY: FORMAT_ONLY_KEY,
  };
  return { root, env, environmentFile, stateFile };
}

function entries(filename) {
  return Object.fromEntries(fs.readFileSync(filename, 'utf8').trim().split('\n').filter(Boolean).map(line => {
    const index = line.indexOf('=');
    return [line.slice(0, index), line.slice(index + 1)];
  }));
}

function prepare(f) {
  let inspected = false;
  const result = setup(f.env, env => {
    inspected = true;
    assert.equal(env.INPUT_READ_KEY, undefined);
  });
  assert.equal(inspected, true);
  return result;
}

function postEnv(f, directory) {
  return { RUNNER_TEMP: f.root, ['STATE_' + STATE_DIRECTORY_VARIABLE]: directory };
}

test('missing and malformed inputs fail before creating credentials or exporting configuration', t => {
  const f = fixture(t);
  for (const value of [undefined, '', 'plain text', 'x'.repeat(16385), FORMAT_ONLY_KEY + '\0']) {
    const env = { ...f.env, INPUT_READ_KEY: value };
    assert.throws(() => setup(env, () => assert.fail('invalid key must not inspect Git')), /SDK_READ_KEY_/);
    assert.deepEqual(fs.readdirSync(f.root).sort(), ['environment', 'state']);
    assert.equal(fs.readFileSync(f.environmentFile, 'utf8'), '');
    assert.equal(fs.readFileSync(f.stateFile, 'utf8'), '');
  }
});

test('setup retains a single owned key and pinned host key while exporting no private contents', t => {
  const f = fixture(t);
  const result = prepare(f);
  assert.equal(path.dirname(result.directory), f.root);
  assert.ok(path.basename(result.directory).startsWith(DIRECTORY_PREFIX));
  assert.equal(fs.lstatSync(result.directory).mode & 0o777, 0o700);
  assert.deepEqual(fs.readdirSync(result.directory).sort(), ['identity', 'known_hosts']);
  for (const name of ['identity', 'known_hosts']) {
    const stat = fs.lstatSync(path.join(result.directory, name));
    assert.equal(stat.mode & 0o777, 0o600);
    assert.equal(stat.nlink, 1);
    assert.equal(stat.uid, process.getuid());
  }
  assert.equal(fs.readFileSync(path.join(result.directory, 'identity'), 'utf8'), FORMAT_ONLY_KEY);
  assert.equal(fs.readFileSync(path.join(result.directory, 'known_hosts'), 'utf8'), GITHUB_KNOWN_HOST);
  const exported = entries(f.environmentFile);
  assert.equal(exported[AUTH_DIRECTORY_VARIABLE], result.directory);
  assert.equal(exported.GIT_CONFIG_COUNT, '3');
  assert.equal(exported.GIT_CONFIG_VALUE_0, SDK_HTTPS_URL);
  assert.equal(exported.GIT_CONFIG_KEY_1, 'core.sshCommand');
  assert.equal(exported.GIT_CONFIG_KEY_2, 'ssh.variant');
  assert.equal(exported.GIT_CONFIG_VALUE_2, 'ssh');
  assert.equal(entries(f.stateFile)[STATE_DIRECTORY_VARIABLE], result.directory);
  for (const filename of [f.environmentFile, f.stateFile]) {
    const content = fs.readFileSync(filename, 'utf8');
    assert.equal(content.includes(FORMAT_ONLY_KEY.trim()), false);
    assert.equal(content.includes('OPENSSH PRIVATE KEY'), false);
    assert.equal(content.includes('INPUT_READ_KEY'), false);
  }
});

test('inherited Git entries remain exact and conflicting transports fail before key creation', t => {
  const f = fixture(t);
  f.env.GIT_CONFIG_COUNT = '2';
  f.env.GIT_CONFIG_KEY_0 = 'example.first';
  f.env.GIT_CONFIG_VALUE_0 = 'first-value';
  f.env.GIT_CONFIG_KEY_1 = 'example.second';
  f.env.GIT_CONFIG_VALUE_1 = 'second=value';
  const before = { ...f.env };
  const result = prepare(f);
  const exported = entries(f.environmentFile);
  assert.equal(exported.GIT_CONFIG_COUNT, '5');
  assert.equal(exported.GIT_CONFIG_KEY_2, 'url.ssh://git@' + SDK_SSH_ALIAS + '/davidpovarsky/iTorahShortcutsKit.insteadOf');
  assert.equal(exported.GIT_CONFIG_VALUE_2, SDK_HTTPS_URL);
  assert.equal(exported.GIT_CONFIG_KEY_0, undefined);
  assert.equal(exported.GIT_CONFIG_KEY_1, undefined);
  assert.deepEqual(f.env, before);
  cleanup(postEnv(f, result.directory));
  for (const name of ['GIT_SSH', 'GIT_SSH_COMMAND', 'GIT_SSH_VARIANT', 'GIT_CONFIG_PARAMETERS', AUTH_DIRECTORY_VARIABLE]) {
    assert.throws(() => setup({ ...f.env, [name]: 'preexisting' }, () => {}), /EXISTING_TRANSPORT_CONFIGURATION/);
    assert.equal(fs.readdirSync(f.root).some(value => value.startsWith(DIRECTORY_PREFIX)), false);
  }
  assert.throws(() => setup({ ...f.env, GIT_CONFIG_COUNT: '2', GIT_CONFIG_VALUE_1: undefined }, () => {}), /INCOMPLETE_INHERITED_GIT_CONFIG/);

  for (const variant of [undefined, 'ssh', 'auto', 'simple', 'plink', 'putty', 'tortoiseplink', '']) {
    const probe = fixture(t);
    const queried = [];
    const inspect = env => assertDefaultSSHConfiguration(env, (command, args, options) => {
      assert.equal(command, 'git');
      assert.deepEqual(args.slice(0, 2), ['config', '--get']);
      assert.equal(options.env, env);
      assert.equal(env.INPUT_READ_KEY, undefined);
      assert.equal(options.timeout, 3000);
      assert.equal(options.maxBuffer, 65536);
      queried.push(args[2]);
      return args[2] === 'ssh.variant' && variant !== undefined
        ? { status: 0, stdout: variant + '\n' }
        : { status: 1, stdout: '' };
    });
    if (variant === undefined || variant === 'ssh') {
      const accepted = setup(probe.env, inspect);
      assert.equal(entries(probe.environmentFile).GIT_CONFIG_VALUE_2, 'ssh');
      cleanup(postEnv(probe, accepted.directory));
    } else {
      assert.throws(() => setup(probe.env, inspect), /EXISTING_SSH_VARIANT/);
      assert.deepEqual(fs.readdirSync(probe.root).sort(), ['environment', 'state']);
      assert.equal(fs.readFileSync(probe.environmentFile, 'utf8'), '');
      assert.equal(fs.readFileSync(probe.stateFile, 'utf8'), '');
    }
    assert.deepEqual(queried, ['core.sshCommand', 'ssh.variant']);
  }
  const failedQuery = fixture(t);
  assert.throws(() => setup(failedQuery.env, env => assertDefaultSSHConfiguration(env, (_command, args) => (
    args[2] === 'core.sshCommand' ? { status: 1, stdout: '' } : { status: 128, stdout: '' }
  ))), /GIT_CONFIG_QUERY_FAILED/);
  assert.deepEqual(fs.readdirSync(failedQuery.root).sort(), ['environment', 'state']);
});

test('a real setup write failure removes material already written and leaves a usable cleanup record', t => {
  const f = fixture(t);
  const originalAppend = fs.appendFileSync;
  let sawOwnedFiles = false;
  fs.appendFileSync = function (filename, ...args) {
    if (filename === f.environmentFile) {
      const directory = entries(f.stateFile)[STATE_DIRECTORY_VARIABLE];
      assert.equal(fs.existsSync(path.join(directory, 'identity')), true);
      assert.equal(fs.existsSync(path.join(directory, 'known_hosts')), true);
      sawOwnedFiles = true;
      throw new Error('injected environment-file write failure');
    }
    return originalAppend.call(this, filename, ...args);
  };
  try {
    assert.throws(() => prepare(f), /injected environment-file write failure/);
  } finally {
    fs.appendFileSync = originalAppend;
  }
  assert.equal(sawOwnedFiles, true);
  const directory = entries(f.stateFile)[STATE_DIRECTORY_VARIABLE];
  assert.equal(fs.existsSync(directory), false);
  assert.equal(fs.readFileSync(f.environmentFile, 'utf8'), '');
  assert.doesNotThrow(() => cleanup(postEnv(f, directory)));
});

test('post cleanup is idempotent and refuses foreign directories and symlinks', t => {
  const f = fixture(t);
  const { directory } = prepare(f);
  cleanup(postEnv(f, directory));
  assert.equal(fs.existsSync(directory), false);
  assert.doesNotThrow(() => cleanup(postEnv(f, directory)));
  const foreign = path.join(f.root, 'foreign-owned-data');
  fs.mkdirSync(foreign, { mode: 0o700 });
  fs.writeFileSync(path.join(foreign, 'keep'), 'unchanged');
  assert.throws(() => cleanup(postEnv(f, foreign)), /DIRECTORY_SCOPE_MISMATCH/);
  const link = path.join(f.root, DIRECTORY_PREFIX + 'linked');
  fs.symlinkSync(foreign, link, 'dir');
  assert.throws(() => cleanup(postEnv(f, link)), /DIRECTORY_IDENTITY_MISMATCH/);
  assert.equal(fs.readFileSync(path.join(foreign, 'keep'), 'utf8'), 'unchanged');
});

test('only exact SDK upload-pack operations are admitted, including Git protocol-v2 arguments', () => {
  for (const repository of [
    'davidpovarsky/iTorahShortcutsKit', 'davidpovarsky/iTorahShortcutsKit.git',
    '/davidpovarsky/iTorahShortcutsKit', '/davidpovarsky/iTorahShortcutsKit.git',
  ]) {
    const command = "git-upload-pack '" + repository + "'";
    for (const options of [[], ['-o', 'SendEnv=GIT_PROTOCOL'], ['-oSendEnv=GIT_PROTOCOL'], ['-p', '22']]) {
      assert.deepEqual(classifySSH([...options, 'git@' + SDK_SSH_ALIAS, command]), { sdk: true, command });
    }
  }
  for (const command of [
    "git-receive-pack '/davidpovarsky/iTorahShortcutsKit'",
    "git-upload-pack '/davidpovarsky/iTorahShortcutsKitOther'",
    "git-upload-pack '/davidpovarsky/iTorahShortcutsKit.git/extra'",
    "git-upload-pack '/davidpovarsky/iTorahShortcutsKit/../other'",
    "git-upload-pack '/other/iTorahShortcutsKit'",
    "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'; echo wrong",
  ]) {
    assert.throws(() => sshCommand(['git@' + SDK_SSH_ALIAS, command], {}), /REPOSITORY_OR_OPERATION_REJECTED/);
  }
  const read = "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'";
  assert.throws(() => classifySSH(['git@' + SDK_SSH_ALIAS + '-other', read]), /REPOSITORY_OR_OPERATION_REJECTED/);
  assert.throws(() => classifySSH(['-p', '2222', 'git@' + SDK_SSH_ALIAS, read]), /SSH_OPTIONS_REJECTED/);
  assert.throws(() => classifySSH(['-o', 'StrictHostKeyChecking=no', 'git@' + SDK_SSH_ALIAS, read]), /SSH_OPTIONS_REJECTED/);
  assert.throws(() => classifySSH(['git@' + SDK_SSH_ALIAS, read, 'extra']), /REPOSITORY_OR_OPERATION_REJECTED/);
});

test('SDK SSH uses the pinned host and owned key without agent, password, proxy or forwarding fallback', t => {
  const f = fixture(t);
  const { directory } = prepare(f);
  const command = sshCommand(['git@' + SDK_SSH_ALIAS, "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'"], {
    RUNNER_TEMP: f.root, [AUTH_DIRECTORY_VARIABLE]: directory,
  });
  assert.equal(command.sdk, true);
  assert.equal(command.executable, '/usr/bin/ssh');
  assert.deepEqual(command.args.slice(0, 2), ['-F', '/dev/null']);
  for (const option of [
    'IdentityFile=' + path.join(directory, 'identity'),
    'UserKnownHostsFile=' + path.join(directory, 'known_hosts'),
    'GlobalKnownHostsFile=/dev/null', 'StrictHostKeyChecking=yes',
    'HostKeyAlias=github.com', 'HostKeyAlgorithms=ssh-ed25519',
    'IdentityAgent=none', 'IdentitiesOnly=yes', 'PasswordAuthentication=no',
    'KbdInteractiveAuthentication=no', 'ForwardAgent=no', 'ClearAllForwardings=yes',
    'ProxyCommand=none', 'ProxyJump=none', 'ControlPath=none',
  ]) assert.ok(command.args.includes(option), option);
  assert.deepEqual(command.args.slice(-2), ['git@github.com', "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'"]);
  const foreign = ['git@example.test', "git-upload-pack 'public/project'"];
  assert.deepEqual(sshCommand(foreign, {}), { sdk: false, executable: '/usr/bin/ssh', args: foreign });
});

test('host-key tampering and a symlinked identity are rejected before any SSH invocation', t => {
  const f = fixture(t);
  const { directory } = prepare(f);
  const env = { RUNNER_TEMP: f.root, [AUTH_DIRECTORY_VARIABLE]: directory };
  const args = ['git@' + SDK_SSH_ALIAS, "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'"];
  fs.writeFileSync(path.join(directory, 'known_hosts'), 'changed\n');
  assert.throws(() => sshCommand(args, env), /HOST_KEY_MISMATCH/);
  fs.writeFileSync(path.join(directory, 'known_hosts'), GITHUB_KNOWN_HOST);
  const foreign = path.join(f.root, 'foreign-key');
  fs.writeFileSync(foreign, FORMAT_ONLY_KEY, { mode: 0o600 });
  fs.unlinkSync(path.join(directory, 'identity'));
  fs.symlinkSync(foreign, path.join(directory, 'identity'));
  assert.throws(() => sshCommand(args, env), /FILE_IDENTITY_MISMATCH/);
  cleanup(postEnv(f, directory));
  assert.equal(fs.existsSync(foreign), true);
});

test('the checked-in host key is bound to GitHub official Ed25519 fingerprint', () => {
  assert.equal(GITHUB_HOST_FINGERPRINT, 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU');
  assert.doesNotThrow(() => verifyPublishedHostKey());
});


test('explicit SDK target preserves the original default configuration and unknown targets refuse before writes', t => {
  for (const target of [undefined, '', 'itorah-shortcuts-sdk']) {
    const f = fixture(t);
    if (target !== undefined) f.env.INPUT_TARGET = target;
    const { directory } = prepare(f);
    const exported = entries(f.environmentFile);
    assert.equal(exported.GIT_CONFIG_COUNT, '3');
    assert.equal(exported.GIT_CONFIG_KEY_0, 'url.ssh://git@' + SDK_SSH_ALIAS + '/davidpovarsky/iTorahShortcutsKit.insteadOf');
    assert.equal(exported.GIT_CONFIG_VALUE_0, SDK_HTTPS_URL);
    assert.equal(exported.HANLIN_PRIVATE_DEPENDENCY_READ_TARGET, undefined);
    assert.equal(entries(f.stateFile)[STATE_DIRECTORY_VARIABLE], directory);
    cleanup(postEnv(f, directory));
    assert.equal(fs.existsSync(directory), false);
  }
  for (const target of ['other', 'task-visualization-kit-other', ' task-visualization-kit',
    'https://github.com/davidpovarsky/task-visualization-kit', '__proto__', 'constructor', null, 1]) {
    const f = fixture(t);
    assert.throws(() => setup({ ...f.env, INPUT_TARGET: target }, () => assert.fail('unknown target must not inspect Git')),
      /TARGET_REJECTED/);
    assert.deepEqual(fs.readdirSync(f.root).sort(), ['environment', 'state']);
    assert.equal(fs.readFileSync(f.environmentFile, 'utf8'), '');
    assert.equal(fs.readFileSync(f.stateFile, 'utf8'), '');
  }
});

test('TaskVisualizationKit uses the same owned transport and post cleanup with an explicit fixed target', t => {
  const f = fixture(t);
  f.env.INPUT_TARGET = 'task-visualization-kit';
  f.env.GIT_CONFIG_COUNT = '1';
  f.env.GIT_CONFIG_KEY_0 = 'example.original';
  f.env.GIT_CONFIG_VALUE_0 = 'unchanged';
  const before = { ...f.env };
  const { directory } = prepare(f);
  assert.deepEqual(f.env, before);
  const exported = entries(f.environmentFile);
  assert.equal(exported.HANLIN_PRIVATE_DEPENDENCY_READ_TARGET, 'task-visualization-kit');
  assert.equal(exported.GIT_CONFIG_COUNT, '4');
  assert.equal(exported.GIT_CONFIG_KEY_0, undefined);
  assert.equal(exported.GIT_CONFIG_KEY_1, 'url.ssh://git@hanlin-task-visualization-kit/davidpovarsky/task-visualization-kit.insteadOf');
  assert.equal(exported.GIT_CONFIG_VALUE_1, 'https://github.com/davidpovarsky/task-visualization-kit');
  assert.equal(exported.GIT_CONFIG_KEY_2, 'core.sshCommand');
  assert.equal(exported.GIT_CONFIG_KEY_3, 'ssh.variant');
  assert.equal(exported.GIT_CONFIG_VALUE_3, 'ssh');
  assert.equal(exported[AUTH_DIRECTORY_VARIABLE], directory);
  assert.equal(entries(f.stateFile)[STATE_DIRECTORY_VARIABLE], directory);
  assert.equal(path.dirname(directory), f.root);
  assert.ok(path.basename(directory).startsWith(DIRECTORY_PREFIX));
  assert.equal(fs.lstatSync(directory).mode & 0o777, 0o700);
  assert.deepEqual(fs.readdirSync(directory).sort(), ['identity', 'known_hosts']);
  for (const name of ['identity', 'known_hosts']) {
    const stat = fs.lstatSync(path.join(directory, name));
    assert.equal(stat.uid, process.getuid());
    assert.equal(stat.nlink, 1);
    assert.equal(stat.mode & 0o777, 0o600);
  }
  assert.equal(fs.readFileSync(path.join(directory, 'identity'), 'utf8'), FORMAT_ONLY_KEY);
  assert.equal(fs.readFileSync(path.join(directory, 'known_hosts'), 'utf8'), GITHUB_KNOWN_HOST);
  for (const filename of [f.environmentFile, f.stateFile]) {
    assert.equal(fs.readFileSync(filename, 'utf8').includes(FORMAT_ONLY_KEY.trim()), false);
    assert.equal(fs.readFileSync(filename, 'utf8').includes('OPENSSH PRIVATE KEY'), false);
    assert.equal(fs.readFileSync(filename, 'utf8').includes('INPUT_READ_KEY'), false);
  }
  const invocationEnv = { ...f.env, ...exported };
  for (const repository of [
    'davidpovarsky/task-visualization-kit', 'davidpovarsky/task-visualization-kit.git',
    '/davidpovarsky/task-visualization-kit', '/davidpovarsky/task-visualization-kit.git',
  ]) {
    const read = "git-upload-pack '" + repository + "'";
    for (const options of [[], ['-o', 'SendEnv=GIT_PROTOCOL'], ['-oSendEnv=GIT_PROTOCOL'], ['-p', '22']]) {
      const args = [...options, 'git@hanlin-task-visualization-kit', read];
      assert.deepEqual(classifySSH(args, 'task-visualization-kit'), { sdk: true, command: read });
      const command = sshCommand(args, invocationEnv);
      assert.equal(command.executable, '/usr/bin/ssh');
      assert.equal(command.sdk, true);
      assert.deepEqual(command.args.slice(0, 2), ['-F', '/dev/null']);
      assert.deepEqual(command.args.slice(-2), ['git@github.com', read]);
      for (const option of [
        'IdentityFile=' + path.join(directory, 'identity'),
        'UserKnownHostsFile=' + path.join(directory, 'known_hosts'),
        'GlobalKnownHostsFile=/dev/null', 'StrictHostKeyChecking=yes',
        'HostKeyAlias=github.com', 'HostKeyAlgorithms=ssh-ed25519',
        'IdentityAgent=none', 'IdentitiesOnly=yes', 'PasswordAuthentication=no',
        'KbdInteractiveAuthentication=no', 'ForwardAgent=no', 'ClearAllForwardings=yes',
        'ProxyCommand=none', 'ProxyJump=none', 'ControlPath=none',
      ]) assert.ok(command.args.includes(option), option);
    }
  }
  cleanup(postEnv(f, directory));
  assert.equal(fs.existsSync(directory), false);
  assert.doesNotThrow(() => cleanup(postEnv(f, directory)));
});

test('TaskVisualizationKit rejects cross-target reads, write commands and inherited transport before credential use', t => {
  const f = fixture(t);
  const targetEnv = { ...f.env, INPUT_TARGET: 'task-visualization-kit' };
  for (const name of ['GIT_SSH', 'GIT_SSH_COMMAND', 'GIT_SSH_VARIANT', 'GIT_CONFIG_PARAMETERS',
    AUTH_DIRECTORY_VARIABLE, 'HANLIN_PRIVATE_DEPENDENCY_READ_TARGET']) {
    assert.throws(() => setup({ ...targetEnv, [name]: 'preexisting' }, () => {}),
      /EXISTING_TRANSPORT_CONFIGURATION/);
    assert.deepEqual(fs.readdirSync(f.root).sort(), ['environment', 'state']);
    assert.equal(fs.readFileSync(f.environmentFile, 'utf8'), '');
    assert.equal(fs.readFileSync(f.stateFile, 'utf8'), '');
  }
  assert.throws(() => setup({ ...targetEnv, INPUT_READ_KEY: '' }, () => assert.fail('missing key must not inspect Git')),
    /TASK_VISUALIZATION_KIT_READ_KEY/);
  const read = "git-upload-pack '/davidpovarsky/task-visualization-kit'";
  assert.throws(() => classifySSH(['git@hanlin-task-visualization-kit', read]), /TARGET_MISMATCH/);
  assert.throws(() => classifySSH(['git@' + SDK_SSH_ALIAS, "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'"],
    'task-visualization-kit'), /TARGET_MISMATCH/);
  const env = { HANLIN_PRIVATE_DEPENDENCY_READ_TARGET: 'task-visualization-kit' };
  for (const command of [
    "git-receive-pack '/davidpovarsky/task-visualization-kit'",
    "git-upload-pack '/davidpovarsky/task-visualization-kitOther'",
    "git-upload-pack '/davidpovarsky/task-visualization-kit.git/extra'",
    "git-upload-pack '/davidpovarsky/task-visualization-kit/../other'",
    "git-upload-pack '/other/task-visualization-kit'",
    "git-upload-pack '/davidpovarsky/iTorahShortcutsKit'",
    "git-upload-pack '/davidpovarsky/task-visualization-kit'; echo wrong",
  ]) {
    assert.throws(() => sshCommand(['git@hanlin-task-visualization-kit', command], env),
      /REPOSITORY_OR_OPERATION_REJECTED/);
  }
  assert.throws(() => sshCommand(['git@hanlin-task-visualization-kit-other', read], env), /REPOSITORY_OR_OPERATION_REJECTED/);
  assert.throws(() => sshCommand(['-p', '2222', 'git@hanlin-task-visualization-kit', read], env), /SSH_OPTIONS_REJECTED/);
  assert.throws(() => sshCommand(['-o', 'StrictHostKeyChecking=no', 'git@hanlin-task-visualization-kit', read], env),
    /SSH_OPTIONS_REJECTED/);
  assert.throws(() => sshCommand(['git@hanlin-task-visualization-kit', read, 'extra'], env), /REPOSITORY_OR_OPERATION_REJECTED/);
  assert.throws(() => sshCommand(['git@hanlin-task-visualization-kit', read],
    { HANLIN_PRIVATE_DEPENDENCY_READ_TARGET: 'other' }), /TARGET_REJECTED/);
  const foreign = ['git@example.test', "git-upload-pack 'public/project'"];
  assert.deepEqual(sshCommand(foreign, env), { sdk: false, executable: '/usr/bin/ssh', args: foreign });
});
