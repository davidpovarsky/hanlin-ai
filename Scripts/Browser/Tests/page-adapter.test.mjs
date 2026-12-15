import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { BrowserAdapterError, HanlinPlaywrightPageAdapter } from '../hanlin-playwright-page-adapter.mjs';

const origin = 'http://hanlin-browser-fixture.invalid';
const encode = (value) => Buffer.from(JSON.stringify(value));
const scope = () => ({ runID: randomUUID(), session: { id: randomUUID(), conversationID: randomUUID(), context: {
    namespace: { app: 'hanlin', account: 'fixture', workspace: 'fixture', space: 'fixture' },
    sceneID: randomUUID(), generation: randomUUID(), selectionReferences: [], localeIdentifier: 'he'
} } });

class Element {
    constructor(properties = {}) {
        this.meta = { connected: true, tag: 'button', type: '', role: '', name: '', identifier: '',
            autocomplete: '', href: '', formAction: '', sensitive: false, oversized: false, label: 'Save', ...properties };
        this.effects = []; this.disposed = 0;
    }
    async evaluate() { return { ...this.meta }; }
    async isVisible() { return true; }
    async isEnabled() { return true; }
    async click() { this.effects.push(['click']); }
    async fill(value) { this.effects.push(['fill', value]); }
    async dispose() { this.disposed++; }
}

class Page extends EventEmitter {
    constructor() { super(); this.currentURL = origin + '/'; this.closed = false; this.elements = [new Element()];
        this.text = 'Owned fixture'; this.effects = []; this.mouse = { wheel: async (...args) => this.effects.push(['wheel', ...args]) }; }
    url() { return this.currentURL; }
    isClosed() { return this.closed; }
    mainFrame() { return this; }
    async evaluate() { return this.text; }
    locator() { return { count: async () => this.elements.length,
        nth: (index) => ({ elementHandle: async () => this.elements[index] }) }; }
    async goto(url) { this.effects.push(['goto', url]); this.currentURL = url; this.emit('framenavigated', this); }
    navigateSameURL() { this.emit('framenavigated', this); }
}

function setup(options = {}) {
    const s = scope(); const page = new Page(); let allow = true; let active = true;
    const invocations = []; const cancellations = [];
    const host = {
        isCurrent: () => active,
        withInvocation: async (request, bytes, environment, perform) => {
            invocations.push({ request, bytes, environment });
            if (allow) await perform();
        },
        cancel: async (request) => { cancellations.push(request.id); }
    };
    const adapter = new HanlinPlaywrightPageAdapter({ page, scope: s, host, allowedOrigins: [origin], ...options });
    const request = (action = { read: {} }, changes = {}) => ({ schemaVersion: 1, id: randomUUID(), scope: s,
        expectedURL: page.url(), action, deadlineEpochMilliseconds: Date.now() + 5000, ...changes });
    return { s, page, host, adapter, request, invocations, cancellations,
        deny: () => { allow = false; }, revoke: () => { active = false; } };
}

test('reads the original Swift wire envelope and returns the same call/scope', async () => {
    const f = setup(); const request = f.request(); const payload = encode(request);
    const response = await f.adapter.execute(payload);
    assert.equal(response.result.id, request.id); assert.deepEqual(response.result.scope, request.scope);
    assert.equal(response.result.outcome.observation.text, 'Owned fixture');
    assert.equal(response.effectState, 'confirmedNoEffect');
    assert.deepEqual(f.invocations[0].bytes, payload);
    assert.deepEqual(JSON.parse(response.wire), response.result);
    await f.adapter.dispose();
});

test('scope UUID spelling matches Swift UUID identity without normalizing namespace strings', async () => {
    const f = setup(); const s = structuredClone(f.s);
    s.runID = s.runID.toUpperCase(); s.session.id = s.session.id.toUpperCase();
    s.session.conversationID = s.session.conversationID.toUpperCase();
    s.session.context.sceneID = s.session.context.sceneID.toUpperCase(); s.session.context.generation = s.session.context.generation.toUpperCase();
    assert.ok((await f.adapter.execute(encode(f.request({ read: {} }, { scope: s })))).result.outcome.observation);
    s.session.context.namespace.space = 'foreign';
    assert.equal((await f.adapter.execute(encode(f.request({ read: {} }, { scope: s })))).result.outcome.failed.code, 'staleContext');
    await f.adapter.dispose();
});

test('missing host admission never executes a page operation', async () => {
    const f = setup(); f.deny(); const response = await f.adapter.execute(encode(f.request()));
    assert.equal(response.result.outcome.failed.code, 'denied'); assert.equal(response.effectState, 'notDispatched');
    assert.deepEqual(f.page.effects, []); await f.adapter.dispose();
});

test('host admission cannot be inferred from an asynchronous current-state answer', async () => {
    const f = setup(); f.host.isCurrent = async () => true;
    assert.equal((await f.adapter.execute(encode(f.request()))).result.outcome.failed.code, 'denied');
    assert.equal(f.invocations.length, 0); await f.adapter.dispose();
});

test('rejects unknown actions, selectors, script input, malformed JSON and oversized input', async () => {
    const f = setup();
    for (const payload of [encode(f.request({ evaluate: { code: 'secret' } })), encode(f.request({ select: { selector: 'button' } })),
        Buffer.from('{'), Buffer.from([0xff]), Buffer.alloc(65537)]) {
        await assert.rejects(f.adapter.execute(payload), BrowserAdapterError);
    }
    assert.equal(f.invocations.length, 0); await f.adapter.dispose();
});

test('rejects future schemas, credential URLs and non-HTTP navigation', async () => {
    const f = setup();
    await assert.rejects(f.adapter.execute(encode(f.request({ read: {} }, { schemaVersion: 2 }))), { code: 'unsupportedVersion' });
    for (const url of ['file:///fixture', 'javascript:1', 'https://user:secret@example.invalid/', 'https://example.invalid/\n']) {
        await assert.rejects(f.adapter.execute(encode(f.request({ navigate: { url } }))), { code: 'invalidArguments' });
    }
    await f.adapter.dispose();
});

test('ambiguous duplicate JSON keys and excessive nesting cannot cross the Swift/JS boundary', async () => {
    const f = setup();
    const valid = JSON.stringify(f.request());
    const duplicated = valid.replace('"schemaVersion":1', '"schemaVersion":2,"schemaVersion":1');
    const escapedDuplicate = valid.replace('"read":{}', '"read":{},"\\u0072ead":{}');
    for (const bytes of [Buffer.from(duplicated), Buffer.from(escapedDuplicate), Buffer.from('['.repeat(33) + '0' + ']'.repeat(33))]) {
        await assert.rejects(f.adapter.execute(bytes), { code: 'invalidArguments' });
    }
    assert.equal(f.invocations.length, 0); await f.adapter.dispose();
});

test('default origins deny and an unapproved origin is not dispatched', async () => {
    const f = setup({ allowedOrigins: [] });
    assert.equal((await f.adapter.execute(encode(f.request()))).result.outcome.failed.code, 'denied'); await f.adapter.dispose();
    const g = setup(); const req = g.request({ navigate: { url: 'https://example.invalid/' } }, { consentRequestID: randomUUID() });
    assert.equal((await g.adapter.execute(encode(req))).result.outcome.failed.code, 'denied');
    assert.deepEqual(g.page.effects, []); await g.adapter.dispose();
});

test('all non-read operations require original consent correlation', async () => {
    const f = setup();
    for (const action of [{ navigate: { url: origin + '/two' } }, { scroll: { direction: 'down' } },
        { select: { elementID: randomUUID() } }, { fill: { elementID: randomUUID(), text: 'fixture' } }]) {
        assert.equal((await f.adapter.execute(encode(f.request(action)))).result.outcome.failed.code, 'denied');
    }
    assert.equal(f.invocations.length, 0); await f.adapter.dispose();
});

test('input/click uses only an observed exact node and reports an uncertain effect', async () => {
    const f = setup(); const input = new Element({ tag: 'input', type: 'text', label: 'Name' });
    f.page.elements = [input]; const observed = await f.adapter.execute(encode(f.request()));
    const elementID = observed.result.outcome.observation.elements[0].id.toUpperCase();
    const result = await f.adapter.execute(encode(f.request({ fill: { elementID, text: 'Fixture Name' } }, { consentRequestID: randomUUID() })));
    assert.deepEqual(input.effects, [['fill', 'Fixture Name']]); assert.deepEqual(result.result.outcome, { completed: {} });
    assert.equal(result.effectState, 'uncertain'); await f.adapter.dispose();
});

test('sensitive and oversized targets never appear in an observation', async () => {
    const f = setup(); f.page.elements = [new Element({ type: 'password' }), new Element({ name: 'api_key' }),
        new Element({ autocomplete: 'one-time-code' }), new Element({ sensitive: true }), new Element({ oversized: true }),
        new Element({ autocomplete: 'section-billing cc-number' }), new Element({ autocomplete: 'webauthn' }), new Element()];
    const result = await f.adapter.execute(encode(f.request()));
    assert.equal(result.result.outcome.observation.elements.length, 1);
    assert.ok(f.page.elements.slice(0, 7).every((e) => e.disposed === 1)); await f.adapter.dispose();
});

test('labels cannot expose sensitive descendants or sensitive associated label text', async () => {
    const f = setup();
    const markedText = { textContent: 'SYNTHETIC_ONLY_NESTED', closest: () => null,
        querySelector: () => ({}) };
    const node = (tag, label) => ({ tagName: tag.toUpperCase(), isConnected: true,
        getAttribute: () => null, closest: () => null, querySelector: () => null,
        textContent: label, labels: [] });
    const wrapped = node('button', 'Save SYNTHETIC_ONLY_NESTED'); wrapped.querySelector = () => ({});
    const associated = node('input', ''); associated.labels = [markedText];
    f.page.elements = [wrapped, associated, node('button', 'Save')].map((dom) => {
        const element = new Element(); element.evaluate = async (inspect) => inspect(dom); return element;
    });
    const response = await f.adapter.execute(encode(f.request()));
    assert.deepEqual(response.result.outcome.observation.elements.map((entry) => entry.label), ['Save']);
    assert.ok(!response.wire.includes('SYNTHETIC_ONLY_NESTED'));
    assert.ok(f.page.elements.slice(0, 2).every((element) => element.disposed === 1));
    await f.adapter.dispose();
});

test('same URL navigation invalidates old element IDs', async () => {
    const f = setup(); const seen = await f.adapter.execute(encode(f.request())); const elementID = seen.result.outcome.observation.elements[0].id;
    f.host.cancel = async (request) => { f.cancellations.push(request.id); f.page.closed = true; };
    f.page.navigateSameURL();
    const result = await f.adapter.execute(encode(f.request({ select: { elementID } }, { consentRequestID: randomUUID() })));
    assert.equal(result.result.outcome.failed.code, 'staleContext'); assert.deepEqual(f.page.elements[0].effects, []);
    assert.deepEqual(f.cancellations, []); assert.equal(f.page.closed, false);
    assert.ok((await f.adapter.execute(encode(f.request()))).result.outcome.observation);
    await f.adapter.dispose();
});

test('changed or detached targets cannot be retargeted by a locator', async () => {
    const f = setup(); const seen = await f.adapter.execute(encode(f.request())); const elementID = seen.result.outcome.observation.elements[0].id;
    f.page.elements[0].meta.label = 'A different action';
    const result = await f.adapter.execute(encode(f.request({ select: { elementID } }, { consentRequestID: randomUUID() })));
    assert.equal(result.result.outcome.failed.code, 'staleContext'); assert.equal(result.effectState, 'notDispatched'); await f.adapter.dispose();
});

test('permission revocation between asynchronous target inspection and dispatch prevents effects', async () => {
    const f = setup(); const seen = await f.adapter.execute(encode(f.request())); const elementID = seen.result.outcome.observation.elements[0].id;
    const element = f.page.elements[0]; element.isEnabled = async () => { f.revoke(); return true; };
    const result = await f.adapter.execute(encode(f.request({ select: { elementID } }, { consentRequestID: randomUUID() })));
    assert.equal(result.result.outcome.failed.code, 'denied'); assert.deepEqual(element.effects, []); await f.adapter.dispose();
});

test('a target changing during actionability checks cannot receive an approved action', async () => {
    for (const action of ['fill', 'select']) {
        const f = setup(); const element = new Element({ tag: 'input', type: 'text', label: 'Display name' });
        f.page.elements = [element];
        const seen = await f.adapter.execute(encode(f.request()));
        const elementID = seen.result.outcome.observation.elements[0].id;
        element.isEnabled = async () => {
            if (action === 'fill') element.meta.type = 'password';
            else element.meta.label = 'Another action';
            return true;
        };
        const request = f.request({ [action]: { elementID, ...(action === 'fill' ? { text: 'Fixture name' } : {}) } }, { consentRequestID: randomUUID() });
        const response = await f.adapter.execute(encode(request));
        assert.equal(response.result.outcome.failed.code, 'staleContext');
        assert.equal(response.effectState, 'notDispatched'); assert.deepEqual(element.effects, []);
        await f.adapter.dispose();
    }
});

test('expired or already cancelled calls never enter the host', async () => {
    const f = setup();
    assert.equal((await f.adapter.execute(encode(f.request({ read: {} }, { deadlineEpochMilliseconds: Date.now() - 1 })))).result.outcome.failed.code, 'deadlineExceeded');
    const control = new AbortController(); control.abort();
    assert.equal((await f.adapter.execute(encode(f.request()), { signal: control.signal })).result.outcome.failed.code, 'cancelled');
    assert.equal(f.invocations.length, 0); await f.adapter.dispose();
});

test('duplicate host dispatch is not repeated and raw host errors are never exposed', async () => {
    const f = setup(); f.host.withInvocation = async (_r, _b, _e, perform) => { await perform(); await perform(); };
    const result = await f.adapter.execute(encode(f.request({ scroll: { direction: 'down' } }, { consentRequestID: randomUUID() })));
    assert.equal(f.page.effects.length, 1); assert.equal(result.result.outcome.failed.code, 'duplicateInvocation');
    assert.equal(result.effectState, 'uncertain');
    f.host.withInvocation = async () => { throw new Error('fixture-secret-token'); };
    const failed = await f.adapter.execute(encode(f.request()));
    assert.equal(failed.result.outcome.failed.code, 'invalidRecord'); assert.ok(!failed.wire.includes('fixture-secret-token')); await f.adapter.dispose();
});

test('a host that returns before its operation cannot release ownership early', async () => {
    const f = setup(); let finish; const paused = new Promise((resolve) => { finish = resolve; });
    const element = f.page.elements[0]; const seen = await f.adapter.execute(encode(f.request()));
    const elementID = seen.result.outcome.observation.elements[0].id;
    element.click = async () => { await paused; element.effects.push(['click']); };
    f.host.withInvocation = (_r, _b, _e, perform) => { perform(); };
    const execution = f.adapter.execute(encode(f.request({ select: { elementID } }, { consentRequestID: randomUUID() })));
    await new Promise((resolve) => setImmediate(resolve));
    await assert.rejects(f.adapter.execute(encode(f.request())), { code: 'duplicateInvocation' });
    await assert.rejects(f.adapter.dispose(), { code: 'unresolvedWrite' });
    finish(); assert.deepEqual((await execution).result.outcome, { completed: {} }); await f.adapter.dispose();
});

test('an unused host callback cannot dispatch after its invocation has returned', async () => {
    const f = setup(); let latePerform;
    f.host.withInvocation = (_r, _b, _e, perform) => { latePerform = perform; };
    const response = await f.adapter.execute(encode(f.request({ scroll: { direction: 'down' } }, { consentRequestID: randomUUID() })));
    assert.equal(response.result.outcome.failed.code, 'denied');
    assert.equal(response.effectState, 'notDispatched');
    assert.throws(() => latePerform(), { code: 'denied' });
    assert.deepEqual(f.page.effects, []);
    await f.adapter.dispose();
});

test('cancel after dispatch joins the original owner and preserves uncertainty', async () => {
    const f = setup(); let entered; let cancelWork;
    const started = new Promise((resolve) => { entered = resolve; });
    const pending = new Promise((_, reject) => { cancelWork = () => reject(new Error('closed')); });
    f.page.goto = async () => { entered(); await pending; };
    let drained = false; f.host.cancel = async () => { cancelWork(); await new Promise((resolve) => setImmediate(resolve)); drained = true; };
    const control = new AbortController();
    const execution = f.adapter.execute(encode(f.request({ navigate: { url: origin + '/two' } }, { consentRequestID: randomUUID() })), { signal: control.signal });
    await started; control.abort(); const result = await execution;
    assert.equal(result.result.outcome.failed.code, 'cancelled'); assert.equal(result.effectState, 'uncertain'); assert.ok(drained); await f.adapter.dispose();
});

test('read revalidates after the host returns and before releasing its data', async () => {
    const f = setup(); f.host.withInvocation = async (_r, _b, _e, perform) => { await perform(); f.revoke(); };
    const result = await f.adapter.execute(encode(f.request()));
    assert.equal(result.result.outcome.failed.code, 'denied'); assert.ok(!result.wire.includes('Owned fixture')); await f.adapter.dispose();
});

test('revocation during final cleanup cannot release observations or successful action results', async () => {
    for (const action of [{ read: {} }, { scroll: { direction: 'down' } }]) {
        const f = setup(); let releasedByHost = false; let active = true;
        f.host.withInvocation = async (_r, _b, _e, perform) => { await perform(); releasedByHost = true; };
        f.host.isCurrent = () => {
            if (releasedByHost) queueMicrotask(() => { active = false; });
            return active;
        };
        const response = await f.adapter.execute(encode(f.request(action, { consentRequestID: randomUUID() })));
        assert.equal(response.result.outcome.failed.code, 'denied');
        assert.ok(!response.wire.includes('Owned fixture'));
        assert.equal(response.effectState, action.read ? 'notDispatched' : 'uncertain');
        await f.adapter.dispose();
    }
});

test('observation collection and serialization obey explicit host bounds', async () => {
    const f = setup({ limits: { textBytes: 11, labelBytes: 5, elements: 1 } });
    f.page.text = 'שלוםשלוםשלום'; f.page.elements = [new Element({ label: 'שלוםשלום' }), new Element()];
    const result = await f.adapter.execute(encode(f.request())); const observation = result.result.outcome.observation;
    assert.ok(Buffer.byteLength(observation.text) <= 11); assert.ok(Buffer.byteLength(observation.elements[0].label) <= 5);
    assert.equal(observation.elements.length, 1); assert.ok(!observation.text.includes('\uFFFD')); await f.adapter.dispose();
    const g = setup({ limits: { outputBytes: 100 } });
    await assert.rejects(g.adapter.execute(encode(g.request())), { code: 'outputLimitExceeded' }); await g.adapter.dispose();
});

test('read failure releases any acquired handle and dispose does not close the host page', async () => {
    const f = setup(); const element = f.page.elements[0]; element.evaluate = async () => { throw new Error('fixture'); };
    const result = await f.adapter.execute(encode(f.request()));
    assert.equal(result.result.outcome.failed.code, 'invalidRecord'); assert.equal(element.disposed, 1);
    await f.adapter.dispose(); assert.equal(f.page.closed, false); assert.equal(f.page.listenerCount('framenavigated'), 0);
});

test('unpublished reads release their handles before settling', async (t) => {
    for (const failure of ['partial collection', 'late refusal', 'cancelled', 'oversized', 'envelope too small']) {
        await t.test(failure, async (caseTest) => {
            const outputBytes = failure === 'oversized' ? 700 : failure === 'envelope too small' ? 100 : 65536;
            const f = setup({ limits: { outputBytes } });
            caseTest.after(() => f.adapter.dispose());
            const collected = f.page.elements[0];
            const controller = new AbortController();
            let expected;
            if (failure === 'partial collection') {
                const next = new Element();
                next.evaluate = async () => { throw new Error('fixture'); };
                f.page.elements.push(next);
                expected = 'invalidRecord';
            } else if (failure === 'late refusal' || failure === 'cancelled') {
                f.host.withInvocation = async (_r, _b, _e, perform) => {
                    await perform();
                    if (failure === 'late refusal') f.revoke();
                    else controller.abort();
                };
                expected = failure === 'late refusal' ? 'denied' : 'cancelled';
            } else {
                f.page.text = 'fixture'.repeat(256);
                expected = 'outputLimitExceeded';
            }
            const execution = f.adapter.execute(encode(f.request()), { signal: controller.signal });
            if (failure === 'envelope too small') await assert.rejects(execution, { code: expected });
            else assert.equal((await execution).result.outcome.failed.code, expected);
            assert.ok(f.page.elements.every((element) => element.disposed === 1));
            await f.adapter.dispose();
            assert.equal(collected.disposed, 1);
            assert.equal(f.page.listenerCount('framenavigated'), 0);
        });
    }
    await t.test('an admitted stop waits for unpublished handles', async () => {
        const f = setup();
        const request = f.request();
        const collected = f.page.elements[0];
        let entered; let release; let stop; let stopped = false;
        const enteredDispose = new Promise((resolve) => { entered = resolve; });
        const releaseDispose = new Promise((resolve) => { release = resolve; });
        const dispose = collected.dispose.bind(collected);
        collected.dispose = async () => { entered(); await releaseDispose; await dispose(); };
        f.host.withInvocation = async (_r, _b, _e, perform) => {
            await perform();
            stop = f.adapter.cancel(encode({ schemaVersion: 1, id: randomUUID(), scope: request.scope,
                actionRequestID: request.id })).then(() => { stopped = true; });
        };
        const execution = f.adapter.execute(encode(request));
        try {
            assert.equal(await Promise.race([enteredDispose.then(() => true), execution.then(() => false)]), true);
            assert.equal(stopped, false);
            await assert.rejects(f.adapter.dispose(), { code: 'unresolvedWrite' });
        } finally {
            release();
            await execution;
            await stop;
            await f.adapter.dispose();
        }
        assert.equal((await execution).result.outcome.failed.code, 'cancelled');
        assert.equal(collected.disposed, 1);
        assert.deepEqual(f.cancellations, [request.id]);
    });
    await t.test('a refusal before observation preserves a published handle', async () => {
        const f = setup();
        t.after(() => f.adapter.dispose());
        const collected = f.page.elements[0];
        const first = await f.adapter.execute(encode(f.request()));
        assert.equal(first.result.outcome.observation.elements.length, 1);
        f.deny();
        const refused = await f.adapter.execute(encode(f.request()));
        assert.equal(refused.result.outcome.failed.code, 'denied');
        assert.equal(collected.disposed, 0);
        await f.adapter.dispose();
        assert.equal(collected.disposed, 1);
    });
});

test('unicode observations normalize lone UTF-16 surrogates into valid scalar text', async () => {
    const f = setup();
    f.page.text = 'אב\uD800ג\uDC00 😀';
    f.page.elements = [new Element({ label: 'Label \uDC00 / \uD800 end' })];
    const response = await f.adapter.execute(encode(f.request()));
    const observation = response.result.outcome.observation;
    assert.equal(observation.text, 'אב\uFFFDג\uFFFD 😀');
    assert.equal(observation.elements[0].label, 'Label \uFFFD / \uFFFD end');
    assert.ok(observation.text.isWellFormed());
    assert.ok(observation.elements[0].label.isWellFormed());
    assert.deepEqual(JSON.parse(response.wire), response.result);
    await f.adapter.dispose();
});

test('unicode output prefixes count replacement and astral scalars within every byte limit', async () => {
    const cases = [
        ['Aש😀B', ['', 'A', 'A', 'Aש', 'Aש', 'Aש', 'Aש', 'Aש😀', 'Aש😀B']],
        ['\uD800X', ['', '', '', '\uFFFD', '\uFFFDX']],
        ['\uDC00X', ['', '', '', '\uFFFD', '\uFFFDX']]
    ];
    for (const [input, expected] of cases) {
        for (let limit = 1; limit < expected.length; limit++) {
            const f = setup({ limits: { textBytes: limit, labelBytes: limit } });
            f.page.text = input; f.page.elements = [new Element({ label: input })];
            const observation = (await f.adapter.execute(encode(f.request()))).result.outcome.observation;
            assert.equal(observation.text, expected[limit], 'text byte limit ' + limit);
            assert.equal(observation.elements[0].label, expected[limit], 'label byte limit ' + limit);
            assert.ok(Buffer.byteLength(observation.text, 'utf8') <= limit);
            assert.ok(observation.text.isWellFormed());
            await f.adapter.dispose();
        }
    }
});

test('unicode output preserves valid composed and decomposed spellings', async () => {
    const text = 'שְלוֹם café cafe\u0301 😀';
    const limit = Buffer.byteLength(text, 'utf8');
    const f = setup({ limits: { textBytes: limit, labelBytes: limit } });
    f.page.text = text; f.page.elements = [new Element({ label: text })];
    const response = await f.adapter.execute(encode(f.request()));
    assert.equal(response.result.outcome.observation.text, text);
    assert.equal(response.result.outcome.observation.elements[0].label, text);
    assert.ok(response.wire.includes(Buffer.from(text, 'utf8')));
    await f.adapter.dispose();
});

test('unicode multibyte excerpts remain bounded at the normal observation size', async () => {
    const f = setup();
    f.page.text = '😀'.repeat(4096);
    f.page.elements = [new Element({ label: 'ש'.repeat(512) })];
    const observation = (await f.adapter.execute(encode(f.request()))).result.outcome.observation;
    assert.equal(observation.text, '😀'.repeat(2048));
    assert.equal(observation.elements[0].label, 'ש'.repeat(128));
    assert.equal(Buffer.byteLength(observation.text, 'utf8'), 8192);
    assert.equal(Buffer.byteLength(observation.elements[0].label, 'utf8'), 256);
    await f.adapter.dispose();
});

// Each inner envelope is the verbatim canonical UTF-8 emitted by the Swift
// Browser03 value types. Only the adapter's per-observation element IDs vary.
const swiftValues = JSON.parse(readFileSync(
    new URL('./Fixtures/browser03-swift-values.json', import.meta.url), 'utf8'
));

for (const vector of swiftValues.vectors) {
    test(`Swift Browser03 values round trip through the page adapter: ${vector.name}`, async (t) => {
        const bytes = Buffer.from(vector.requestUTF8, 'utf8');
        const request = JSON.parse(vector.requestUTF8);
        const expected = JSON.parse(vector.resultUTF8);
        const f = setup({ scope: request.scope, now: () => swiftValues.clock });
        t.after(() => f.adapter.dispose());
        f.page.currentURL = swiftValues.pageURL;
        f.page.text = swiftValues.pageText;
        f.page.elements = swiftValues.labels.map((label) => new Element({ label }));
        if (expected.outcome.failed) {
            f.page.evaluate = async () => { throw new Error(swiftValues.pageError); };
        }

        const response = await f.adapter.execute(bytes);
        const returned = JSON.parse(response.wire);
        assert.deepEqual(returned, response.result);
        assert.equal(f.invocations.length, 1);
        assert.deepEqual(f.invocations[0].bytes, bytes);
        assert.deepEqual(f.invocations[0].request, request);

        if (expected.outcome.observation) {
            const elements = returned.outcome.observation?.elements;
            assert.equal(elements?.length, expected.outcome.observation.elements.length);
            const elementIDs = elements.map(({ id }) => id);
            for (const id of elementIDs) {
                assert.match(id, /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu);
            }
            assert.equal(new Set(elementIDs).size, elements.length);
            expected.outcome.observation.elements.forEach((element, index) => {
                element.id = elementIDs[index];
            });
        }
        assert.deepEqual(returned, expected);
        assert.deepEqual(f.page.effects, vector.wheel ? [['wheel', ...vector.wheel]] : []);
    });
}
