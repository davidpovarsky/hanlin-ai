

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
