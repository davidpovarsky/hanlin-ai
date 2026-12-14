import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { HanlinPlaywrightPageAdapter } from '../hanlin-playwright-page-adapter.mjs';

const origin = 'http://hanlin-browser-fixture.invalid';
const bytes = (value) => Buffer.from(JSON.stringify(value));
const turn = () => new Promise((resolve) => setImmediate(resolve));
function deferred() {
    let resolve; let reject;
    const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
    promise.catch(() => undefined);
    return { promise, resolve, reject };
}
function scope() {
    return { runID: randomUUID(), session: { id: randomUUID(), conversationID: randomUUID(), context: {
        namespace: { app: 'hanlin', account: 'caf\u00e9', workspace: 'fixture', space: 'fixture' },
        sceneID: randomUUID(), generation: randomUUID(), selectionReferences: ['original-element'],
        localeIdentifier: 'he', objectReference: 'original-page', sourceRevision: 'original-revision'
    } } };
}
function cancellation(request, changes = {}) {
    return { schemaVersion: 1, id: randomUUID(), scope: structuredClone(request.scope),
        actionRequestID: request.id, ...changes };
}
function fixture({ optionalContext = true } = {}) {
    const identity = scope();
    if (!optionalContext) {
        delete identity.session.context.objectReference; delete identity.session.context.sourceRevision;
    }
    const page = new EventEmitter();
    page.currentURL = origin + '/'; page.closed = false;
    page.url = () => page.currentURL; page.isClosed = () => page.closed; page.mainFrame = () => page;
    const calls = []; const effects = [];
    let current; let allowed = true;
    page.goto = async (url) => {
        const operation = current;
        effects.push({ requestID: operation.request.id, url });
        operation.entered.resolve();
        await operation.work.promise;
        page.currentURL = url; page.emit('framenavigated', page);
    };
    const host = {
        isCurrent: () => allowed,
        withInvocation: async (_request, _originalBytes, _environment, perform) => { await perform(); },
        cancel: async (request, environment) => {
            const operation = current;
            assert.equal(request.id, operation.request.id);
            calls.push({ request, environment });
            operation.work.reject(new Error('Owned fixture operation stopped'));
            await operation.drain.promise;
        }
    };
    const adapter = new HanlinPlaywrightPageAdapter({ page, scope: identity, host, allowedOrigins: [origin] });
    const begin = ({ signal, changes = {} } = {}) => {
        const request = { schemaVersion: 1, id: randomUUID(), scope: identity,
            expectedURL: page.url(), action: { navigate: { url: origin + '/next' } },
            consentRequestID: randomUUID(), deadlineEpochMilliseconds: Date.now() + 30000, ...changes };
        current = { request, entered: deferred(), work: deferred(), drain: deferred() };
        current.result = adapter.execute(bytes(request), { signal });
        return current;
    };
    return { adapter, page, host, identity, calls, effects, begin, revoke: () => { allowed = false; } };
}

test('original Core03 cancellation joins the exact current operation and Host drain', async () => {
    const f = fixture(); const operation = f.begin(); await operation.entered.promise;
    let finished = false;
    const stopped = f.adapter.cancel(bytes(cancellation(operation.request))).then(() => { finished = true; });
    await turn();
    assert.equal(f.calls.length, 1); assert.equal(f.calls[0].request.id, operation.request.id);
    assert.deepEqual(f.calls[0].request.scope, f.identity); assert.equal(f.calls[0].environment.signal.aborted, true);
    assert.equal(finished, false);
    await assert.rejects(f.adapter.dispose(), { code: 'unresolvedWrite' });
    operation.drain.resolve(); await stopped;
    const result = await operation.result;
    assert.equal(result.result.outcome.failed.code, 'cancelled'); assert.equal(result.effectState, 'uncertain');
    assert.equal(finished, true); assert.equal(f.page.closed, false);
    await f.adapter.dispose();
});

test('every original scope field and a foreign action ID reject without affecting current work', async () => {
    const mutations = [
        (value) => { value.actionRequestID = randomUUID(); },
        (value) => { value.scope.runID = randomUUID(); },
        (value) => { value.scope.session.id = randomUUID(); },
        (value) => { value.scope.session.conversationID = randomUUID(); },
        ...['app', 'account', 'workspace', 'space'].map((key) => (value) => { value.scope.session.context.namespace[key] += '-foreign'; }),
        ...['sceneID', 'generation'].map((key) => (value) => { value.scope.session.context[key] = randomUUID(); }),
        (value) => { value.scope.session.context.selectionReferences = ['other-element']; },
        ...['localeIdentifier', 'objectReference', 'sourceRevision'].map((key) => (value) => { value.scope.session.context[key] += '-foreign'; }),
        (value) => { value.scope.session.context.namespace.account = 'cafe\u0301'; }
    ];
    const f = fixture(); const operation = f.begin(); await operation.entered.promise;
    for (const mutate of mutations) {
        const value = cancellation(operation.request); mutate(value);
        await assert.rejects(f.adapter.cancel(bytes(value)), { code: 'resultMismatch' });
    }
    assert.deepEqual(f.calls, []); assert.equal(f.effects.length, 1); assert.equal(f.page.closed, false);
    const stopped = f.adapter.cancel(bytes(cancellation(operation.request)));
    operation.drain.resolve(); await stopped; await operation.result; await f.adapter.dispose();
});

test('UUID spelling and optional nil values retain the original Swift scope identity', async () => {
    const f = fixture({ optionalContext: false }); const operation = f.begin(); await operation.entered.promise;
    const value = cancellation(operation.request);
    value.id = value.id.toUpperCase(); value.actionRequestID = value.actionRequestID.toUpperCase();
    value.scope.runID = value.scope.runID.toUpperCase();
    value.scope.session.id = value.scope.session.id.toUpperCase();
    value.scope.session.conversationID = value.scope.session.conversationID.toUpperCase();
    value.scope.session.context.sceneID = value.scope.session.context.sceneID.toUpperCase();
    value.scope.session.context.generation = value.scope.session.context.generation.toUpperCase();
    value.scope.session.context.objectReference = null; value.scope.session.context.sourceRevision = null;
    const stopped = f.adapter.cancel(bytes(value));
    operation.drain.resolve(); await stopped; await operation.result;
    assert.equal(f.calls.length, 1); await f.adapter.dispose();
});

test('repeated matching cancellation intents share one original cancel and drain', async () => {
    const f = fixture(); const operation = f.begin(); await operation.entered.promise;
    const value = cancellation(operation.request);
    let finished = 0;
    const pending = [value, value, cancellation(operation.request)].map((request) =>
        f.adapter.cancel(bytes(request)).then(() => { finished++; }));
    await turn(); assert.equal(f.calls.length, 1); assert.equal(finished, 0);
    operation.drain.resolve(); await Promise.all(pending); await operation.result;
    assert.equal(f.calls.length, 1); assert.equal(finished, 3); await f.adapter.dispose();
});

test('late cancellation cannot follow a newer invocation on the same adapter', async () => {
    const f = fixture(); const first = f.begin(); await first.entered.promise;
    first.work.resolve(); assert.deepEqual((await first.result).result.outcome, { completed: {} });
    await assert.rejects(f.adapter.cancel(bytes(cancellation(first.request))), { code: 'resultMismatch' });
    const second = f.begin(); await second.entered.promise;
    await assert.rejects(f.adapter.cancel(bytes(cancellation(first.request))), { code: 'resultMismatch' });
    assert.deepEqual(f.calls, []); assert.equal(f.effects.length, 2); assert.equal(f.page.closed, false);
    const stopped = f.adapter.cancel(bytes(cancellation(second.request)));
    second.drain.resolve(); await stopped; await second.result;
    assert.deepEqual(f.calls.map((call) => call.request.id), [second.request.id]); await f.adapter.dispose();
});

test('a request refused at initial scope admission exposes no cancellation target', async () => {
    const f = fixture(); const foreign = structuredClone(f.identity);
    foreign.session.context.namespace.account = 'different-account';
    const operation = f.begin({ changes: { scope: foreign } });
    await assert.rejects(f.adapter.cancel(bytes(cancellation(operation.request))), { code: 'resultMismatch' });
    assert.equal((await operation.result).result.outcome.failed.code, 'staleContext');
    assert.deepEqual(f.calls, []); assert.deepEqual(f.effects, []); await f.adapter.dispose();
});

test('original-scope cancellation joins after revocation without authorizing new page work', async () => {
    const f = fixture(); const signal = new AbortController();
    const operation = f.begin({ signal: signal.signal }); await operation.entered.promise;
    f.revoke(); signal.abort();
    const stopped = f.adapter.cancel(bytes(cancellation(operation.request)));
    await turn(); assert.equal(f.calls.length, 1);
    operation.drain.resolve(); await stopped;
    assert.equal((await operation.result).result.outcome.failed.code, 'cancelled');
    assert.equal(f.effects.length, 1); await f.adapter.dispose();
});

test('malformed, oversized, unknown-version and ambiguous cancellation bytes never cancel', async () => {
    const f = fixture(); const operation = f.begin(); await operation.entered.promise;
    const valid = cancellation(operation.request);
    const inputs = [
        [Buffer.from('{'), 'invalidArguments'], [Buffer.from([0xff]), 'invalidArguments'],
        [Buffer.alloc(65537), 'invalidArguments'],
        [bytes({ ...valid, schemaVersion: 2 }), 'unsupportedVersion'],
        [bytes({ ...valid, actionRequestID: 'invalid' }), 'invalidContext'],
        [bytes({ ...valid, action: { read: {} } }), 'invalidArguments'],
        [bytes({ ...valid, scope: { session: {}, runID: randomUUID() } }), 'invalidContext'],
        [Buffer.from(JSON.stringify(valid).replace('"schemaVersion":1', '"schemaVersion":2,"schemaVersion":1')), 'invalidArguments']
    ];
    for (const [input, code] of inputs) await assert.rejects(f.adapter.cancel(input), { code });
    assert.deepEqual(f.calls, []);
    const stopped = f.adapter.cancel(bytes(valid)); operation.drain.resolve();
    await stopped; await operation.result; await f.adapter.dispose();
});

test('failed original drain reports unresolvedWrite to both callers and fences adapter reuse', async () => {
    const f = fixture(); const signal = new AbortController();
    const operation = f.begin({ signal: signal.signal }); await operation.entered.promise;
    f.host.cancel = async (request) => {
        f.calls.push({ request }); operation.work.reject(new Error('Stopped local command'));
        throw new Error('Synthetic drain failure must not leak');
    };
    signal.abort();
    await assert.rejects(f.adapter.cancel(bytes(cancellation(operation.request))), { code: 'unresolvedWrite' });
    const result = await operation.result;
    assert.equal(result.result.outcome.failed.code, 'unresolvedWrite');
    assert.equal(result.effectState, 'uncertain');
    assert.ok(!result.wire.includes('Synthetic drain failure'));
    const next = { ...operation.request, id: randomUUID(), deadlineEpochMilliseconds: Date.now() + 30000 };
    await assert.rejects(f.adapter.execute(bytes(next)), { code: 'unresolvedWrite' });
    assert.equal(f.effects.length, 1); assert.equal(f.calls.length, 1);
    assert.equal(f.page.closed, false); await f.adapter.dispose();
});

test('cancellation during retired-handle disposal joins the final delayed Host drain', async () => {
    const f = fixture(); const disposeEntered = deferred(); const disposeFinished = deferred();
    const handle = {
        evaluate: async () => ({ connected: true, tag: 'button', type: '', role: '', name: '', identifier: '',
            autocomplete: '', href: '', formAction: '', sensitive: false, oversized: false, label: 'Owned action' }),
        dispose: async () => { disposeEntered.resolve(); await disposeFinished.promise; }
    };
    f.page.evaluate = async () => 'Owned page';
    f.page.locator = () => ({ count: async () => 1, nth: () => ({ elementHandle: async () => handle }) });
    await f.adapter.execute(bytes({ schemaVersion: 1, id: randomUUID(), scope: f.identity,
        expectedURL: f.page.url(), action: { read: {} }, deadlineEpochMilliseconds: Date.now() + 30000 }));
    const operation = f.begin(); await operation.entered.promise;
    let executionFinished = false; let cancellationFinished = false;
    const executed = operation.result.then((result) => { executionFinished = true; return result; });
    operation.work.resolve(); await disposeEntered.promise;
    const cancelled = f.adapter.cancel(bytes(cancellation(operation.request))).then(() => { cancellationFinished = true; });
    await turn(); assert.equal(f.calls.length, 1);
    disposeFinished.resolve(); await turn();
    assert.equal(executionFinished, false); assert.equal(cancellationFinished, false);
    await assert.rejects(f.adapter.execute(bytes({ ...operation.request, id: randomUUID() })), { code: 'duplicateInvocation' });
    operation.drain.resolve(); await cancelled; const result = await executed;
    assert.equal(result.result.outcome.failed.code, 'cancelled'); assert.equal(result.effectState, 'uncertain');
    assert.equal(executionFinished, true); assert.equal(cancellationFinished, true);
    assert.equal(f.calls.length, 1); await f.adapter.dispose();
});
