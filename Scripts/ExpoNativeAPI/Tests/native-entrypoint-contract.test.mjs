import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { assertNativeEntrypointContract } from './native-entrypoint-contract.mjs';

const root = resolve(import.meta.dirname, '../../..');
const packageRoot = resolve(root, 'Packages/HanlinExpoNativeAPI');
const core = resolve(packageRoot, 'Sources/HanlinExpoNativeAPICore');
const [moduleSource, gateSource, canonicalGate] = await Promise.all([
  readFile(resolve(core, 'nativescript/ios/NativeScriptNativeApiModule.mm'), 'utf8'),
  readFile(resolve(core, 'bridge/HanlinExpoNativeAPIGate.mm'), 'utf8'),
  readFile(resolve(packageRoot, 'bridge-source/HanlinExpoNativeAPIGate.mm'), 'utf8'),
]);

function replaceOnce(source, before, after) {
  assert.equal(source.split(before).length - 1, 1, 'Mutation must change exactly one original anchor');
  return source.replace(before, after);
}

function rejected(source, gate = gateSource) {
  assert.throws(() => assertNativeEntrypointContract(source, gate), { name: 'AssertionError' });
}

test('NativeAPI authority contract accepts the actual scoped producer and canonical gate', () => {
  assert.equal(gateSource, canonicalGate, 'Compiled gate must match the canonical preparation source');
  assertNativeEntrypointContract(moduleSource, gateSource);
});

const routes = [
  {
    name: 'install',
    condition: '![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]',
    wrongOwner: '![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForCurrentSession]',
    message: 'install has no live owning runtime session.',
    deniedReturn: 'false',
    work: 'isInstalled(runtime);',
  },
  {
    name: 'installWorkletRuntime',
    condition: '![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]',
    wrongOwner: '![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForCurrentSession]',
    message: 'installWorkletRuntime has no live owning runtime session.',
    deniedReturn: 'false',
    work: 'runtimeHolder.getNativeState<worklets::WorkletRuntimeHolder>(runtime);',
  },
  {
    name: 'UIKit create',
    condition: '[HanlinExpoNativeAPIGate sessionContextForSessionID:sessionID] == nil',
    wrongOwner: '[HanlinExpoNativeAPIGate sessionContextForSessionID:[HanlinExpoNativeAPIGate activeSessionContext].sessionID] == nil',
    message: 'UIKit create has no live owning session.',
    deniedReturn: 'nil',
    work: 'runUIKitHostFunction(sessionID, hostId, nil, "__nativeScriptCreateUIKitHostFromNative", "create");',
  },
  {
    name: 'UIKit lifecycle',
    condition: '[HanlinExpoNativeAPIGate sessionContextForSessionID:sessionID] == nil',
    wrongOwner: '[HanlinExpoNativeAPIGate sessionContextForSessionID:[HanlinExpoNativeAPIGate activeSessionContext].sessionID] == nil',
    message: 'UIKit lifecycle has no live owning session.',
    deniedReturn: 'nil',
    work: 'runUIKitHostFunction(sessionID, hostId, phase, "__nativeScriptRunUIKitHostLifecycleFromNative", "run");',
  },
];

for (const route of routes) {
  const guard = `  if (${route.condition}) {
    NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] ${route.message}");
    return ${route.deniedReturn};
  }`;

  test('NativeAPI contract rejects a removed ' + route.name + ' gate', () => {
    rejected(replaceOnce(moduleSource, guard, ''));
  });
  test('NativeAPI contract rejects native access before the ' + route.name + ' gate', () => {
    rejected(replaceOnce(moduleSource, guard, '  ' + route.work + '\n' + guard));
  });
  test('NativeAPI contract rejects a different owner in the ' + route.name + ' gate', () => {
    rejected(replaceOnce(moduleSource, guard, guard.replace(route.condition, route.wrongOwner)));
  });
  test('NativeAPI contract rejects a nonterminating ' + route.name + ' denial', () => {
    rejected(replaceOnce(moduleSource, guard, guard.replace('return ' + route.deniedReturn + ';', '')));
  });
}

test('NativeAPI contract rejects a guard present only in a comment', () => {
  const guard = `  if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]) {
    NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] install has no live owning runtime session.");
    return false;
  }`;
  rejected(replaceOnce(moduleSource, guard, '/' + '*' + guard + '*' + '/'));
});

for (const [name, before, after] of [
  ['legacy create bypass', 'return NativeScriptCreateUIKitHostForSession(hostId, [HanlinExpoNativeAPIGate activeSessionContext].sessionID);',
    'return runUIKitHostFunction(@"other-owner", hostId, nil, "__nativeScriptCreateUIKitHostFromNative", "create");'],
  ['legacy lifecycle bypass', 'return NativeScriptRunUIKitHostLifecycleForSession(hostId, phase, [HanlinExpoNativeAPIGate activeSessionContext].sessionID);',
    'return runUIKitHostFunction(@"other-owner", hostId, phase, "__nativeScriptRunUIKitHostLifecycleFromNative", "run");'],
  ['wrong UIKit worklet namespace', 'nativeScriptWorkletRuntimes().find(sessionID.UTF8String)',
    'nativeScriptWorkletRuntimes().find("other-owner")'],
  ['missing deferred UIKit runtime check',
    'if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]) return nil;', ''],
  ['wrong registered worklet owner', 'nativeScriptWorkletRuntimes().bind(ownerSession, holder->runtime_);',
    'nativeScriptWorkletRuntimes().bind("other-owner", holder->runtime_);'],
  ['missing deferred worklet runtime check',
    'if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&workletRuntime]) return false;', ''],
  ['unconditional queued callback',
    'if ([HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&callbackRuntime])', 'if (true)'],
  ['queued callback using ambient session authority',
    'if ([HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&callbackRuntime])',
    'if ([HanlinExpoNativeAPIGate isNativeAPIAuthorizedForCurrentSession])'],
  ['revoked callback missing completion signal', 'dispatch_semaphore_signal(done);', ''],
]) {
  test('NativeAPI contract rejects ' + name, () => {
    rejected(replaceOnce(moduleSource, before, after));
  });
}

for (const [name, before, after] of [
  ['ambiguous legacy session', 'if (sContexts.count != 1) return nil;', 'if (sContexts.count == 0) return nil;'],
  ['unbound runtime inheriting ambient authority',
    'return [self sessionContextForRuntime:runtimePointer] != nil;',
    'return [self activeSessionContext] != nil;'],
  ['missing live-session lookup',
    '+ (nullable HanlinExpoNativeAPISessionContext *)sessionContextForSessionID:(NSString *)sessionID {\n  if (sessionID == nil) return nil;',
    '+ (nullable HanlinExpoNativeAPISessionContext *)sessionContextForSessionID:(NSString *)sessionID {\n  return [self activeSessionContext];\n  if (sessionID == nil) return nil;'],
]) {
  test('NativeAPI contract rejects ' + name, () => {
    rejected(moduleSource, replaceOnce(gateSource, before, after));
  });
}
