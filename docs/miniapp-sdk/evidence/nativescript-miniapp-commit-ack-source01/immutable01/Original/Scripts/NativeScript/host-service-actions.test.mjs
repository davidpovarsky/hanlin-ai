import test from 'node:test';
import assert from 'node:assert/strict';
import {createHostServicesForBridge} from '../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.mjs';

// These are facade boundary tests; the Apple test runs the actual original VM.
function provider() {
  const handlers = new Map();
  return {
    handlers,
    registerRequestHandlerCapabilityHandler(action, capability, handler) {
      handlers.set(action, {capability, handler});
    },
  };
}

test('workspace facade retains its native provider and does not retry an acknowledged publication', async () => {
  const calls = [];
  const fixture = owner => ({
    sendRequestActionCapabilityPayloadJSONCompletion(target, operation, capability, payload, completion) {
      calls.push({owner, target, operation, capability, payload: JSON.parse(payload)});
      completion(JSON.stringify({schemaRevision: 1, operation: 'export', effectState: 'confirmedCommitted',
        authorityCurrent: false, result: {fixture: true, owner, publicationDurable: false, registrationError: 'Retired after publication'}}), null);
    },
  });
  const first = createHostServicesForBridge(fixture('first'));
  const second = createHostServicesForBridge(fixture('second'));
  const command = {operation: 'export', reference: 'ref_fixture', fileName: 'report.txt'};
  const values = await Promise.all([first.workspace.invoke(command), second.workspace.invoke(command)]);
  assert.deepEqual(values.map(v => v.result.owner), ['first', 'second']);
  assert.ok(values.every(v => v.effectState === 'confirmedCommitted' && v.authorityCurrent === false));
  assert.equal(calls.length, 2);
  assert.ok(calls.every(c => c.target === 'hanlin.host-services' && c.operation === 'agent.workspace' && c.capability === 'agent.workspace'));
  await assert.rejects(first.workspace.invoke({operation: 'read', offset: Infinity}), /finite JSON/);
  assert.equal(calls.length, 2);
});
function invoke(provider, action, parameters) {
  const entry = provider.handlers.get(action);
  assert.ok(entry);
  const replies = [];
  return new Promise(resolve => {
    entry.handler('hanlin.host', parameters, (value, error) => {
      replies.push({value, error});
      resolve({value, error, replies});
    });
  });
}

test('bound action handlers retain their provider across overlapping async results', async () => {
  const first = provider(), second = provider();
  let release;
  const gate = new Promise(resolve => { release = resolve; });
  createHostServicesForBridge(first).registerRequestHandler('probe', 'inter-app.share', async request => {
    await gate;
    return {owner: 'first', caller: request.caller, parameters: request.parameters};
  });
  createHostServicesForBridge(second).registerRequestHandler('probe', 'inter-app.share',
    request => ({owner: 'second', parameters: request.parameters}));
  const pending = invoke(first, 'probe', '{"nonce":"a","nested":[true,null,{"n":2}]}');
  const secondReply = await invoke(second, 'probe', '{"nonce":"b"}');
  assert.deepEqual(JSON.parse(secondReply.value), {owner: 'second', parameters: {nonce: 'b'}});
  release();
  const firstReply = await pending;
  assert.deepEqual(JSON.parse(firstReply.value), {owner: 'first', caller: 'hanlin.host',
    parameters: {nonce: 'a', nested: [true, null, {n: 2}]}});
  assert.equal(first.handlers.get('probe').capability, 'inter-app.share');
  assert.equal(firstReply.replies.length, 1);
  assert.equal(secondReply.replies.length, 1);
});

test('malformed input and synchronous or asynchronous handler failures return one owned error', async () => {
  for (const [parameters, handler, expected] of [
    ['{', () => { throw new Error('must not execute malformed input'); }, /JSON|property|position/],
    ['{}', () => { throw new Error('synchronous probe'); }, /synchronous probe/],
    ['{}', async () => { throw new Error('asynchronous probe'); }, /asynchronous probe/],
  ]) {
    const owner = provider();
    createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', handler);
    const reply = await invoke(owner, 'probe', parameters);
    assert.equal(reply.value, null);
    assert.match(reply.error, expected);
    await Promise.resolve();
    assert.equal(reply.replies.length, 1);
  }
});

test('untyped invalid output is rejected at the existing native JSON boundary', async () => {
  const owner = provider();
  createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', () => undefined);
  const reply = await invoke(owner, 'probe', '{}');
  assert.equal(reply.value, null);
  assert.match(reply.error, /must return a JSON value/);
  assert.equal(reply.replies.length, 1);
});

test('non-string handler error messages fail once and retain the provider for the next request', async () => {
  const owner = provider();
  const failure = new Error('synthetic rejection');
  failure.message = null;
  let calls = 0;
  createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', request => {
    calls += 1;
    if (request.parameters.reject) throw failure;
    return {caller: request.caller, parameters: request.parameters};
  });
  const rejected = await invoke(owner, 'probe', '{"reject":true}');
  assert.equal(rejected.value, null);
  assert.equal(rejected.error, 'Action failed.');
  await Promise.resolve();
  assert.equal(rejected.replies.length, 1);
  const next = await invoke(owner, 'probe', '{"nonce":"after-non-string","nested":[true,null,3]}');
  assert.equal(next.error, null);
  assert.deepEqual(JSON.parse(next.value), {caller: 'hanlin.host',
    parameters: {nonce: 'after-non-string', nested: [true, null, 3]}});
  assert.equal(next.replies.length, 1);
  assert.equal(rejected.replies.length, 1);
  assert.equal(calls, 2);
});

test('unprintable handler rejections fail once while ordinary strings and later requests remain usable', async () => {
  const owner = provider();
  const unprintable = Object.create(null);
  let calls = 0;
  createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', async request => {
    calls += 1;
    if (request.parameters.reject === 'unprintable') throw unprintable;
    if (request.parameters.reject === 'string') throw 'ordinary rejection';
    return {caller: request.caller, parameters: request.parameters};
  });
  const rejected = await invoke(owner, 'probe', '{"reject":"unprintable"}');
  assert.equal(rejected.value, null);
  assert.equal(rejected.error, 'Action failed.');
  await Promise.resolve();
  assert.equal(rejected.replies.length, 1);
  const ordinary = await invoke(owner, 'probe', '{"reject":"string"}');
  assert.equal(ordinary.value, null);
  assert.equal(ordinary.error, 'ordinary rejection');
  assert.equal(ordinary.replies.length, 1);
  const next = await invoke(owner, 'probe', '{"nonce":"after-unprintable"}');
  assert.equal(next.error, null);
  assert.deepEqual(JSON.parse(next.value), {caller: 'hanlin.host', parameters: {nonce: 'after-unprintable'}});
  assert.equal(next.replies.length, 1);
  assert.equal(rejected.replies.length, 1);
  assert.equal(ordinary.replies.length, 1);
  assert.equal(calls, 3);
});

test('non-finite action results fail once and the same provider services the next request', async t => {
  const cases = [
    ['root NaN', NaN],
    ['root positive Infinity', Infinity],
    ['root negative Infinity', -Infinity],
    ['nested object NaN', {stats: {value: NaN}}],
    ['nested array positive Infinity', [1, Infinity, null]],
    ['nested object-array negative Infinity', {items: [{value: -Infinity}]}],
  ];
  for (const [label, value] of cases) {
    await t.test(label, async () => {
      const owner = provider();
      let calls = 0;
      createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', request => {
        calls += 1;
        if (request.parameters.invalid) return value;
        return {caller: request.caller, parameters: request.parameters};
      });
      const rejected = await invoke(owner, 'probe', '{"invalid":true}');
      assert.equal(rejected.value, null);
      assert.equal(rejected.error, 'Action result contains a non-finite number.');
      await Promise.resolve();
      assert.equal(rejected.replies.length, 1);
      const next = await invoke(owner, 'probe', '{"nonce":"after-non-finite","items":[null,true,3.25]}');
      assert.equal(next.error, null);
      assert.deepEqual(JSON.parse(next.value), {caller: 'hanlin.host',
        parameters: {nonce: 'after-non-finite', items: [null, true, 3.25]}});
      assert.equal(next.replies.length, 1);
      assert.equal(rejected.replies.length, 1);
      assert.equal(calls, 2);
      assert.equal(owner.handlers.get('probe').capability, 'inter-app.share');
    });
  }
});

test('finite numeric action results and explicit null retain their JSON value', async () => {
  for (const value of [
    null, 0, -23.75, Number.MIN_VALUE, Number.MAX_VALUE,
    [null, -3, 0.125, {text: 'kept', enabled: true}],
    {title: 'שלום🙂', values: [null, true, 4.5],
      nested: {smallest: Number.MIN_VALUE, largest: Number.MAX_VALUE}},
  ]) {
    const owner = provider();
    createHostServicesForBridge(owner).registerRequestHandler('probe', 'inter-app.share', () => value);
    const reply = await invoke(owner, 'probe', '{}');
    assert.equal(reply.error, null);
    assert.equal(typeof reply.value, 'string');
    assert.deepEqual(JSON.parse(reply.value), value);
    await Promise.resolve();
    assert.equal(reply.replies.length, 1);
  }
});
