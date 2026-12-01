import assert from 'node:assert/strict';

// These are source-contract checks, not a substitute for the native session tests.
// Tokenize comments/strings so a guard in a comment or another function cannot pass.
function tokens(source) {
  return [...source.matchAll(/\/\/[^\n]*|\/\*[\s\S]*?\*\/|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|[A-Za-z_]\w*|::|->|==|!=|&&|\|\||[^\s]/g)]
    .map(match => match[0])
    .filter(token => !token.startsWith('//') && !token.startsWith('/*'));
}

function locations(source, pattern) {
  const result = [];
  for (let i = 0; i <= source.length - pattern.length; i++) {
    if (pattern.every((token, offset) => source[i + offset] === token)) result.push(i);
  }
  return result;
}

function bodyOf(source, signature) {
  const input = typeof source === 'string' ? tokens(source) : source;
  const anchor = tokens(signature + ' {');
  const matches = locations(input, anchor);
  assert.equal(matches.length, 1, signature + ' must have exactly one definition');
  const start = matches[0] + anchor.length;
  let depth = 1;
  for (let i = start; i < input.length; i++) {
    if (input[i] === '{') depth++;
    if (input[i] === '}' && --depth === 0) return input.slice(start, i);
  }
  assert.fail(signature + ' must have a complete function body');
}

function startsWithBody(body, expected, label) {
  const prefix = tokens(expected);
  assert.deepEqual(body.slice(0, prefix.length), prefix, label);
}

function equalsBody(body, expected, label) {
  assert.deepEqual(body, tokens(expected), label);
}

const entrypoints = [
  {
    name: 'install',
    signature: 'bool NativeScriptNativeApiModule::install(jsi::Runtime& runtime, std::string metadataPath)',
    guard: `if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]) {
      NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] install has no live owning runtime session.");
      return false;
    }`,
  },
  {
    name: 'installWorkletRuntime',
    signature: 'bool NativeScriptNativeApiModule::installWorkletRuntime(jsi::Runtime& runtime, jsi::Object runtimeHolder, std::string metadataPath)',
    guard: `if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]) {
      NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] installWorkletRuntime has no live owning runtime session.");
      return false;
    }`,
  },
  {
    name: 'NativeScriptCreateUIKitHostForSession',
    signature: 'NSDictionary<NSString*, NSString*>* NativeScriptCreateUIKitHostForSession(NSString* hostId, NSString* sessionID)',
    guard: `if ([HanlinExpoNativeAPIGate sessionContextForSessionID:sessionID] == nil) {
      NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] UIKit create has no live owning session.");
      return nil;
    }`,
    call: 'return runUIKitHostFunction(sessionID, hostId, nil, "__nativeScriptCreateUIKitHostFromNative", "create");',
  },
  {
    name: 'NativeScriptRunUIKitHostLifecycleForSession',
    signature: 'NSDictionary<NSString*, NSString*>* NativeScriptRunUIKitHostLifecycleForSession(NSString* hostId, NSString* phase, NSString* sessionID)',
    guard: `if ([HanlinExpoNativeAPIGate sessionContextForSessionID:sessionID] == nil) {
      NSLog(@"[HANLIN_EXPO_NATIVEAPI_DENIAL] UIKit lifecycle has no live owning session.");
      return nil;
    }`,
    call: 'return runUIKitHostFunction(sessionID, hostId, phase, "__nativeScriptRunUIKitHostLifecycleFromNative", "run");',
  },
];

export function assertNativeEntrypointGuard(source, name) {
  const contract = entrypoints.find(entry => entry.name === name);
  assert.ok(contract, 'Unknown NativeAPI entrypoint ' + name);
  const body = bodyOf(source, contract.signature);
  startsWithBody(body, contract.guard, name + ' must deny the exact owner before any native work');
  if (contract.call) {
    equalsBody(body, contract.guard + contract.call, name + ' must forward the same session and host after denial');
  }
}

export function assertNativeEntrypointContract(source, gateSource) {
  for (const entry of entrypoints) assertNativeEntrypointGuard(source, entry.name);

  // Old entrypoints have no owner argument. They may forward only the single,
  // unambiguous session, through the same guarded scoped entrypoints.
  equalsBody(bodyOf(source,
    'NSDictionary<NSString*, NSString*>* NativeScriptCreateUIKitHost(NSString* hostId)'),
  'return NativeScriptCreateUIKitHostForSession(hostId, [HanlinExpoNativeAPIGate activeSessionContext].sessionID);',
  'Legacy UIKit create must forward through the scoped authority');
  equalsBody(bodyOf(source,
    'NSDictionary<NSString*, NSString*>* NativeScriptRunUIKitHostLifecycle(NSString* hostId, NSString* phase)'),
  'return NativeScriptRunUIKitHostLifecycleForSession(hostId, phase, [HanlinExpoNativeAPIGate activeSessionContext].sessionID);',
  'Legacy UIKit lifecycle must forward through the scoped authority');

  const uiBody = bodyOf(source,
    'NSDictionary<NSString*, NSString*>* runUIKitHostFunction(NSString* sessionID, NSString* hostId, NSString* phase, const char* globalName, const char* logAction)');
  startsWithBody(uiBody, `
    if (hostId.length == 0 || ![NSThread isMainThread]) { return nil; }
    if ([HanlinExpoNativeAPIGate sessionContextForSessionID:sessionID] == nil) return nil;
    auto workletRuntime = nativeScriptWorkletRuntimes().find(sessionID.UTF8String);`,
  'UIKit worklet lookup must check and select the same live session before dispatch');
  startsWithBody(bodyOf(uiBody,
    'globalName](facebook::jsi::Runtime& runtime) -> NSDictionary<NSString*, NSString*>*'),
  'if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&runtime]) return nil;',
  'Deferred UIKit execution must recheck the executing runtime before accessing JavaScript');

  const workletBody = bodyOf(source, entrypoints[1].signature);
  const registration = locations(workletBody, tokens(`
    HanlinExpoNativeAPISessionContext* context = [HanlinExpoNativeAPIGate sessionContextForRuntime:&runtime];
    if (context == nil) return false;
    std::string ownerSession = context.sessionID.UTF8String;
    nativeScriptWorkletRuntimes().bind(ownerSession, holder->runtime_);`));
  const dispatch = locations(workletBody, tokens('return holder->runtime_->runSync('));
  assert.equal(registration.length, 1, 'Worklet registry must bind the originating runtime session');
  assert.equal(dispatch.length, 1, 'Worklet install must have one original synchronous dispatch');
  assert.ok(registration[0] < dispatch[0], 'Worklet ownership must be captured before dispatch');
  startsWithBody(bodyOf(workletBody,
    'workletRuntimeRef = std::move(workletRuntimeRef), ownerSession](jsi::Runtime& workletRuntime) -> bool'), `
    NSString* sessionID = [NSString stringWithUTF8String:ownerSession.c_str()];
    [HanlinExpoNativeAPIGate bindRuntime:&workletRuntime forSessionID:sessionID];
    if (![HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&workletRuntime]) return false;`,
  'Deferred worklet installation must bind and recheck the captured owner before installation');
  equalsBody(bodyOf(workletBody,
    '[taskBox = std::move(taskBox), done](jsi::Runtime& callbackRuntime) mutable'), `
    if ([HanlinExpoNativeAPIGate isNativeAPIAuthorizedForRuntime:&callbackRuntime]) {
      (*taskBox)();
    }
    dispatch_semaphore_signal(done);`,
  'Queued callbacks must recheck their runtime and signal completion even when revoked');

  // Validate the compiled gate as well: the selector name alone cannot prove
  // that an unbound, revoked or ambiguous owner will actually be rejected.
  equalsBody(bodyOf(gateSource,
    '+ (nullable HanlinExpoNativeAPISessionContext *)activeSessionContext'), `
    std::lock_guard<std::mutex> lock(sGateMutex);
    if (sContexts.count != 1) return nil;
    return [[[sContexts allValues].firstObject retain] autorelease];`,
  'Legacy authority must deny both missing and ambiguous sessions');
  equalsBody(bodyOf(gateSource,
    '+ (nullable HanlinExpoNativeAPISessionContext *)sessionContextForSessionID:(NSString *)sessionID'), `
    if (sessionID == nil) return nil;
    std::lock_guard<std::mutex> lock(sGateMutex);
    return [[sContexts[sessionID] retain] autorelease];`,
  'Scoped authority must resolve only the supplied live session');
  equalsBody(bodyOf(gateSource,
    '+ (nullable HanlinExpoNativeAPISessionContext *)sessionContextForRuntime:(nullable void *)runtimePointer'), `
    if (runtimePointer == nullptr) return nil;
    std::lock_guard<std::mutex> lock(sGateMutex);
    auto entry = sRuntimeToSessionMap.find(runtimePointer);
    if (entry == sRuntimeToSessionMap.end()) return nil;
    NSString *sessionID = [NSString stringWithUTF8String:entry->second.c_str()];
    return [[sContexts[sessionID] retain] autorelease];`,
  'Runtime authority must reject unbound runtimes and resolve their own live session');
  equalsBody(bodyOf(gateSource,
    '+ (BOOL)isNativeAPIAuthorizedForRuntime:(nullable void *)runtimePointer'),
  'return [self sessionContextForRuntime:runtimePointer] != nil;',
  'Runtime authorization must use the exact runtime binding');
}
