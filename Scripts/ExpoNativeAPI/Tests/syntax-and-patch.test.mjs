import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { assertNativeEntrypointGuard, assertNativeEntrypointContract } from './native-entrypoint-contract.mjs';

const repoRoot = resolve(import.meta.dirname, '..', '..', '..');

test('NativeScriptNativeApiModule.mm has valid C++ function signature for installWorkletRuntime without duplicated parameters', async () => {
  const moduleMmPath = resolve(
    repoRoot,
    'Packages',
    'HanlinExpoNativeAPI',
    'Sources',
    'HanlinExpoNativeAPICore',
    'nativescript',
    'ios',
    'NativeScriptNativeApiModule.mm'
  );

  const content = await readFile(moduleMmPath, 'utf8');

  // Verify installWorkletRuntime signature pattern
  const sigRegex = /bool\s+NativeScriptNativeApiModule::installWorkletRuntime\s*\(\s*jsi::Runtime&\s*runtime,\s*jsi::Object\s*runtimeHolder,\s*std::string\s*metadataPath\s*\)\s*\{/g;
  const matches = [...content.matchAll(sigRegex)];
  assert.equal(matches.length, 1, 'installWorkletRuntime must have exactly one definition signature');

  // Verify that the broken duplication (duplicate parameter list / second opening brace) is absent
  assert.ok(
    !content.includes('jsi::Object runtimeHolder, std::string metadataPath) {\n  if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForCurrentSession])'),
    'Must not contain leftover duplicate parameter continuation before guard'
  );

  assertNativeEntrypointGuard(content, 'installWorkletRuntime');
});

test('NativeScriptNativeApiModule.mm guards all 4 native entrypoints', async () => {
  const moduleMmPath = resolve(
    repoRoot,
    'Packages',
    'HanlinExpoNativeAPI',
    'Sources',
    'HanlinExpoNativeAPICore',
    'nativescript',
    'ios',
    'NativeScriptNativeApiModule.mm'
  );

  const content = await readFile(moduleMmPath, 'utf8');

  const gateSource = await readFile(resolve(repoRoot, 'Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPICore/bridge/HanlinExpoNativeAPIGate.mm'), 'utf8');
  assertNativeEntrypointContract(content, gateSource);
});

test('prepare-ios-dependencies.mjs executes idempotently without duplicate insertions', () => {
  const scriptPath = resolve(repoRoot, 'Scripts', 'ExpoNativeAPI', 'prepare-ios-dependencies.mjs');
  const nodeBin = process.execPath;

  // Run prepare script
  const out1 = execFileSync(nodeBin, [scriptPath], { encoding: 'utf8' });
  assert.ok(out1.includes('All Native API dependencies prepared and verified successfully.'));

  // Run again to ensure idempotency
  const out2 = execFileSync(nodeBin, [scriptPath], { encoding: 'utf8' });
  assert.ok(out2.includes('All Native API dependencies prepared and verified successfully.'));
});
