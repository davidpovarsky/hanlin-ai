import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { BrowserAdapterError, HanlinPlaywrightPageAdapter } from './hanlin-playwright-page-adapter.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const origin = 'http://hanlin-browser-fixture.invalid';
const input = Object.fromEntries(process.argv.slice(2).map((arg) => {
    const match = /^--(playwright-module|chromium|evidence)=(.+)$/.exec(arg);
    if (!match) throw new Error('Only --playwright-module, --chromium and --evidence paths are accepted');
    return [match[1], match[2]];
}));
if (!input['playwright-module'] || !input.chromium || !input.evidence) {
    throw new Error('Provide exact existing Playwright module, Chromium executable and new evidence directory');
}
const evidenceDirectory = resolve(input.evidence);
await mkdir(evidenceDirectory, { recursive: false });
const hash = (data) => createHash('sha256').update(data).digest('hex');
async function fileHash(path) {
    const digest = createHash('sha256');
    for await (const chunk of createReadStream(path)) digest.update(chunk);
    return digest.digest('hex');
}
const require = createRequire(import.meta.url);
const modulePath = resolve(input['playwright-module']);
const manifest = JSON.parse(await readFile(resolve(modulePath, 'package.json')));
if (manifest.name !== 'playwright-core' || manifest.version !== '1.66.0-alpha-2026-12-10') {
    throw new Error('This pilot requires the original pinned playwright-core 1.66.0-alpha-2026-12-10');
}
const { chromium } = require(modulePath);
const started = Date.now();
const receipt = {
    schemaVersion: 1, atUTC: new Date().toISOString(), status: 'STARTED',
    scope: 'Owned in-memory fixture only; no production Host/Native/iPad acceptance',
    node: process.version, platform: process.platform, arch: process.arch,
    playwright: { name: manifest.name, version: manifest.version },
    chromium: { executable: resolve(input.chromium), sha256: await fileHash(input.chromium), upstreamArchiveIntegrity: 'NOT_VERIFIED' },
    source: {
        adapterSHA256: await fileHash(resolve(here, 'hanlin-playwright-page-adapter.mjs')),
        runnerSHA256: await fileHash(fileURLToPath(import.meta.url)),
        fixtureSHA256: await fileHash(resolve(here, 'Fixtures/owned-form.html'))
    },
    launchOptions: { headless: true, chromiumSandbox: true, executablePath: resolve(input.chromium), timeout: 15000 },
    contextOptions: { acceptDownloads: false, serviceWorkers: 'block', permissions: [] },
    fixtureOrigin: origin, network: { scope: 'Page routes only; browser-wide networking is not measured',
        fulfilledFixtureRequests: 0, blockedRequests: 0, externalFixtureHTTPRequestsForwarded: 0 },
    tests: [], browserClosed: false, hostIntegrated: false, physicalDevice: 'NOT_RUN'
};
let browser; let context; let adapter;
const mark = (name) => receipt.tests.push({ name, status: 'PASS' });
try {
    // Never disable Chromium's sandbox or add fallback launch flags on failure.
    browser = await chromium.launch(receipt.launchOptions);
    receipt.chromium.version = browser.version();
    context = await browser.newContext(receipt.contextOptions);
    const html = await readFile(resolve(here, 'Fixtures/owned-form.html'), 'utf8');
    await context.route('**/*', async (route) => {
        const url = new URL(route.request().url());
        if (url.origin === origin && ['/','/second'].includes(url.pathname) && route.request().method() === 'GET') {
            receipt.network.fulfilledFixtureRequests++;
            await route.fulfill({ status: 200, contentType: 'text/html; charset=utf-8', body: html });
        } else if (url.origin === origin && url.pathname === '/pending') {
            // Deliberately held fixture navigation, released by owned cancellation.
            // No HTTP request is forwarded to a server.
            receipt.network.fulfilledFixtureRequests++;
        } else {
            receipt.network.blockedRequests++;
            await route.abort('blockedbyclient');
        }
    });
    await context.routeWebSocket('**/*', (socket) => { receipt.network.blockedRequests++; socket.close(); });
    const page = await context.newPage();
    await page.goto(origin + '/', { waitUntil: 'domcontentloaded', timeout: 5000 });
    mark('open_owned_fixture');
    const scope = { runID: randomUUID(), session: { id: randomUUID(), conversationID: randomUUID(), context: {
        namespace: { app: 'hanlin-fixture', account: 'synthetic', workspace: 'owned-fixture', space: 'isolated' },
        sceneID: randomUUID(), generation: randomUUID(), selectionReferences: [], localeIdentifier: 'en'
    } } };
    const approved = new Map(); const reserved = new Set();
    let mode = 'agent'; let active = true; let cancellationDrained = false;
    // Fixture authority only. Production must connect the original Host owner;
    // this test double is deliberately not exported as an authorization service.
    const host = {
        isCurrent: (environment) => active && mode === 'agent' && !environment.signal.aborted
            && JSON.stringify(environment.scope) === JSON.stringify(scope),
        withInvocation: async (request, bytes, environment, perform) => {
            if (reserved.has(request.id)) throw new BrowserAdapterError('duplicateInvocation');
            reserved.add(request.id);
            if (environment.action !== 'read') {
                if (!request.consentRequestID || approved.get(request.id) !== hash(bytes)) throw new BrowserAdapterError('denied');
                approved.delete(request.id);
            }
            await perform();
        },
        cancel: async () => { active = false; await page.close(); cancellationDrained = true; }
    };
    adapter = new HanlinPlaywrightPageAdapter({ page, scope, host, allowedOrigins: [origin] });
    const makeRequest = (action = { read: {} }, changes = {}) => ({ schemaVersion: 1, id: randomUUID(), scope,
        expectedURL: page.url(), action, deadlineEpochMilliseconds: Date.now() + 5000, ...changes });
    const execute = async (action, approve = false, options = {}, changes = {}) => {
        const request = makeRequest(action, { ...(approve ? { consentRequestID: randomUUID() } : {}), ...changes });
        const bytes = Buffer.from(JSON.stringify(request));
        if (approve) approved.set(request.id, hash(bytes));
        return adapter.execute(bytes, options);
    };
    let response = await execute({ read: {} });
    let observation = response.result.outcome.observation;
    assert.ok(observation.text.includes('Owned fixture')); assert.ok(observation.text.includes('בדיקה מקומית'));
    assert.ok(!response.wire.includes('SYNTHETIC_ONLY'));
    assert.ok(!observation.elements.some((entry) => /password|api key|one time/i.test(entry.label)));
    mark('read_text_and_elements_without_sensitive_values');
    const inputElement = observation.elements.find((entry) => entry.label.trim() === 'Display name');
    const saveElement = observation.elements.find((entry) => entry.label.trim() === 'Save locally');
    assert.ok(inputElement && saveElement);

    response = await execute({ select: { elementID: saveElement.id } });
    assert.equal(response.result.outcome.failed.code, 'denied');
    assert.equal(await page.getByRole('status').innerText(), 'Not saved');
    mark('unapproved_click_denied_without_effect');

    response = await execute({ fill: { elementID: inputElement.id, text: 'Fixture Name' } }, true);
    assert.deepEqual(response.result.outcome, { completed: {} }); assert.equal(response.effectState, 'uncertain');
    response = await execute({ select: { elementID: saveElement.id } }, true);
    assert.deepEqual(response.result.outcome, { completed: {} });
    response = await execute({ read: {} }); observation = response.result.outcome.observation;
    assert.ok(observation.text.includes('Saved locally 1: Fixture Name'));
    mark('approved_input_click_and_real_dom_status_result');

    const staleID = observation.elements.find((entry) => entry.label.trim() === 'Save locally').id;
    response = await execute({ navigate: { url: origin + '/second' } }, true);
    assert.deepEqual(response.result.outcome, { completed: {} });
    response = await execute({ select: { elementID: staleID } }, true);
    assert.equal(response.result.outcome.failed.code, 'staleContext');
    assert.equal(await page.getByRole('status').innerText(), 'Not saved');
    mark('navigation_invalidates_prior_document_elements');

    response = await execute({ navigate: { url: 'https://unapproved-fixture.invalid/' } }, true);
    assert.equal(response.result.outcome.failed.code, 'denied'); assert.equal(page.url(), origin + '/second');
    mark('unapproved_origin_never_navigated');

    mode = 'manual';
    response = await execute({ scroll: { direction: 'down' } }, true);
    assert.equal(response.result.outcome.failed.code, 'denied'); mode = 'agent';
    mark('manual_control_disables_agent_dispatch');

    const altered = structuredClone(scope); altered.session.context.namespace.account = 'other-fixture';
    response = await execute({ read: {} }, false, {}, { scope: altered });
    assert.equal(response.result.outcome.failed.code, 'staleContext');
    mark('different_account_cannot_read_fixture');

    const abort = new AbortController();
    const waiting = page.waitForRequest(origin + '/pending', { timeout: 2000 });
    const pending = execute({ navigate: { url: origin + '/pending' } }, true, { signal: abort.signal });
    await waiting; abort.abort(); response = await pending;
    assert.equal(response.result.outcome.failed.code, 'cancelled'); assert.equal(response.effectState, 'uncertain');
    assert.ok(cancellationDrained && page.isClosed());
    mark('cancel_dispatched_navigation_awaits_original_page_close');
    receipt.status = 'PASS_OWNED_FIXTURE_ONLY';
} catch (error) {
    receipt.status = browser ? 'FAILED' : 'BLOCKED_BROWSER_LAUNCH';
    receipt.failure = { name: error.name, code: error.code || null, message: String(error.message).slice(0, 12000) };
    process.exitCode = browser ? 1 : 2;
} finally {
    if (adapter) await adapter.dispose().catch(() => undefined);
    if (context) await context.close().catch(() => undefined);
    if (browser) { await browser.close(); receipt.browserClosed = !browser.isConnected(); }
    receipt.durationMilliseconds = Date.now() - started;
    await writeFile(resolve(evidenceDirectory, 'RESULT.json'), JSON.stringify(receipt, null, 2) + '\n', { flag: 'wx' });
    console.log(JSON.stringify({ status: receipt.status, tests: receipt.tests, durationMilliseconds: receipt.durationMilliseconds,
        browserClosed: receipt.browserClosed, evidenceDirectory, failure: receipt.failure ? { name: receipt.failure.name, code: receipt.failure.code } : null }));
}
