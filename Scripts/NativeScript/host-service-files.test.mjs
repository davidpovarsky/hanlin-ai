import test from 'node:test';
import assert from 'node:assert/strict';
import {pathToFileURL} from 'node:url';

const source = process.env.HANLIN_NATIVE_FACADE_UNDER_TEST;
const {createHostServicesForBridge} = await import(source
  ? pathToFileURL(source).href
  : new URL('../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.mjs', import.meta.url).href);

// Explicit transport fixtures. These test the real facade, not native storage,
// capability policy, cancellation or a NativeScript VM.
function provider(reply) {
  const calls = [];
  return {
    calls,
    sendRequestActionCapabilityPayloadJSONCompletion(target, operation, capability, payload, completion) {
      const request = {target, operation, capability, payload: JSON.parse(payload)};
      calls.push(request);
      reply(request, completion);
    },
  };
}

test('files transport retains original wire operations, areas and missing versus empty bytes', async () => {
  const owner = provider((request, completion) => {
    const receipt = request.operation === 'files.read'
      ? {base64: request.payload.path === 'missing.bin' ? null : ''}
      : request.operation === 'files.list' ? {files: ['one.json', 'image.png']} : {ok: true};
    completion(JSON.stringify(receipt), null);
  });
  const host = createHostServicesForBridge(owner);
  assert.equal(await host.files.readBase64('missing.bin', 'state'), null);
  assert.equal(await host.files.readBase64('empty.bin'), '');
  const bytes = Buffer.from([0, 1, 127, 128, 254, 255]).toString('base64');
  assert.deepEqual(await host.files.writeBase64('image.png', bytes, 'documents'), {ok: true});
  assert.deepEqual(await host.files.delete('old.json', 'cache'), {ok: true});
  assert.deepEqual(await host.files.list('state'), ['one.json', 'image.png']);
  assert.deepEqual(owner.calls, [
    {target: 'hanlin.host-services', operation: 'files.read', capability: 'files', payload: {path: 'missing.bin', area: 'state'}},
    {target: 'hanlin.host-services', operation: 'files.read', capability: 'files', payload: {path: 'empty.bin', area: 'data'}},
    {target: 'hanlin.host-services', operation: 'files.write', capability: 'files', payload: {path: 'image.png', base64: bytes, area: 'documents'}},
    {target: 'hanlin.host-services', operation: 'files.delete', capability: 'files', payload: {path: 'old.json', area: 'cache'}},
    {target: 'hanlin.host-services', operation: 'files.list', capability: 'files', payload: {area: 'state'}},
  ]);
});

test('files transport captures independent providers across reverse-order completion', async () => {
  let firstReply, secondReply;
  const first = provider((_request, completion) => { firstReply = completion; });
  const second = provider((_request, completion) => { secondReply = completion; });
  const firstHost = createHostServicesForBridge(first);
  const secondHost = createHostServicesForBridge(second);
  const pendingFirst = firstHost.files.readBase64('same.json', 'state');
  const pendingSecond = secondHost.files.readBase64('same.json', 'state');
  secondReply(JSON.stringify({base64: 'Qg=='}), null);
  assert.equal(await pendingSecond, 'Qg==');
  firstReply(JSON.stringify({base64: 'QQ=='}), null);
  assert.equal(await pendingFirst, 'QQ==');
  assert.equal(first.calls.length, 1);
  assert.equal(second.calls.length, 1);
});

test('files transport propagates actual native errors without retry or a fallback route', async () => {
  for (const error of ['Session is no longer active.', 'Path outside scope.', 'Original broker denied the operation.']) {
    const owner = provider((_request, completion) => completion(null, error));
    const host = createHostServicesForBridge(owner);
    await assert.rejects(host.files.writeBase64('saved.json', 'e30=', 'state'), {message: error});
    assert.equal(owner.calls.length, 1);
    assert.equal(owner.calls[0].capability, 'files');
  }
});

test('files transport rejects missing, malformed or false read/write/delete/list receipts', async () => {
  for (const [method, args, receipt] of [
    ['readBase64', ['state.json'], null],
    ['readBase64', ['state.json'], '{'],
    ['readBase64', ['state.json'], '{}'],
    ['readBase64', ['state.json'], '{"base64":42}'],
    ['writeBase64', ['state.json', 'e30='], '{"ok":false}'],
    ['writeBase64', ['state.json', 'e30='], '{}'],
    ['delete', ['state.json'], '{"ok":false}'],
    ['list', [], '{"files":["valid",42]}'],
    ['list', [], '{"files":null}'],
  ]) {
    const owner = provider((_request, completion) => completion(receipt, null));
    const host = createHostServicesForBridge(owner);
    await assert.rejects(host.files[method](...args));
    assert.equal(owner.calls.length, 1);
  }
});

test('files transport reports a write only after the original operation acknowledges it', async () => {
  let reply;
  const owner = provider((_request, completion) => { reply = completion; });
  const host = createHostServicesForBridge(owner);
  let settled = false;
  const pending = host.files.writeBase64('saved.json', 'e30=', 'state').then(receipt => {
    settled = true;
    return receipt;
  });
  await Promise.resolve();
  assert.equal(settled, false);
  reply('{"ok":true}', null);
  assert.deepEqual(await pending, {ok: true});
  assert.equal(settled, true);
});
