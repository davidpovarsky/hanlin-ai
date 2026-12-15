import { randomUUID } from 'node:crypto';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ERRORS = new Set([
    'unsupportedVersion', 'invalidContext', 'staleContext', 'unknownTool',
    'invalidArguments', 'denied', 'cancelled', 'deadlineExceeded',
    'duplicateInvocation', 'idempotencyConflict', 'resultMismatch',
    'outputLimitExceeded', 'unresolvedWrite', 'invalidRecord'
]);
const ELEMENTS = 'a:visible,button:visible,input:visible,textarea:visible,select:visible,[role="button"]:visible,[role="link"]:visible';
const SECRET_HINT = /password|passwd|\bpwd\b|secret|token|api[\s_-]*key|authorization|credential|login|username|one[\s_-]*time|otp|\bmfa\b|\b2fa\b|credit[\s_-]*card|\bcvv\b|\bcvc\b/i;

export class BrowserAdapterError extends Error {
    constructor(code) {
        super(code);
        this.name = 'BrowserAdapterError';
        this.code = ERRORS.has(code) ? code : 'invalidRecord';
    }
}

const fail = (code) => { throw new BrowserAdapterError(code); };
const object = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const exactKeys = (value, required, optional = []) => object(value)
    && required.every((key) => Object.hasOwn(value, key))
    && Object.keys(value).every((key) => required.includes(key) || optional.includes(key));
const uuid = (value) => typeof value === 'string' && UUID.test(value);
const boundedString = (value, bytes) => typeof value === 'string' && Buffer.byteLength(value, 'utf8') <= bytes;
const stable = (value) => JSON.stringify(value, (_, item) => object(item)
    ? Object.fromEntries(Object.keys(item).sort().map((key) => [key, item[key]])) : item);

// UUID spelling is not identity. Namespace and object strings remain byte exact,
// including canonically equivalent but differently encoded Unicode strings.
function scopeIdentity(scope) {
    const copy = structuredClone(scope);
    copy.runID = copy.runID.toLowerCase();
    copy.session.id = copy.session.id.toLowerCase();
    copy.session.conversationID = copy.session.conversationID.toLowerCase();
    copy.session.context.sceneID = copy.session.context.sceneID.toLowerCase();
    copy.session.context.generation = copy.session.context.generation.toLowerCase();
    for (const key of ['objectReference', 'sourceRevision']) {
        if (copy.session.context[key] === null) delete copy.session.context[key];
    }
    return stable(copy);
}

function scopeIsValid(scope) {
    if (!exactKeys(scope, ['session', 'runID']) || !uuid(scope.runID)) return false;
    const session = scope.session;
    if (!exactKeys(session, ['id', 'conversationID', 'context'])
        || !uuid(session.id) || !uuid(session.conversationID)) return false;
    const c = session.context;
    if (!exactKeys(c, ['namespace', 'sceneID', 'generation', 'selectionReferences', 'localeIdentifier'],
        ['objectReference', 'sourceRevision']) || !uuid(c.sceneID) || !uuid(c.generation)) return false;
    if (!exactKeys(c.namespace, ['app', 'account', 'workspace', 'space'])) return false;
    if (!Object.values(c.namespace).every((v) => boundedString(v, 128) && v.length > 0)) return false;
    if (!Array.isArray(c.selectionReferences) || !c.selectionReferences.every((v) => typeof v === 'string')) return false;
    return typeof c.localeIdentifier === 'string'
        && ['objectReference', 'sourceRevision'].every((key) => c[key] === undefined || c[key] === null || typeof c[key] === 'string');
}

function httpURL(value) {
    if (typeof value !== 'string' || /[\\\u0000-\u0020\u007f]/u.test(value)) fail('invalidArguments');
    let parsed;
    try { parsed = new URL(value); } catch { fail('invalidArguments'); }
    if (!['http:', 'https:'].includes(parsed.protocol) || !parsed.hostname || parsed.username || parsed.password) fail('invalidArguments');
    return parsed;
}

function rejectDuplicateKeys(text) {
    const stack = [];
    for (let index = 0; index < text.length; index++) {
        const character = text[index];
        if (character === '"') {
            const start = index++;
            while (index < text.length && text[index] !== '"') {
                if (text[index] === '\\') index++;
                index++;
            }
            const top = stack.at(-1);
            if (top?.object && top.expectKey) {
                const key = JSON.parse(text.slice(start, index + 1));
                if (top.keys.has(key)) fail('invalidArguments');
                top.keys.add(key); top.expectKey = false;
            }
        } else if (character === '{' || character === '[') {
            if (stack.length >= 32) fail('invalidArguments');
            stack.push({ object: character === '{', expectKey: true, keys: new Set() });
        } else if (character === '}' || character === ']') stack.pop();
        else if (character === ',' && stack.at(-1)?.object) stack.at(-1).expectKey = true;
    }
}

function decodeEnvelope(payload, maximumBytes) {
    if (!(payload instanceof Uint8Array) || payload.byteLength === 0 || payload.byteLength > maximumBytes) fail('invalidArguments');
    let request;
    try {
        const text = new TextDecoder('utf-8', { fatal: true }).decode(payload);
        request = JSON.parse(text);
        rejectDuplicateKeys(text);
    }
    catch { fail('invalidArguments'); }
    return request;
}

function decodeCancellation(payload, maximumBytes) {
    const request = decodeEnvelope(payload, maximumBytes);
    if (!exactKeys(request, ['schemaVersion', 'id', 'scope', 'actionRequestID'])) fail('invalidArguments');
    if (request.schemaVersion !== 1) fail('unsupportedVersion');
    if (!uuid(request.id) || !uuid(request.actionRequestID) || !scopeIsValid(request.scope)) fail('invalidContext');
    return request;
}

function decodeRequest(payload, maximumBytes) {
    const request = decodeEnvelope(payload, maximumBytes);
    if (!exactKeys(request, ['schemaVersion', 'id', 'scope', 'expectedURL', 'action', 'deadlineEpochMilliseconds'], ['consentRequestID'])) fail('invalidArguments');
    if (request.schemaVersion !== 1) fail('unsupportedVersion');
    if (!uuid(request.id) || !scopeIsValid(request.scope)) fail('invalidContext');
    if (!Number.isSafeInteger(request.deadlineEpochMilliseconds) || request.deadlineEpochMilliseconds <= 0) fail('invalidArguments');
    if (request.consentRequestID !== undefined && request.consentRequestID !== null && !uuid(request.consentRequestID)) fail('invalidArguments');
    httpURL(request.expectedURL);
    if (!object(request.action) || Object.keys(request.action).length !== 1) fail('invalidArguments');
    const [action, args] = Object.entries(request.action)[0];
    switch (action) {
    case 'read': if (!exactKeys(args, [])) fail('invalidArguments'); break;
    case 'navigate': if (!exactKeys(args, ['url'])) fail('invalidArguments'); httpURL(args.url); break;
    case 'select': if (!exactKeys(args, ['elementID']) || !uuid(args.elementID)) fail('invalidArguments'); break;
    case 'scroll': if (!exactKeys(args, ['direction']) || !['up', 'down', 'left', 'right'].includes(args.direction)) fail('invalidArguments'); break;
    case 'fill': if (!exactKeys(args, ['elementID', 'text']) || !uuid(args.elementID) || typeof args.text !== 'string') fail('invalidArguments'); break;
    default: fail('unknownTool');
    }
    return { request, action, args };
}

function utf8Prefix(value, maximumBytes) {
    // Count each scalar once. Repeatedly encoding shorter prefixes is quadratic
    // for multibyte page text. A lone UTF-16 surrogate uses the three-byte
    // replacement scalar so the original Swift JSON decoder can consume it.
    let end = 0;
    let bytes = 0;
    while (end < value.length) {
        const scalar = value.codePointAt(end);
        const size = scalar <= 0x7f ? 1 : scalar <= 0x7ff ? 2 : scalar <= 0xffff ? 3 : 4;
        if (bytes + size > maximumBytes) break;
        bytes += size;
        end += scalar > 0xffff ? 2 : 1;
    }
    return value.slice(0, end).toWellFormed();
}

// These are fixed adapter programs, never JavaScript supplied by a model or page.
function inspectElement(element) {
    let oversized = false;
    const limited = (value) => {
        const text = value || '';
        if (text.length > 1024) oversized = true;
        return text.slice(0, 1024);
    };
    const tag = element.tagName.toLowerCase();
    const containsSensitiveText = (source) => !!source && (
        !!source.closest('[data-hanlin-sensitive],[contenteditable]')
        || !!source.querySelector('[data-hanlin-sensitive],[contenteditable],textarea,select'));
    const associatedLabel = element.labels?.[0];
    const metadata = {
        connected: element.isConnected, tag,
        type: limited(element.getAttribute('type')).toLowerCase(),
        role: limited(element.getAttribute('role')),
        name: limited(element.getAttribute('name')),
        identifier: limited(element.getAttribute('id')),
        autocomplete: limited(element.getAttribute('autocomplete')),
        href: limited(element.getAttribute('href')),
        formAction: limited(element.form?.getAttribute('action')),
        sensitive: containsSensitiveText(element) || containsSensitiveText(associatedLabel),
        label: limited(element.getAttribute('aria-label') || associatedLabel?.textContent
            || (['input', 'textarea', 'select'].includes(tag) ? '' : element.textContent))
    };
    return {
        ...metadata, oversized
    };
}

function readTextExcerpt({ maximumCharacters, maximumNodes }) {
    const excluded = 'script,style,template,noscript,input,textarea,select,[contenteditable],[data-hanlin-sensitive]';
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let result = '';
    let visited = 0;
    let node;
    while (result.length < maximumCharacters && visited++ < maximumNodes && (node = walker.nextNode())) {
        const parent = node.parentElement;
        if (!parent || parent.closest(excluded) || !parent.checkVisibility({ checkVisibilityCSS: true, checkOpacity: true })) continue;
        const part = node.textContent.slice(0, maximumCharacters - result.length).trim();
        if (part) result += (result ? '\n' : '') + part;
    }
    return result.slice(0, maximumCharacters);
}

function isSensitive(metadata) {
    return metadata.sensitive || metadata.oversized || ['password', 'file', 'hidden'].includes(metadata.type)
        || metadata.autocomplete.toLowerCase().split(/\s+/u).some((token) => token.startsWith('cc-') || token === 'webauthn')
        || SECRET_HINT.test([metadata.type, metadata.name, metadata.identifier, metadata.autocomplete, metadata.label].join(' '));
}

/**
 * Thin page adapter for the existing HanlinBrowserActionRequest/Result wire shape.
 * The original Host owns the page, network isolation, live scope, exclusive control,
 * persistent invocation reservation, one-use consent and cancellation/drain.
 * This object owns only short-lived element references for that exact page.
 * It starts no server/browser/agent, stores no grants and accepts no code/selector.
 */
export class HanlinPlaywrightPageAdapter {
    #page; #scope; #host; #limits; #origins; #now;
    #documentID = randomUUID();
    #elements = new Map();
    #retired = [];
    #active = false;
    #cancellationTarget;
    #unresolvedCancellation = false;
    #closed = false;
    #onNavigation;

    constructor({ page, scope, host, allowedOrigins = [], limits = {}, now = Date.now }) {
        if (!page || !scopeIsValid(scope) || !host || typeof host.withInvocation !== 'function'
            || typeof host.isCurrent !== 'function' || typeof host.cancel !== 'function') fail('invalidContext');
        this.#limits = {
            inputBytes: 65536, outputBytes: 65536, textBytes: 8192,
            elements: 48, labelBytes: 256, textNodes: 2048, stepMilliseconds: 5000,
            ...limits
        };
        if (Object.values(this.#limits).some((n) => !Number.isSafeInteger(n) || n <= 0)) fail('invalidArguments');
        this.#origins = new Set(allowedOrigins.map((origin) => {
            const url = httpURL(origin);
            if (url.origin !== origin) fail('invalidArguments');
            return origin;
        }));
        this.#page = page;
        this.#scope = scopeIdentity(scope);
        this.#host = host;
        this.#now = now;
        this.#onNavigation = (frame) => {
            if (frame !== page.mainFrame()) return;
            this.#documentID = randomUUID();
            this.#retireElements();
        };
        page.on('framenavigated', this.#onNavigation);
    }

    #environment(request, action, signal) {
        return Object.freeze({ requestID: request.id, scope: request.scope,
            documentID: this.#documentID, url: this.#page.url(), action, signal });
    }

    #checkOwner(request, environment) {
        if (this.#unresolvedCancellation) fail('unresolvedWrite');
        if (this.#closed || this.#page.isClosed()) fail('cancelled');
        if (environment.signal.aborted) fail(environment.signal.reason === 'deadlineExceeded' ? 'deadlineExceeded' : 'cancelled');
        if (this.#now() >= request.deadlineEpochMilliseconds) fail('deadlineExceeded');
        if (scopeIdentity(request.scope) !== this.#scope) fail('staleContext');
        if (!this.#origins.has(httpURL(this.#page.url()).origin)) fail('denied');
        // Synchronous last-boundary check; an unresolved Promise is never authority.
        if (this.#host.isCurrent(environment) !== true) fail('denied');
    }

    #check(request, environment) {
        this.#checkOwner(request, environment);
        if (environment.documentID !== this.#documentID || request.expectedURL !== this.#page.url()) fail('staleContext');
    }

    #timeout(request) {
        const remaining = request.deadlineEpochMilliseconds - this.#now();
        if (remaining <= 0) fail('deadlineExceeded');
        return Math.max(1, Math.min(remaining, this.#limits.stepMilliseconds));
    }

    #retireElements(elements = this.#elements) {
        this.#retired.push(...Array.from(elements.values(), (entry) => entry.handle));
        elements.clear();
    }

    async #releaseRetired() {
        const retired = this.#retired.splice(0);
        await Promise.allSettled(retired.map(async (handle) => handle.dispose()));
    }

    async #read(request, environment, observationElements) {
        this.#retireElements();
        await this.#releaseRetired();
        this.#check(request, environment);
        const text = await this.#page.evaluate(readTextExcerpt, {
            maximumCharacters: this.#limits.textBytes, maximumNodes: this.#limits.textNodes
        });
        this.#check(request, environment);
        const locator = this.#page.locator(ELEMENTS);
        const count = Math.min(await locator.count(), this.#limits.elements);
        const elements = [];
        for (let index = 0; index < count; index++) {
            this.#check(request, environment);
            const handle = await locator.nth(index).elementHandle({ timeout: this.#timeout(request) });
            if (!handle) continue;
            let retained = false;
            try {
                const metadata = await handle.evaluate(inspectElement);
                this.#check(request, environment);
                if (!metadata.connected || isSensitive(metadata)) continue;
                const id = randomUUID();
                observationElements.set(id, { handle, metadata: stable(metadata), documentID: this.#documentID });
                retained = true;
                elements.push({ id, label: utf8Prefix(metadata.label, this.#limits.labelBytes) });
            } finally {
                if (!retained) await handle.dispose().catch(() => undefined);
            }
        }
        return { observation: { url: this.#page.url(), text: utf8Prefix(text, this.#limits.textBytes), elements } };
    }

    async #element(id, action, request, environment) {
        const element = this.#elements.get(id.toLowerCase());
        if (!element || element.documentID !== this.#documentID) fail('staleContext');
        const metadata = await element.handle.evaluate(inspectElement);
        this.#check(request, environment);
        if (!metadata.connected || stable(metadata) !== element.metadata) fail('staleContext');
        if (isSensitive(metadata)) fail('denied');
        if (action === 'fill' && !(metadata.tag === 'textarea'
            || (metadata.tag === 'input' && ['', 'text', 'search', 'url', 'tel'].includes(metadata.type)))) fail('denied');
        if (!(await element.handle.isVisible()) || !(await element.handle.isEnabled())) fail('denied');
        // Actionability checks also suspend. Do not authorize a node that changed
        // to a different action or sensitive input while those checks were running.
        const readyMetadata = await element.handle.evaluate(inspectElement);
        this.#check(request, environment);
        if (!readyMetadata.connected || stable(readyMetadata) !== element.metadata) fail('staleContext');
        if (isSensitive(readyMetadata)) fail('denied');
        return element.handle;
    }

    /**
     * Receives the ORIGINAL HanlinBrowserCancellationRequest bytes from the trusted
     * Host, never from a separately exposed model/page endpoint. The envelope is
     * correlation, not cancellation authority. Stop targets only the exact active
     * operation; it never follows a later invocation or grants current-scope access.
     * Resolution joins that operation and its original Host cancellation. A failed
     * Host drain rejects with unresolvedWrite; no new acknowledgement wire is minted.
     */
    async cancel(payload) {
        const request = decodeCancellation(payload, this.#limits.inputBytes);
        const target = this.#cancellationTarget;
        if (!target || request.actionRequestID.toLowerCase() !== target.actionRequestID
            || scopeIdentity(request.scope) !== target.scope) fail('resultMismatch');
        target.abort();
        await target.drained;
        if (target.cancellationFailed()) fail('unresolvedWrite');
    }

    /**
     * Receives the ORIGINAL bounded UTF-8 JSON bytes from the Host tool boundary.
     * host.withInvocation must reserve that original invocation and consume exact
     * one-action consent before invoking perform; it must await perform and retain
     * its ownership through cancellation/drain. Returning without perform is denial.
     * Page/network actions remain uncertain effects until the original Host reconciles.
     */
    async execute(payload, { signal } = {}) {
        const { request, action, args } = decodeRequest(payload, this.#limits.inputBytes);
        if (this.#unresolvedCancellation) fail('unresolvedWrite');
        if (this.#closed) fail('cancelled');
        if (this.#active) fail('duplicateInvocation');
        this.#active = true;
        const controller = new AbortController();
        const environment = this.#environment(request, action, controller.signal);
        const observationElements = action === 'read' ? new Map() : undefined;
        let invoked = false;
        let admissionOpen = true;
        let dispatched = false;
        let outcome;
        let cancellation;
        let work;
        let workSettled = false;
        let failureCode;
        let cancellationFailed = false;
        let resolveDrained;
        const drained = new Promise((resolve) => { resolveDrained = resolve; });
        const abort = (reason) => {
            if (controller.signal.aborted) return;
            controller.abort(reason);
            // Cancellation is routed to the original owner, never silently raced.
            cancellation = Promise.resolve().then(() => this.#host.cancel(request, environment))
                .catch(() => { cancellationFailed = true; });
        };
        const onAbort = () => abort('cancelled');
        signal?.addEventListener('abort', onAbort, { once: true });
        if (signal?.aborted) onAbort();
        const remaining = request.deadlineEpochMilliseconds - this.#now();
        const timer = setTimeout(() => abort('deadlineExceeded'), Math.max(1, Math.min(remaining, this.#limits.stepMilliseconds)));
        try {
            this.#check(request, environment);
            if (action === 'navigate' && !this.#origins.has(httpURL(args.url).origin)) fail('denied');
            if (action !== 'read' && !request.consentRequestID) fail('denied');
            this.#cancellationTarget = Object.freeze({
                actionRequestID: request.id.toLowerCase(), scope: scopeIdentity(request.scope),
                abort: () => abort('cancelled'), drained,
                cancellationFailed: () => cancellationFailed
            });
            await this.#host.withInvocation(request, Buffer.from(payload), environment, () => {
                if (!admissionOpen) fail('denied');
                if (invoked) fail('duplicateInvocation');
                invoked = true;
                work = (async () => {
                this.#check(request, environment);
                if (action === 'read') {
                    outcome = await this.#read(request, environment, observationElements);
                    return;
                }
                let element;
                if (action === 'select' || action === 'fill') element = await this.#element(args.elementID, action, request, environment);
                this.#check(request, environment);
                dispatched = true;
                const options = { timeout: this.#timeout(request) };
                if (action === 'navigate') await this.#page.goto(args.url, { ...options, waitUntil: 'domcontentloaded' });
                else if (action === 'select') await element.click(options);
                else if (action === 'fill') await element.fill(args.text, options);
                else {
                    const steps = { up: [0, -480], down: [0, 480], left: [-480, 0], right: [480, 0] };
                    await this.#page.mouse.wheel(...steps[args.direction]);
                }
                // Navigation can legitimately change URL/document. Scope/control is
                // still revalidated against the current environment after dispatch.
                this.#checkOwner(request, this.#environment(request, action, controller.signal));
                outcome = { completed: {} };
                })().finally(() => { workSettled = true; });
                // Keep a joined completion even if a faulty host returns before it.
                work.catch(() => undefined);
                return work;
            });
            admissionOpen = false;
            await work;
            if (!invoked || !outcome) fail('denied');
            if (action === 'read') this.#check(request, environment);
            else this.#checkOwner(request, this.#environment(request, action, controller.signal));
        } catch (error) {
            admissionOpen = false;
            const code = controller.signal.aborted
                ? (controller.signal.reason === 'deadlineExceeded' ? 'deadlineExceeded' : 'cancelled')
                : (ERRORS.has(error?.code) ? error.code : error?.name === 'TimeoutError' ? 'deadlineExceeded' : 'invalidRecord');
            failureCode = code;
            // A settled pre-dispatch refusal has no owned page operation to stop.
            // Still cancel/join unfinished work or any uncertain dispatched effect.
            if (work && !outcome && (dispatched || !workSettled)) abort('cancelled');
        } finally {
            admissionOpen = false;
            await work?.catch(() => undefined);
            if (observationElements && (failureCode || controller.signal.aborted)) {
                this.#retireElements(observationElements);
            }
            // Cancellation can arrive while a retired handle is being disposed.
            // Finish that await before sealing every cancellation input; only then
            // is the captured original Host cancellation promise final.
            await this.#releaseRetired();
            clearTimeout(timer);
            signal?.removeEventListener('abort', onAbort);
            this.#cancellationTarget = undefined;
            await cancellation;
            if (cancellationFailed) {
                // The original worker has not provided a clean drain. Fence this
                // instance without closing or replacing Host-owned resources.
                failureCode = 'unresolvedWrite';
                this.#unresolvedCancellation = true;
                this.#closed = true;
            }
        }
        try {
            // Cleanup itself awaits work. Revalidate before publishing the observation.
            if (!failureCode) {
                try {
                    if (action === 'read') this.#check(request, environment);
                    else this.#checkOwner(request, this.#environment(request, action, controller.signal));
                } catch (error) {
                    failureCode = ERRORS.has(error?.code) ? error.code : 'invalidRecord';
                }
            }
            if (failureCode) outcome = { failed: { code: failureCode } };
            const result = { schemaVersion: 1, id: request.id, scope: request.scope, outcome };
            let wire = Buffer.from(JSON.stringify(result));
            if (wire.length > this.#limits.outputBytes) {
                result.outcome = { failed: { code: 'outputLimitExceeded' } };
                wire = Buffer.from(JSON.stringify(result));
                if (wire.length > this.#limits.outputBytes) fail('outputLimitExceeded');
            }
            if (result.outcome.observation) this.#elements = observationElements;
            return Object.freeze({ result, wire, effectState: dispatched ? 'uncertain'
                : outcome.failed ? 'notDispatched' : 'confirmedNoEffect' });
        } finally {
            if (observationElements?.size && this.#elements !== observationElements) {
                this.#retireElements(observationElements);
                await this.#releaseRetired();
            }
            this.#active = false;
            resolveDrained();
        }
    }

    /** Detaches only this adapter. The original Host retains browser/page ownership. */
    async dispose() {
        if (this.#active) fail('unresolvedWrite');
        this.#closed = true;
        this.#page.off('framenavigated', this.#onNavigation);
        this.#retireElements();
        await this.#releaseRetired();
    }
}
