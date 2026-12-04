import test from 'node:test';
import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
import { createHostToolProviders } from './tool-wire.mjs';

test('React MCP requests reach the original Host and retain structured results', async () => {
  const calls = [];
  const result = { title: 'שלום', rows: [{ accepted: true, amount: 7, optional: null }] };
  const { reactToolProvider } = createHostToolProviders(async body => {
    calls.push(body); return result;
  });
  const response = await reactToolProvider.callTool({
    name: 'lookup', arguments: { query: 'שלום', options: [true, 7, null] },
  });
  assert.deepEqual(calls, [{
    kind: 'tool', name: 'lookup', args: { query: 'שלום', options: [true, 7, null] },
  }]);
  assert.deepEqual(response, { structuredContent: result });
});

test('native lang-core preserves its positional request and raw Host result', async () => {
  const calls = [], result = { title: 'Original host result' };
  const { nativeToolProvider } = createHostToolProviders(async body => {
    calls.push(body); return result;
  });
  assert.equal(await nativeToolProvider.callTool('lookup', { query: 'native' }), result);
  assert.deepEqual(calls, [{ kind: 'tool', name: 'lookup', args: { query: 'native' } }]);
});

test('React omitted arguments are an empty Host object', async () => {
  const calls = [];
  const { reactToolProvider } = createHostToolProviders(async body => {
    calls.push(body); return null;
  });
  assert.deepEqual(await reactToolProvider.callTool({ name: 'clock' }), { structuredContent: null });
  assert.deepEqual(calls, [{ kind: 'tool', name: 'clock', args: {} }]);
});

test('both renderers preserve a rejected Host permission without a success envelope', async () => {
  const denial = new Error('Original host denied the request'), calls = [];
  const { nativeToolProvider, reactToolProvider } = createHostToolProviders(async body => {
    calls.push(body); throw denial;
  });
  await assert.rejects(reactToolProvider.callTool({ name: 'write', arguments: { value: 1 } }),
    error => error === denial);
  await assert.rejects(nativeToolProvider.callTool('write', { value: 2 }),
    error => error === denial);
  assert.deepEqual(calls, [
    { kind: 'tool', name: 'write', args: { value: 1 } },
    { kind: 'tool', name: 'write', args: { value: 2 } },
  ]);
});

test('both original provider shapes retain the same typed invocation and generation', async () => {
  const calls = [], result = { title: 'Real host result' };
  const { nativeToolProvider, reactToolProvider } = createHostToolProviders(async body => {
    calls.push(body); return result;
  }, { generation: 7, isCurrent: () => true, crypto: webcrypto });
  const invocation = nativeToolProvider.createInvocationContext({ purpose: 'query', statementID: 'results' });
  assert.ok(Object.isFrozen(invocation));
  assert.equal(await nativeToolProvider.callTool('lookup', { text: 'שלום' }, invocation), result);
  assert.deepEqual(await reactToolProvider.callTool({ name: 'lookup', arguments: { text: 'שלום' },
    hanlinInvocation: invocation }), { structuredContent: result });
  assert.equal(calls.length, 2);
  for (const body of calls) {
    assert.equal(body.invocation, invocation);
    assert.equal(body.generation, 7);
    assert.equal(body.invocation.purpose, 'query');
    assert.equal(body.invocation.statementID, 'results');
    assert.deepEqual(body.args, { text: 'שלום' });
  }
});

test('new logical invocations use WebCrypto including file-origin getRandomValues', () => {
  for (const crypto of [webcrypto, { getRandomValues: webcrypto.getRandomValues.bind(webcrypto) }]) {
    const { nativeToolProvider } = createHostToolProviders(() => assert.fail('identity creation must not invoke a tool'),
      { generation: 1, isCurrent: () => true, crypto });
    const one = nativeToolProvider.createInvocationContext({ purpose: 'explicitAction', statementID: 'save' });
    const two = nativeToolProvider.createInvocationContext({ purpose: 'explicitAction', statementID: 'save' });
    assert.match(one.invocationID, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
    assert.notEqual(one.invocationID, two.invocationID);
    assert.equal(one.purpose, 'explicitAction');
  }
  const { nativeToolProvider } = createHostToolProviders(() => assert.fail('missing crypto must fail before dispatch'),
    { generation: 1, isCurrent: () => true, crypto: {} });
  assert.throws(() => nativeToolProvider.createInvocationContext({ purpose: 'query', statementID: 'read' }),
    /Secure tool invocation identity unavailable/);
});

test('typed provider rejects missing, malformed, unknown-purpose and replaced contexts', () => {
  const { nativeToolProvider } = createHostToolProviders(() => assert.fail('invalid metadata must not reach Host'),
    { generation: 2, isCurrent: () => true, crypto: webcrypto });
  const valid = nativeToolProvider.createInvocationContext({ purpose: 'query', statementID: 'read' });
  for (const invalid of [undefined, null, [], { ...valid, version: 2 }, { ...valid, purpose: 'automatic' },
    { ...valid, generation: 1 }, { ...valid, generation: true }, { ...valid, statementID: '' },
    { ...valid, invocationID: 'read-1' }, { ...valid, invocationID: 1 },
    { ...valid, invocationID: [valid.invocationID] },
    { ...valid, invocationID: { toString: () => valid.invocationID } },
    { ...valid, invocationID: 'ca5e2dcf-4f82-1cbe-b0c7-99142c6a7921' },
    { ...valid, invocationID: 'ca5e2dcf-4f82-4cbe-10c7-99142c6a7921' },
    { ...valid, identity: 'forged' }]) {
    assert.throws(() => nativeToolProvider.callTool('lookup', {}, invalid), /Invalid tool invocation context/);
  }
});

test('generation replacement rejects before dispatch and after an in-flight reply', async () => {
  let current = true, complete, calls = 0;
  const { nativeToolProvider } = createHostToolProviders(() => {
    calls++; return new Promise(resolve => { complete = resolve; });
  }, { generation: 3, isCurrent: () => current, crypto: webcrypto });
  const invocation = nativeToolProvider.createInvocationContext({ purpose: 'query', statementID: 'read' });
  const pending = nativeToolProvider.callTool('lookup', {}, invocation);
  current = false;
  complete({ title: 'Late old result' });
  await assert.rejects(pending, /Presentation replaced/);
  assert.throws(() => nativeToolProvider.callTool('lookup', {}, invocation), /Presentation replaced/);
  assert.throws(() => nativeToolProvider.createInvocationContext({ purpose: 'query', statementID: 'read' }),
    /Presentation replaced/);
  assert.equal(calls, 1);
});

test('an uncertain action is never retried by the wire and its context remains unchanged', async () => {
  const calls = [], lostACK = new Error('Host completed; acknowledgement lost');
  const { nativeToolProvider } = createHostToolProviders(async body => { calls.push(body); throw lostACK; },
    { generation: 4, isCurrent: () => true, crypto: webcrypto });
  const invocation = nativeToolProvider.createInvocationContext({ purpose: 'explicitAction', statementID: 'save' });
  await assert.rejects(nativeToolProvider.callTool('save', { value: 8 }, invocation), error => error === lostACK);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(calls.length, 1);
  assert.equal(calls[0].invocation, invocation);
  // If the original invocation owner deliberately presents the same context,
  // the transport does not mint a replacement receipt identity of its own.
  await assert.rejects(nativeToolProvider.callTool('save', { value: 8 }, invocation), error => error === lostACK);
  assert.equal(calls.length, 2);
  assert.equal(calls[1].invocation, invocation);
});
