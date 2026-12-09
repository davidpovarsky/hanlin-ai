import assert from 'node:assert/strict';
import test from 'node:test';
import { serveMiniAppActions } from '../src/miniapp-actions.ts';

async function oneRequest(handler, parameters = { query: 'שלום' }) {
  const operations = [];
  let reads = 0;
  const closed = new Error('test session closed');
  const invoke = async (operation, payload) => {
    operations.push({ operation, payload });
    if (operation === 'actions.next') {
      if (reads++) throw closed;
      return { id: 'request-1', action: 'search', caller: 'hanlin.host', parameters };
    }
    return { ok: true };
  };
  await assert.rejects(serveMiniAppActions(invoke, { search: handler }), error => error === closed);
  return operations;
}

test('registers handlers and returns the actual awaited result with the same invocation id', async () => {
  const ops = await oneRequest(async request => ({ received: request.parameters.query, total: 7 }));
  assert.deepEqual(ops[0], { operation: 'actions.register', payload: { names: ['search'] } });
  assert.deepEqual(ops.find(x => x.operation === 'actions.complete'), {
    operation: 'actions.complete', payload: { id: 'request-1', value: { received: 'שלום', total: 7 } }
  });
});

test('handler rejection is a failed reply and does not claim a successful value', async () => {
  const ops = await oneRequest(async () => { throw new Error('network failed'); });
  assert.deepEqual(ops.find(x => x.operation === 'actions.complete').payload,
    { id: 'request-1', error: 'network failed' });
});

test('non-JSON and cyclic results are explicit failures rather than lossy successes', async () => {
  const cyclic = {}; cyclic.self = cyclic;
  for (const value of [undefined, NaN, Infinity, { missing: undefined }, cyclic, 1n]) {
    const ops = await oneRequest(() => value);
    const completion = ops.find(x => x.operation === 'actions.complete').payload;
    assert.equal(completion.id, 'request-1');
    assert.equal(typeof completion.error, 'string');
    assert.equal(Object.hasOwn(completion, 'value'), false);
  }
});

// This is the original service's transport boundary, not an implementation of
// the Swift channel. Native cancellation/retirement is tested in its Swift suite.
const firstDelivery = {
  id: 'A09F34E4-9018-4AE6-9B20-81F6FA688BCB',
  deliveryID: '8C917B54-0D1A-4B31-8E96-59532E99D472',
  action: 'search', caller: 'hanlin.host', parameters: { query: 'first' }
};
const secondDelivery = {
  ...firstDelivery,
  id: '9A866AA4-D17F-4623-B902-A04C07CA87CD',
  deliveryID: '192DCC2E-96C5-4ABC-98CB-D0ED07606BC4',
  parameters: { query: 'second' }
};
function completionACK(request, disposition = 'completed') {
  return { ok: true, id: request.id, deliveryID: request.deliveryID, disposition };
}

test('a cancelled delivered invocation is acknowledged and the same service handles the next request', async () => {
  const operations = [];
  const started = Promise.withResolvers();
  const finishHandler = Promise.withResolvers();
  const closed = new Error('test session closed');
  const unknownInvocation = new Error('native unknownInvocation fixture');
  let reads = 0;
  let cancelled = false;
  const invoke = async (operation, payload) => {
    operations.push({ operation, payload });
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      if (reads === 0) { reads++; return firstDelivery; }
      if (reads === 1) { reads++; return secondDelivery; }
      throw closed;
    }
    assert.equal(operation, 'actions.complete');
    if (payload.id === firstDelivery.id) {
      assert.equal(cancelled, true);
      // The preserved legacy no-token completion is rejected after cancellation.
      if (payload.deliveryID !== firstDelivery.deliveryID) throw unknownInvocation;
      return completionACK(firstDelivery, 'cancelled');
    }
    assert.deepEqual(payload, {
      id: secondDelivery.id, deliveryID: secondDelivery.deliveryID, value: 'second-result'
    });
    return completionACK(secondDelivery);
  };
  const served = serveMiniAppActions(invoke, { search: async request => {
    if (request.id === firstDelivery.id) {
      started.resolve();
      await finishHandler.promise;
      return 'cancelled-first-result';
    }
    assert.equal(request.id, secondDelivery.id);
    return 'second-result';
  } });
  // Attach the expected terminal rejection before releasing the in-flight handler.
  const ended = assert.rejects(served, error => error === closed);
  await started.promise;
  assert.equal(reads, 1);
  cancelled = true;
  finishHandler.resolve();
  await ended;
  assert.equal(reads, 2);
  assert.deepEqual(operations.map(x => x.operation), [
    'actions.register', 'actions.next', 'actions.complete',
    'actions.next', 'actions.complete', 'actions.next'
  ]);
  assert.equal(operations.filter(x => x.operation === 'actions.register').length, 1);
});

test('the original loop awaits both its one handler and its completion ACK before reading again', async () => {
  const handlerStarted = Promise.withResolvers();
  const finishHandler = Promise.withResolvers();
  const completionStarted = Promise.withResolvers();
  const finishCompletion = Promise.withResolvers();
  const closed = new Error('test session closed');
  let reads = 0;
  let runningHandlers = 0;
  const invoke = async (operation, payload) => {
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      if (reads === 0) { reads++; return firstDelivery; }
      if (reads === 1) { reads++; return secondDelivery; }
      throw closed;
    }
    assert.equal(operation, 'actions.complete');
    assert.equal(runningHandlers, 0);
    if (payload.id === firstDelivery.id) {
      completionStarted.resolve();
      return await finishCompletion.promise;
    }
    return completionACK(secondDelivery);
  };
  const served = serveMiniAppActions(invoke, { search: async request => {
    runningHandlers++;
    assert.equal(runningHandlers, 1);
    if (request.id === firstDelivery.id) {
      handlerStarted.resolve();
      await finishHandler.promise;
    }
    runningHandlers--;
    return request.parameters.query;
  } });
  const ended = assert.rejects(served, error => error === closed);
  await handlerStarted.promise;
  assert.equal(reads, 1);
  finishHandler.resolve();
  await completionStarted.promise;
  assert.equal(reads, 1);
  finishCompletion.resolve(completionACK(firstDelivery));
  await ended;
  assert.equal(reads, 2);
  assert.equal(runningHandlers, 0);
});

test('a token-aware completion rejects malformed, unrelated or mismatched acknowledgements', async t => {
  const valid = completionACK(firstDelivery, 'cancelled');
  for (const [name, acknowledgement] of [
    ['wrong invocation', { ...valid, id: secondDelivery.id }],
    ['wrong delivery', { ...valid, deliveryID: secondDelivery.deliveryID }],
    ['missing delivery', { ok: true, id: firstDelivery.id, disposition: 'cancelled' }],
    ['unknown disposition', { ...valid, disposition: 'ignored' }],
    ['negative ACK', { ...valid, ok: false }],
    ['legacy ACK for a token-aware delivery', { ok: true }],
    ['null ACK', null],
    ['string ACK', 'cancelled']
  ]) {
    await t.test(name, async () => {
      let reads = 0;
      let completions = 0;
      const invoke = async operation => {
        if (operation === 'actions.register') return { ok: true };
        if (operation === 'actions.next') {
          assert.equal(reads++, 0, 'invalid ACK must not advance the service');
          return firstDelivery;
        }
        completions++;
        return acknowledgement;
      };
      await assert.rejects(serveMiniAppActions(invoke, { search: () => null }),
        /Invalid action completion acknowledgement/);
      assert.equal(reads, 1);
      assert.equal(completions, 1);
    });
  }
});

test('transport, authorization and native identity errors are never treated as cancellation', async t => {
  for (const message of ['unknownInvocation', 'invalid invocation id', 'unauthorized', 'transport disconnected']) {
    await t.test(message, async () => {
      const failure = new Error(message);
      let reads = 0;
      let completions = 0;
      const invoke = async operation => {
        if (operation === 'actions.register') return { ok: true };
        if (operation === 'actions.next') { reads++; return firstDelivery; }
        completions++;
        throw failure;
      };
      await assert.rejects(serveMiniAppActions(invoke, { search: () => null }), error => error === failure);
      assert.equal(reads, 1);
      assert.equal(completions, 1);
    });
  }
});

test('a token-aware handler failure remains a failed reply and the next request is serviced', async () => {
  const replies = [];
  const closed = new Error('test session closed');
  let reads = 0;
  const invoke = async (operation, payload) => {
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      if (reads === 0) { reads++; return firstDelivery; }
      if (reads === 1) { reads++; return secondDelivery; }
      throw closed;
    }
    replies.push(payload);
    return completionACK(payload.id === firstDelivery.id ? firstDelivery : secondDelivery);
  };
  await assert.rejects(serveMiniAppActions(invoke, { search: request => {
    if (request.id === firstDelivery.id) throw new Error('handler failed');
    return 'second-result';
  } }), error => error === closed);
  assert.deepEqual(replies, [
    { id: firstDelivery.id, deliveryID: firstDelivery.deliveryID, error: 'handler failed' },
    { id: secondDelivery.id, deliveryID: secondDelivery.deliveryID, value: 'second-result' }
  ]);
});

test('an invalid delivery token fails before invoking the handler or sending completion', async t => {
  for (const token of [null, '', 4, false]) {
    await t.test(JSON.stringify(token), async () => {
      let handlerCalls = 0;
      let completions = 0;
      const invoke = async operation => {
        if (operation === 'actions.register') return { ok: true };
        if (operation === 'actions.next') return { ...firstDelivery, deliveryID: token };
        completions++;
        throw new Error('invalid delivery reached completion');
      };
      await assert.rejects(serveMiniAppActions(invoke, { search: () => { handlerCalls++; return null; } }),
        /Invalid action delivery identity/);
      assert.equal(handlerCalls, 0);
      assert.equal(completions, 0);
    });
  }
});

test('an unversioned request cannot accept an unsolicited cancellation acknowledgement', async () => {
  let reads = 0;
  const invoke = async operation => {
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      assert.equal(reads++, 0);
      const { deliveryID, ...legacy } = firstDelivery;
      return legacy;
    }
    return completionACK(firstDelivery, 'cancelled');
  };
  await assert.rejects(serveMiniAppActions(invoke, { search: () => null }),
    /Invalid action completion acknowledgement/);
  assert.equal(reads, 1);
});

test('action result snapshot captures each getter once', async () => {
  let reads = 0;
  const value = {
    get count() {
      reads++;
      return reads === 1 ? 7 : NaN;
    }
  };
  const ops = await oneRequest(() => value);
  const completion = ops.find(x => x.operation === 'actions.complete').payload;
  assert.deepEqual(completion, { id: 'request-1', value: { count: 7 } });
  assert.equal(reads, 1);
});

test('action result snapshot ignores hidden serialization hooks', async () => {
  let calls = 0;
  const value = { count: 7 };
  Object.defineProperty(value, 'toJSON', {
    value() {
      calls++;
      return { count: NaN };
    }
  });
  const ops = await oneRequest(() => value);
  const completion = ops.find(x => x.operation === 'actions.complete').payload;
  assert.deepEqual(completion, { id: 'request-1', value: { count: 7 } });
  assert.equal(calls, 0);
});

test('snapshot walk preserves null-prototype objects, shared values and own special keys', async () => {
  const shared = { count: 7, text: 'שלום🙂' };
  const value = Object.create(null);
  value.left = shared;
  value.right = shared;
  value.constructor = 'ordinary JSON data';
  Object.defineProperty(value, '__proto__', { value: { safe: true }, enumerable: true });
  const ops = await oneRequest(() => value);
  const completion = ops.find(x => x.operation === 'actions.complete').payload;
  const expected = JSON.parse('{"left":{"count":7,"text":"שלום🙂"},"right":{"count":7,"text":"שלום🙂"},"constructor":"ordinary JSON data","__proto__":{"safe":true}}');
  assert.equal(completion.id, 'request-1');
  assert.deepEqual(completion.value, expected);
  assert.equal(Object.hasOwn(completion.value, '__proto__'), true);
  assert.equal(Object.getPrototypeOf(completion.value), Object.prototype);
  assert.equal(Object.getPrototypeOf(value), null);
  assert.equal(value.left, shared);
  assert.equal(value.right, shared);
});

test('snapshot walk preserves original rejection rules for nested and non-plain values', async () => {
  const sparse = new Array(1);
  const cyclic = []; cyclic.push(cyclic);
  const inherited = Object.create({ inherited: true }); inherited.count = 7;
  const invalid = [
    ['nested non-finite', { value: [NaN] }],
    ['nested undefined', { value: [undefined] }],
    ['sparse array', sparse],
    ['cyclic array', cyclic],
    ['non-plain object', inherited],
    ['date instance', new Date(0)],
    ['function', { value() {} }],
    ['symbol', { value: Symbol('synthetic') }],
  ];
  for (const [label, value] of invalid) {
    const ops = await oneRequest(() => value);
    const completion = ops.find(x => x.operation === 'actions.complete').payload;
    assert.equal(completion.id, 'request-1', label);
    assert.equal(typeof completion.error, 'string', label);
    assert.equal(Object.hasOwn(completion, 'value'), false, label);
  }
});

test('handler-side identity mutation preserves the delivered id in a successful reply', async () => {
  let delivered;
  const ops = await oneRequest(async request => {
    delivered = request;
    request.id = 'handler-local-note';
    request.deliveryID = 'handler-local-token';
    await Promise.resolve();
    return { received: request.parameters.query, total: 7 };
  });
  assert.equal(delivered.id, 'handler-local-note', 'the public invocation object is not frozen or rewritten');
  assert.equal(delivered.deliveryID, 'handler-local-token');
  assert.deepEqual(ops.find(x => x.operation === 'actions.complete').payload,
    { id: 'request-1', value: { received: 'שלום', total: 7 } });
});

test('handler-side identity mutation preserves the delivered id in a failed reply', async () => {
  const failure = new Error('synthetic handler failure');
  let delivered;
  const ops = await oneRequest(async request => {
    delivered = request;
    request.id = 'handler-local-note';
    await Promise.resolve();
    throw failure;
  });
  assert.equal(delivered.id, 'handler-local-note');
  assert.deepEqual(ops.find(x => x.operation === 'actions.complete').payload,
    { id: 'request-1', error: failure.message });
});

test('completion ACK uses the delivered id after handler return and then services the next request', async () => {
  const first = { ...firstDelivery, parameters: { ...firstDelivery.parameters } };
  const second = { ...secondDelivery, parameters: { ...secondDelivery.parameters } };
  const completionStarted = Promise.withResolvers();
  const finishCompletion = Promise.withResolvers();
  const closed = new Error('test session closed');
  const operations = [];
  let reads = 0;
  let delivered;
  const invoke = async (operation, payload) => {
    operations.push({ operation, payload });
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      if (reads === 0) { reads++; return first; }
      if (reads === 1) { reads++; return second; }
      throw closed;
    }
    assert.equal(operation, 'actions.complete');
    if (payload.id === firstDelivery.id) {
      assert.deepEqual(payload, {
        id: firstDelivery.id, deliveryID: firstDelivery.deliveryID, value: 'first-result'
      });
      completionStarted.resolve();
      return await finishCompletion.promise;
    }
    assert.deepEqual(payload, {
      id: secondDelivery.id, deliveryID: secondDelivery.deliveryID, value: 'second-result'
    });
    return completionACK(secondDelivery);
  };
  const served = serveMiniAppActions(invoke, { search: request => {
    if (request === first) {
      delivered = request;
      return 'first-result';
    }
    assert.equal(request, second);
    return 'second-result';
  } });
  const ended = assert.rejects(served, error => error === closed);
  await completionStarted.promise;
  assert.equal(reads, 1, 'the service still waits for the first completion ACK');
  delivered.id = 'handler-local-note-after-return';
  delivered.deliveryID = 'handler-local-token-after-return';
  finishCompletion.resolve(completionACK(firstDelivery));
  await ended;
  assert.equal(reads, 2);
  assert.equal(delivered.id, 'handler-local-note-after-return');
  assert.deepEqual(operations.map(x => x.operation), [
    'actions.register', 'actions.next', 'actions.complete',
    'actions.next', 'actions.complete', 'actions.next'
  ]);
});

test('an unformattable handler rejection is a failed reply and the next request is serviced', async () => {
  const rejection = Object.create(null);
  rejection.reason = 'synthetic unavailable';
  const replies = [];
  const operations = [];
  const closed = new Error('test session closed');
  let reads = 0;
  const invoke = async (operation, payload) => {
    operations.push(operation);
    if (operation === 'actions.register') return { ok: true };
    if (operation === 'actions.next') {
      if (reads === 0) { reads++; return firstDelivery; }
      if (reads === 1) { reads++; return secondDelivery; }
      throw closed;
    }
    assert.equal(operation, 'actions.complete');
    replies.push(payload);
    return completionACK(payload.id === firstDelivery.id ? firstDelivery : secondDelivery);
  };
  await assert.rejects(serveMiniAppActions(invoke, { search: request => {
    if (request.id === firstDelivery.id) throw rejection;
    return 'second-result';
  } }), error => error === closed);
  assert.deepEqual(replies, [
    { id: firstDelivery.id, deliveryID: firstDelivery.deliveryID, error: 'Action failed.' },
    { id: secondDelivery.id, deliveryID: secondDelivery.deliveryID, value: 'second-result' }
  ]);
  assert.deepEqual(operations, [
    'actions.register', 'actions.next', 'actions.complete',
    'actions.next', 'actions.complete', 'actions.next'
  ]);
});

test('an unreadable Error message still produces a failed completion', async () => {
  const rejection = new Error('synthetic failure');
  Object.defineProperty(rejection, 'message', {
    get() { throw new Error('synthetic display unavailable'); }
  });
  const ops = await oneRequest(() => { throw rejection; });
  assert.deepEqual(ops.find(x => x.operation === 'actions.complete').payload,
    { id: 'request-1', error: 'Action failed.' });
});

test('a non-string Error message cannot become a successful reply', async () => {
  const rejection = new Error('synthetic failure');
  rejection.message = { reason: 'synthetic non-string display' };
  const ops = await oneRequest(() => { throw rejection; });
  const completion = ops.find(x => x.operation === 'actions.complete').payload;
  assert.deepEqual(completion, { id: 'request-1', error: 'Action failed.' });
  assert.equal(typeof completion.error, 'string');
  assert.equal(Object.hasOwn(completion, 'value'), false);
});

test('ordinary Error and string rejections retain their exact display text', async () => {
  for (const rejection of [new Error('synthetic failure'), new Error(''), 'synthetic string', '']) {
    const expected = rejection instanceof Error ? rejection.message : rejection;
    const ops = await oneRequest(() => { throw rejection; });
    assert.deepEqual(ops.find(x => x.operation === 'actions.complete').payload,
      { id: 'request-1', error: expected });
  }
});
