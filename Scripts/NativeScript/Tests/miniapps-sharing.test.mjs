import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHostServices } from '../../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.mjs';

test('cross-app facade keeps each captured native session and all payload bytes', async () => {
  const seen = [];
  const bridge = id => ({
    sendRequestActionCapabilityPayloadJSONCompletion(target, operation, capability, payload, completion) {
      seen.push({ id, target, operation, capability, payload: JSON.parse(payload) });
      completion(JSON.stringify(operation === 'miniapps.context' ? { id } : { ok: true }), null);
    }
  });
  globalThis.HanlinNativeServicesBridge = { activeSessionBridge: () => bridge('first') };
  const first = createHostServices().miniapps;
  globalThis.HanlinNativeServicesBridge = { activeSessionBridge: () => bridge('second') };
  const second = createHostServices().miniapps;
  assert.deepEqual(await first.getContext(), { id: 'first' });
  assert.deepEqual(await second.getContext(), { id: 'second' });
  const output = { operation: 'replaceSelection', items: [{kind: 'text', text: 'עברית 👨‍👩‍👧'}] };
  await first.complete(output);
  await second.writeAttachment({base64: 'AP+A', name: 'מקור.bin'});
  await first.readAttachment('attachment-uuid');
  await second.cancel();
  assert.deepEqual(seen.map(x => x.id), ['first','second','first','first','second','first','second','second']);
  assert.ok(seen.every(x => x.target === 'hanlin.cross-app' && x.capability === 'miniapps'));
  assert.deepEqual(seen[2].payload, output);
  assert.equal(seen[4].payload.base64, 'AP+A');
  assert.deepEqual(seen[5].payload, { id: 'attachment-uuid' });
  delete globalThis.HanlinNativeServicesBridge;
});

test('native errors and invalid replies reject without inventing completion', async () => {
  for (const [receipt,error,expected] of [[null, 'native failure', /native failure/], [null,null,/no receipt/], ['broken',null,/invalid JSON/]]) {
    globalThis.HanlinNativeServicesBridge = { activeSessionBridge: () => ({
      sendRequestActionCapabilityPayloadJSONCompletion(target, operation, capability, payload, completion) {
        completion(receipt,error);
      }
    })};
    await assert.rejects(createHostServices().miniapps.complete('text'), expected);
  }
  delete globalThis.HanlinNativeServicesBridge;
});

test('MiniApps commit acknowledgments reject invalid JSON receipts without returning', async t => {
  const receipts = [
    ['false acknowledgment', {ok: false}],
    ['missing acknowledgment', {}],
    ['JSON null', null],
    ['string acknowledgment', {ok: 'true'}],
    ['array receipt', []],
    ['scalar receipt', true],
  ];
  for (const operation of ['complete', 'cancel']) {
    for (const [label, receipt] of receipts) {
      await t.test(operation + ': ' + label, async () => {
        const previous = globalThis.HanlinNativeServicesBridge;
        const calls = [];
        let nextReceipt = receipt;
        const output = {operation: 'replaceSelection', items: [{kind: 'text', text: 'עברית🙂'}]};
        globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
          sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, payload, completion) {
            calls.push({target, action, capability, payload: JSON.parse(payload)});
            completion(JSON.stringify(action === 'miniapps.return' ? {ok: true} : nextReceipt), null);
          },
        })};
        try {
          const miniapps = createHostServices().miniapps;
          const invoke = () => operation === 'complete' ? miniapps.complete(output) : miniapps.cancel();
          const outcome = await invoke().then(value => ({value}), error => ({error}));
          assert.deepEqual(calls.map(call => call.action), ['miniapps.' + operation]);
          assert.ok(outcome.error instanceof Error);
          assert.match(outcome.error.message, /not acknowledged/);
          nextReceipt = {ok: true, marker: 'after-rejected-ack'};
          assert.deepEqual(await invoke(), nextReceipt);
          await Promise.resolve();
          assert.deepEqual(calls.map(call => call.action),
            ['miniapps.' + operation, 'miniapps.' + operation, 'miniapps.return']);
          assert.ok(calls.every(call => call.target === 'hanlin.cross-app' && call.capability === 'miniapps'));
          assert.deepEqual(calls[0].payload, operation === 'complete' ? output : {});
          assert.deepEqual(calls[1].payload, calls[0].payload);
        } finally {
          if (previous === undefined) delete globalThis.HanlinNativeServicesBridge;
          else globalThis.HanlinNativeServicesBridge = previous;
        }
      });
    }
  }
});

test('MiniApps waits for its captured session acknowledgment before returning', async () => {
  for (const operation of ['complete', 'cancel']) {
    const previous = globalThis.HanlinNativeServicesBridge;
    const calls = [];
    let acknowledge;
    let otherCalls = 0;
    globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
      sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, payload, completion) {
        calls.push({target, action, capability, payload: JSON.parse(payload)});
        if (action === 'miniapps.return') completion(null, 'return failed after committed acknowledgment');
        else acknowledge = completion;
      },
    })};
    try {
      const miniapps = createHostServices().miniapps;
      const output = 'later accepted output';
      const pending = operation === 'complete' ? miniapps.complete(output) : miniapps.cancel();
      let settled = false;
      void pending.then(() => { settled = true; }, () => { settled = true; });
      globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
        sendRequestActionCapabilityPayloadJSONCompletion() { otherCalls += 1; },
      })};
      await Promise.resolve();
      assert.equal(settled, false);
      assert.equal(typeof acknowledge, 'function');
      assert.deepEqual(calls.map(call => call.action), ['miniapps.' + operation]);
      const accepted = {ok: true, marker: 'acknowledged-original-session'};
      acknowledge(JSON.stringify(accepted), null);
      assert.deepEqual(await pending, accepted);
      await Promise.resolve();
      assert.equal(settled, true);
      assert.deepEqual(calls.map(call => call.action), ['miniapps.' + operation, 'miniapps.return']);
      assert.equal(otherCalls, 0);
      assert.deepEqual(calls[0].payload, operation === 'complete' ? output : {});
      assert.ok(calls.every(call => call.target === 'hanlin.cross-app' && call.capability === 'miniapps'));
    } finally {
      if (previous === undefined) delete globalThis.HanlinNativeServicesBridge;
      else globalThis.HanlinNativeServicesBridge = previous;
    }
  }
});

test('MiniApps native commit errors preserve failure and never request return', async () => {
  for (const operation of ['complete', 'cancel']) {
    for (const receipt of [null, JSON.stringify({ok: true})]) {
      const previous = globalThis.HanlinNativeServicesBridge;
      const calls = [];
      globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
        sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, payload, completion) {
          calls.push({target, action, capability, payload: JSON.parse(payload)});
          completion(receipt, 'synthetic native commit failure');
        },
      })};
      try {
        const miniapps = createHostServices().miniapps;
        await assert.rejects(operation === 'complete' ? miniapps.complete('output') : miniapps.cancel(),
          error => error instanceof Error && error.message === 'synthetic native commit failure');
        assert.deepEqual(calls.map(call => call.action), ['miniapps.' + operation]);
        assert.ok(calls.every(call => call.target === 'hanlin.cross-app' && call.capability === 'miniapps'));
      } finally {
        if (previous === undefined) delete globalThis.HanlinNativeServicesBridge;
        else globalThis.HanlinNativeServicesBridge = previous;
      }
    }
  }
});
