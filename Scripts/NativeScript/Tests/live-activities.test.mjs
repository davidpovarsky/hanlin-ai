import test from 'node:test';
import assert from 'node:assert/strict';
import {createHostServices} from '../../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.mjs';

test('Live Activity operations stay bound to their owning native session and return its actual values', async () => {
  const calls = [];
  const bridge = {
    sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, payload, done) {
      calls.push({target, action, capability, payload: JSON.parse(payload)});
      const response = action === 'liveActivities.areEnabled' ? {enabled: true}
        : action === 'liveActivities.start' ? {activityID: 'actual-native-id'}
        : action === 'liveActivities.list' ? {activityIDs: ['actual-native-id']}
        : {ok: true};
      done(JSON.stringify(response), null);
    },
  };
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => bridge};
  const host = createHostServices();
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => {
    throw new Error('A later session must never be used.');
  }};
  assert.equal(await host.liveActivities.areEnabled(), true);
  const root = {kind: 'text', properties: {text: 'שלום🙂'}};
  assert.deepEqual(await host.liveActivities.start({root, state: {count: 3}, actionEntrypointID: 'appIntents'}), {activityID: 'actual-native-id'});
  assert.deepEqual(await host.liveActivities.list(), ['actual-native-id']);
  assert.deepEqual(await host.liveActivities.update('actual-native-id', {state: {count: 4}}), {ok: true});
  assert.deepEqual(await host.liveActivities.end('actual-native-id', {dismissAfterSeconds: 0}), {ok: true});
  assert.equal(calls.length, 5);
  assert.ok(calls.every(call => call.target === 'hanlin.host-services' && call.capability === 'live-activity'));
  assert.deepEqual(calls[1].payload, {root, state: {count: 3}, actionEntrypointID: 'appIntents'});
  assert.deepEqual(calls[3].payload, {state: {count: 4}, activityID: 'actual-native-id'});
  delete globalThis.HanlinNativeServicesBridge;
});

test('The typed facade propagates an actual native failure without a fabricated activity id', async () => {
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
    sendRequestActionCapabilityPayloadJSONCompletion(_target, _action, _capability, _payload, done) {
      done(null, 'Live Activities are disabled by the system.');
    },
  })};
  const host = createHostServices();
  await assert.rejects(host.liveActivities.start({root: {kind: 'text', properties: {text: 'test'}}}),
    /disabled by the system/);
  delete globalThis.HanlinNativeServicesBridge;
});


test('Live Activity state rejects non-finite JSON before native dispatch', async t => {
  for (const operation of ['start', 'update', 'end']) {
    for (const [label, value] of [['NaN', NaN], ['positive infinity', Infinity], ['negative infinity', -Infinity]]) {
      for (const location of ['direct', 'nested']) {
        await t.test(operation + ': ' + label + ': ' + location, async () => {
          const calls = [];
          const receipt = operation === 'start' ? {activityID: 'native-state-fixture', revision: 7} : {ok: true, revision: 7};
          globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
            sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, json, done) {
              calls.push({target, action, capability, payload: JSON.parse(json)});
              done(JSON.stringify(receipt), null);
            },
          })};
          try {
            const host = createHostServices();
            const root = {kind: 'text', properties: {text: 'state'}};
            const call = state => operation === 'start' ? host.liveActivities.start({root, state})
              : host.liveActivities[operation]('native-state-fixture', {state});
            const state = location === 'direct' ? value : {items: [{value}]};
            let pending;
            assert.doesNotThrow(() => { pending = call(state); });
            assert.equal(typeof pending.then, 'function', 'Serialization errors must reject the existing Promise');
            const attempted = await pending.then(value => ({value}), error => ({error}));
            assert.deepEqual(calls, [], 'Invalid state must not reach the native Live Activity provider');
            assert.equal(attempted.error?.message, 'Live Activity payload contains a non-finite number.');
            assert.equal(Object.hasOwn(attempted, 'value'), false);
            assert.equal(Object.is(location === 'direct' ? state : state.items[0].value, value), true);

            const valid = {items: [null, {value: 3.5}]};
            assert.deepEqual(await call(valid), receipt);
            assert.deepEqual(calls, [{
              target: 'hanlin.host-services', action: 'liveActivities.' + operation, capability: 'live-activity',
              payload: operation === 'start' ? {root, state: valid} : {state: valid, activityID: 'native-state-fixture'},
            }]);
          } finally {
            delete globalThis.HanlinNativeServicesBridge;
          }
        });
      }
    }
  }
});

test('Live Activity state preserves null and finite values with complete native receipts', async () => {
  const calls = [];
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
    sendRequestActionCapabilityPayloadJSONCompletion(target, action, capability, json, done) {
      const payload = JSON.parse(json);
      calls.push({target, action, capability, payload});
      done(JSON.stringify({activityID: 'native-preserved-id', ok: true, revision: 19, state: payload.state}), null);
    },
  })};
  try {
    const host = createHostServices();
    const root = {kind: 'text', properties: {text: 'שלום 🙂'}};
    const states = [null, 0, -3.5, {
      empty: '', enabled: true, absent: null, largest: Number.MAX_VALUE, smallest: Number.MIN_VALUE,
      items: [null, 42, {score: 0.125, children: []}],
    }];
    for (const operation of ['start', 'update', 'end']) {
      for (const state of states) {
        const payload = operation === 'start' ? {root, state} : {state, activityID: 'native-preserved-id'};
        const result = operation === 'start' ? await host.liveActivities.start(payload)
          : await host.liveActivities[operation]('native-preserved-id', {state});
        assert.deepEqual(result, {activityID: 'native-preserved-id', ok: true, revision: 19, state});
        assert.deepEqual(calls.at(-1), {
          target: 'hanlin.host-services', action: 'liveActivities.' + operation, capability: 'live-activity', payload,
        });
      }
    }
    assert.equal(calls.length, 12, 'One native dispatch per accepted request');
  } finally {
    delete globalThis.HanlinNativeServicesBridge;
  }
});

test('Live Activity state preserves native failures without retrying', async () => {
  const calls = [];
  globalThis.HanlinNativeServicesBridge = {activeSessionBridge: () => ({
    sendRequestActionCapabilityPayloadJSONCompletion(_target, action, _capability, json, done) {
      calls.push({action, payload: JSON.parse(json)});
      done(null, 'Native Live Activity fixture rejected ' + action);
    },
  })};
  try {
    const host = createHostServices();
    for (const operation of ['start', 'update', 'end']) {
      const request = {root: {kind: 'text', properties: {text: 'valid'}}, state: {count: 1}};
      const pending = operation === 'start' ? host.liveActivities.start(request)
        : host.liveActivities[operation]('native-existing-id', request);
      await assert.rejects(pending, error => error.message === 'Native Live Activity fixture rejected liveActivities.' + operation);
      assert.equal(calls.at(-1).action, 'liveActivities.' + operation);
      if (operation !== 'start') assert.equal(calls.at(-1).payload.activityID, 'native-existing-id');
    }
    assert.equal(calls.length, 3, 'Native rejection must not retry or request another activity');
  } finally {
    delete globalThis.HanlinNativeServicesBridge;
  }
});
