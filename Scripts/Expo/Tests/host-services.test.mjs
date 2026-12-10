import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import vm from 'node:vm';
import ts from '../node_modules/typescript/lib/typescript.js';

const require = createRequire(new URL('../package.json', import.meta.url));
const moduleSources = new Map(await Promise.all(
  ['host-services', 'miniapp-actions', 'miniapp-assistant', 'apple-services'].map(async name => [
    './' + name,
    await readFile(new URL('../../../Packages/HanlinExpoUI/src/' + name + '.ts', import.meta.url), 'utf8'),
  ])));
function facade(native) {
  const modules = new Map();
  function load(name) {
    if (name === 'base64-js') return require(name);
    if (name === 'expo') return {requireNativeModule(name) {
      assert.equal(name, 'HanlinHostServices'); return native;
    }};
    if (modules.has(name)) return modules.get(name);
    assert.ok(moduleSources.has(name), 'Unexpected facade dependency: ' + name);
    const compiled = ts.transpileModule(moduleSources.get(name), {reportDiagnostics: true,
      compilerOptions: {strict: true, target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS}});
    assert.equal(compiled.diagnostics.length, 0);
    const exports = {};
    modules.set(name, exports);
    // Load the real shared facade modules. Deliberately no browser atob/btoa or Node Buffer.
    vm.runInNewContext(compiled.outputText, {exports, Uint8Array, Date, require: load});
    return exports;
  }
  return load('./host-services').hostServices;
}

test('file bytes roundtrip without browser globals, including empty and all byte values', async () => {
  const files = new Map();
  const host = facade({async invoke(operation, json) {
    const payload = JSON.parse(json);
    assert.equal(payload.area, 'documents');
    if (operation === 'files.write') { files.set(payload.path, payload.base64); return '{"ok":true}'; }
    assert.equal(operation, 'files.read');
    return JSON.stringify({base64: files.get(payload.path) ?? null});
  }});
  for (const bytes of [new Uint8Array(0), Uint8Array.from({length: 256}, (_, i) => i),
    Uint8Array.from({length: 131_073}, (_, i) => i % 256)]) {
    await host.writeFile('roundtrip.bin', bytes, 'documents');
    const actual = await host.readFile('roundtrip.bin', 'documents');
    assert.deepEqual([...actual], [...bytes]);
  }
  assert.equal(await host.readFile('missing.bin', 'documents'), null);
});

test('native rejection is preserved; absent Base64 stays distinct from empty data', async () => {
  const expected = new Error('native fixture rejection');
  await assert.rejects(facade({async invoke() { throw expected; }}).writeFile('x', new Uint8Array()), error => error === expected);
  assert.equal(await facade({async invoke() { return '{}'; }}).readFile('missing'), null);
  assert.deepEqual([...await facade({async invoke() { return '{"base64":""}'; }}).readFile('empty')], []);
});

test('Expo assistant uses the actual shared facade through the bound native module', async () => {
  const calls = [];
  const events = [{type: 'text', text: 'native reply'},
    {type: 'finish', finishReason: 'stop', usage: {cachedInputTokens: 8, cacheWriteTokens: 3}}];
  const host = facade({async invoke(operation, json) {
    calls.push({operation, payload: JSON.parse(json)});
    return JSON.stringify(operation === 'assistant.start' ? {requestID: 'expo-owned'} : {event: events.shift()});
  }});
  const result = await host.assistant.generate({messages: [{role: 'user', content: 'hello'}]});
  assert.equal(result.text, 'native reply');
  assert.equal(result.usage.cachedInputTokens, 8);
  assert.equal(result.usage.cacheWriteTokens, 3);
  assert.deepEqual(calls.map(call => call.operation), ['assistant.start', 'assistant.next', 'assistant.next']);
  assert.ok(calls.slice(1).every(call => call.payload.requestID === 'expo-owned'));
});


test('Apple facade preserves complete native envelopes and schema revisions', async () => {
  const calls = [];
  const host = facade({async invoke(operation, json) {
    const payload = JSON.parse(json); calls.push({operation, payload});
    return operation === 'apple.catalog' ? '[{"operationID":"contacts.search","frameworks":["Contacts"]}]'
      : '{"operation":"create","committed":true,"contacts":[{"identifier":"native-only","displayName":"שלום 🙂"}]}';
  }});
  const catalog = await host.apple.catalog({family: 'contacts', consumer: 'expo'});
  assert.equal(catalog[0].operationID, 'contacts.search');
  const result = await host.apple.invoke('contacts.create', {item: {givenName: 'שלום 🙂'}});
  assert.equal(result.committed, true); assert.equal(result.contacts[0].identifier, 'native-only');
  assert.deepEqual(calls, [
    {operation: 'apple.catalog', payload: {family: 'contacts', consumer: 'expo'}},
    {operation: 'apple.invoke', payload: {operationID: 'contacts.create', parameters: {item: {givenName: 'שלום 🙂'}}, schemaRevision: 1}}
  ]);
});
test('Apple facade does not retry rejected mutations or suppress native failures', async () => {
  const expected = new Error('OS permission denied');
  let calls = 0;
  const host = facade({async invoke() { calls++; throw expected; }});
  await assert.rejects(host.apple.invoke('contacts.delete', {identifier: 'stable-id'}), error => error === expected);
  assert.equal(calls, 1);
  await assert.rejects(host.apple.invoke('system.information', []), /parameters/);
  await assert.rejects(host.apple.invoke('', {}), /operationID/);
  await assert.rejects(host.apple.invoke('system.information', {}, {schemaRevision: 0}), /schemaRevision/);
  assert.equal(calls, 1, 'Invalid arguments must not reach native code');
});


test('Apple shared Expo facade rejects lossy JSON instead of changing native intent', async () => {
  let calls = 0;
  const host = facade({async invoke() { calls++; return '{}'; }});
  for (const seconds of [NaN, Infinity, -Infinity]) {
    await assert.rejects(host.apple.invoke('notifications.schedule', {
      id: 'invalid', title: 'Never deliver', trigger: {kind: 'timeInterval', seconds}
    }), /finite JSON numbers/);
  }
  await assert.rejects(host.apple.invoke('notifications.schedule', {trigger: undefined}), /plain JSON/);
  assert.equal(calls, 0);
});


test('MiniApps commit ACK rejects invalid receipts before return and permits a valid retry', async t => {
  const receipts = [
    ['false', '{"ok":false}'],
    ['missing', '{}'],
    ['null', 'null'],
    ['string', '{"ok":"true"}'],
    ['array', '[]'],
    ['scalar', 'true'],
  ];
  for (const operation of ['complete', 'cancel']) {
    for (const [label, invalid] of receipts) {
      await t.test(operation + ': ' + label, async () => {
        const calls = [];
        let response = invalid;
        const output = {status: 'success', items: [{kind: 'text', text: 'unchanged input'}],
          metadata: {invocationID: 'synthetic-owned-invocation'}};
        const host = facade({async invoke(name, json) {
          calls.push({operation: name, payload: JSON.parse(json)});
          return name === 'miniapps.return' ? '{}' : response;
        }});
        const invoke = () => operation === 'complete' ? host.miniapps.complete(output) : host.miniapps.cancel();
        const rejected = await invoke().then(value => ({value}), error => ({error}));
        assert.deepEqual(calls.map(call => call.operation), ['miniapps.' + operation],
          'A malformed commit receipt must not request miniapps.return');
        assert.equal(rejected.error?.message, 'MiniApps operation was not acknowledged.');
        assert.equal(typeof rejected.error.message, 'string');
        assert.equal(Object.hasOwn(rejected, 'value'), false);
        assert.deepEqual(calls[0].payload, operation === 'complete' ? output : {});

        response = '{"ok":true,"commitID":"same-session-retry"}';
        const accepted = await invoke();
        assert.equal(accepted.ok, true);
        assert.equal(accepted.commitID, 'same-session-retry');
        assert.deepEqual(calls.map(call => call.operation),
          ['miniapps.' + operation, 'miniapps.' + operation, 'miniapps.return']);
        assert.deepEqual(calls[1].payload, operation === 'complete' ? output : {});
        assert.deepEqual(calls[2].payload, {});
      });
    }
  }
});

test('MiniApps commit ACK waits for the bound native response and preserves accepted return behavior', async () => {
  for (const operation of ['complete', 'cancel']) {
    const calls = [];
    let acknowledge;
    const acknowledgement = new Promise(resolve => { acknowledge = resolve; });
    const host = facade({async invoke(name, json) {
      calls.push({operation: name, payload: JSON.parse(json)});
      if (name === 'miniapps.return') throw new Error('return fixture failure after accepted commit');
      assert.equal(name, 'miniapps.' + operation);
      return acknowledgement;
    }});
    const otherCalls = [];
    const other = facade({async invoke(name) {
      otherCalls.push(name);
      return '{"id":"other-session"}';
    }});
    assert.equal((await other.miniapps.getContext()).id, 'other-session');

    let settled = false;
    const pending = (operation === 'complete' ? host.miniapps.complete('unchanged text') : host.miniapps.cancel())
      .then(receipt => { settled = true; return receipt; });
    await Promise.resolve();
    await Promise.resolve();
    assert.equal(settled, false);
    assert.deepEqual(calls.map(call => call.operation), ['miniapps.' + operation]);
    assert.deepEqual(calls[0].payload, operation === 'complete' ? 'unchanged text' : {});
    acknowledge('{"ok":true,"commitID":"late-native-ack"}');
    const accepted = await pending;
    assert.equal(accepted.ok, true);
    assert.equal(accepted.commitID, 'late-native-ack');
    await Promise.resolve();
    assert.deepEqual(calls.map(call => call.operation), ['miniapps.' + operation, 'miniapps.return']);
    assert.deepEqual(otherCalls, ['miniapps.context'], 'The second facade must not receive the first facade return');
  }
});

test('MiniApps commit ACK preserves native rejection identity without requesting return', async () => {
  for (const operation of ['complete', 'cancel']) {
    const expected = new Error('native commit fixture rejection');
    const calls = [];
    const host = facade({async invoke(name, json) {
      calls.push({operation: name, payload: JSON.parse(json)});
      throw expected;
    }});
    const pending = operation === 'complete' ? host.miniapps.complete('preserve me') : host.miniapps.cancel();
    await assert.rejects(pending, error => error === expected);
    assert.deepEqual(calls.map(call => call.operation), ['miniapps.' + operation]);
    assert.deepEqual(calls[0].payload, operation === 'complete' ? 'preserve me' : {});
  }
});


const preparedWidgetReceipt = {
  ok: true, published: true, publication: 'prepared-expo-state', engine: 'expo',
  stateCommitted: true, catalogVisible: true, reloadRequested: true, osRendered: null,
  installedPackageID: 'installed-fixture', packageID: 'fixture.package', generation: 7,
  entrypointID: 'weather', variantID: 'school', entityID: 'fixture-entity',
  artifactSHA256: 'a'.repeat(64), revision: 2,
  supportedFamilies: ['systemSmall', 'systemMedium'],
};

test('Prepared widget props reject non-finite JSON before native publication', async t => {
  for (const [label, value] of [['NaN', NaN], ['positive infinity', Infinity], ['negative infinity', -Infinity]]) {
    for (const [location, props] of [['direct', {count: value}], ['nested', {items: [{metrics: {count: value}}]}]]) {
      await t.test(label + ': ' + location, async () => {
        const calls = [];
        const host = facade({async invoke(operation, json) {
          calls.push({operation, payload: JSON.parse(json)});
          return JSON.stringify(preparedWidgetReceipt);
        }});
        const request = {engine: 'expo', entrypointID: 'weather', variantID: 'school', props};
        const attempted = await host.publishWidget(request).then(value => ({value}), error => ({error}));
        assert.deepEqual(calls, [], 'Invalid props must not reach native widget publication');
        assert.equal(attempted.error?.message, 'Prepared widget props contain a non-finite number.');
        assert.equal(Object.hasOwn(attempted, 'value'), false);
        assert.equal(Object.is(location === 'direct' ? props.count : props.items[0].metrics.count, value), true);

        const retry = {...request, props: {count: 3, items: [null, {enabled: true}]}};
        const accepted = await host.publishWidget(retry);
        assert.deepEqual(calls, [{operation: 'widgets.publishPrepared', payload: retry}]);
        assert.deepEqual(JSON.parse(JSON.stringify(accepted)), preparedWidgetReceipt);
      });
    }
  }
});

test('Prepared widget props preserve null, finite values and complete native receipts', async () => {
  const calls = [];
  const host = facade({async invoke(operation, json) {
    calls.push({operation, payload: JSON.parse(json)});
    return JSON.stringify(preparedWidgetReceipt);
  }});
  const request = {
    engine: 'expo', entrypointID: 'weather', variantID: 'school',
    props: {
      absentValue: null, enabled: true, disabled: false, text: 'שלום 🙂', empty: '',
      zero: 0, negative: -3.5, largest: Number.MAX_VALUE, smallest: Number.MIN_VALUE,
      items: [null, 42, {score: 0.125, children: []}],
    },
  };
  const accepted = await host.publishWidget(request);
  assert.deepEqual(calls, [{operation: 'widgets.publishPrepared', payload: request}]);
  assert.deepEqual(JSON.parse(JSON.stringify(accepted)), preparedWidgetReceipt);
  assert.equal(accepted.osRendered, null, 'Persistence must not be promoted to an OS rendering claim');
});

test('Prepared widget props leave legacy storage and native rejection unchanged', async () => {
  const calls = [];
  const expected = new Error('native widget publication fixture rejection');
  const legacyReceipt = {ok: true, published: false, storage: 'legacy-widget-exposure',
    remediation: 'Use prepared Expo state'};
  const host = facade({async invoke(operation, json) {
    calls.push({operation, payload: JSON.parse(json)});
    if (operation === 'widgets.publishPrepared') throw expected;
    assert.equal(operation, 'widgets.publish');
    return JSON.stringify(legacyReceipt);
  }});
  const validUntil = new Date('2030-01-02T03:04:05.000Z');
  const stored = await host.publishWidget('legacy-weather', 'systemSmall', {count: NaN}, validUntil);
  assert.deepEqual(JSON.parse(JSON.stringify(stored)), legacyReceipt);
  assert.deepEqual(calls, [{operation: 'widgets.publish', payload: {
    entrypointID: 'legacy-weather', family: 'systemSmall', root: {count: null},
    validUntil: validUntil.toISOString(), validUntilEpochMilliseconds: validUntil.getTime(),
  }}]);

  const request = {engine: 'expo', entrypointID: 'weather', variantID: 'school', props: {count: 1}};
  await assert.rejects(host.publishWidget(request), error => error === expected);
  assert.deepEqual(calls[1], {operation: 'widgets.publishPrepared', payload: request});
  assert.equal(calls.length, 2, 'Native rejection must not trigger another publication or fallback');
});


test('Live Activity state rejects non-finite JSON before native dispatch', async t => {
  for (const operation of ['start', 'update', 'end']) {
    for (const [label, value] of [['NaN', NaN], ['positive infinity', Infinity], ['negative infinity', -Infinity]]) {
      for (const location of ['direct', 'nested']) {
        await t.test(operation + ': ' + label + ': ' + location, async () => {
          const calls = [];
          const receipt = operation === 'start' ? {activityID: 'native-state-fixture', revision: 7} : {ok: true, revision: 7};
          const host = facade({async invoke(action, json) {
            calls.push({action, payload: JSON.parse(json)});
            return JSON.stringify(receipt);
          }});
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
          assert.deepEqual(JSON.parse(JSON.stringify(await call(valid))), receipt);
          assert.deepEqual(calls, [{
            action: 'liveActivities.' + operation,
            payload: operation === 'start' ? {root, state: valid} : {state: valid, activityID: 'native-state-fixture'},
          }]);
        });
      }
    }
  }
});

test('Live Activity state preserves null and finite values with complete native receipts', async () => {
  const calls = [];
  const host = facade({async invoke(action, json) {
    const payload = JSON.parse(json); calls.push({action, payload});
    return JSON.stringify({activityID: 'native-preserved-id', ok: true, revision: 19, state: payload.state});
  }});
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
      assert.deepEqual(JSON.parse(JSON.stringify(result)), {activityID: 'native-preserved-id', ok: true, revision: 19, state});
      assert.deepEqual(calls.at(-1), {action: 'liveActivities.' + operation, payload});
    }
  }
  assert.equal(calls.length, 12, 'One native dispatch per accepted request');
});

test('Live Activity state preserves native failures without retrying', async () => {
  const calls = [];
  const expected = new Error('Native Live Activity fixture rejection');
  const host = facade({async invoke(action, json) {
    calls.push({action, payload: JSON.parse(json)});
    throw expected;
  }});
  for (const operation of ['start', 'update', 'end']) {
    const request = {root: {kind: 'text', properties: {text: 'valid'}}, state: {count: 1}};
    const pending = operation === 'start' ? host.liveActivities.start(request)
      : host.liveActivities[operation]('native-existing-id', request);
    await assert.rejects(pending, error => error === expected);
    assert.equal(calls.at(-1).action, 'liveActivities.' + operation);
    if (operation !== 'start') assert.equal(calls.at(-1).payload.activityID, 'native-existing-id');
  }
  assert.equal(calls.length, 3, 'Native rejection must not retry or request another activity');
});
