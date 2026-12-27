import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { once } from 'node:events';
import { mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { createIntrospectionVerifier, SCOPES, validatePrincipal } from '../src/auth.mjs';
import { RequestLedger } from '../src/ledger.mjs';
import { DeviceBroker } from '../src/broker.mjs';
import { createGatewayHTTP, createNodeServer } from '../src/http.mjs';
import { parseWireJSON } from '../src/errors.mjs';

const publicURL = 'https://bridge.test';
const issuer = 'https://accounts.test';
const resource = publicURL + '/mcp';
const host = 'bridge.test';

function request(port, path, { token = 'client', body, raw, headers = {}, method = 'POST', signal } = {}) {
  const bytes = raw ?? (body === undefined ? '' : JSON.stringify(body));
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, path, method, signal, headers: { host, accept: 'application/json, text/event-stream', ...(token ? { authorization: 'Bearer ' + token } : {}), ...(method === 'POST' ? { 'content-type': 'application/json', 'content-length': Buffer.byteLength(bytes) } : {}), ...headers } }, res => {
      const chunks = []; res.on('data', data => chunks.push(data)); res.once('error', reject);
      res.once('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        let value;
        if (res.headers['content-type']?.includes('text/event-stream')) {
          const data = text.split('\n').filter(line => line.startsWith('data: ')).map(line => JSON.parse(line.slice(6)));
          value = data.at(-1);
        } else if (text) { try { value = JSON.parse(text); } catch { value = text; } }
        resolve({ status: res.statusCode, headers: res.headers, text, value });
      });
    });
    req.once('error', reject); req.end(bytes);
  });
}

const claims = (overrides = {}) => ({ active: true, token_type: 'Bearer', iss: issuer, aud: resource, exp: Math.floor(Date.now() / 1000) + 3600, sub: 'user-a', tenant_id: 'tenant-a', account_id: 'account-a', client_id: 'test-client', client_name: 'Authenticated test client', scope: SCOPES.read + ' ' + SCOPES.write, ...overrides });

function registration(overrides = {}) {
  return {
    wireVersion: 1, deviceID: 'ipad-a', deviceName: 'Fixture iPad', appName: 'Notebook',
    session: { id: randomUUID(), conversationID: randomUUID(), context: { namespace: { app: 'notebook', account: 'account-a', workspace: 'workspace-a', space: 'space-a' }, sceneID: randomUUID(), generation: randomUUID(), objectReference: 'document-a', selectionReferences: [], sourceRevision: 'revision-1', localeIdentifier: 'he' } },
    capabilityRevision: '18446744073709551615', allowsWrites: true, allowsSelection: false,
    tools: [
      { alias: 'document.read', logicalToolID: 'documents:read', description: 'Read an authorized document', inputSchema: { type: 'object', properties: { value: {} }, additionalProperties: false }, readOnly: true },
      { alias: 'document.edit', logicalToolID: 'documents:edit', description: 'Edit after native confirmation', inputSchema: { type: 'object', properties: { text: { type: 'string' } }, required: ['text'], additionalProperties: false }, readOnly: false }
    ], ...overrides
  };
}

async function fixture(t, options = {}) {
  const directory = mkdtempSync(join(tmpdir(), 'hanlin-gateway-test-'));
  const tokens = new Map([
    ['client', claims()],
    ['read', claims({ client_id: 'read-client', scope: SCOPES.read })],
    ['other', claims({ tenant_id: 'tenant-b', account_id: 'account-b', sub: 'user-b' })],
    ['device', claims({ client_id: 'native-notebook', scope: SCOPES.device, device_id: 'ipad-a', app_id: 'notebook' })],
    ['wrong-device', claims({ client_id: 'native-notebook', scope: SCOPES.device, device_id: 'ipad-b', app_id: 'notebook' })]
  ]);
  const authority = {};
  const introspection = http.createServer(async (req, res) => {
    let data = ''; for await (const chunk of req) data += chunk;
    assert.equal(req.headers.authorization, 'Basic ' + Buffer.from('fixture-id:fixture-secret').toString('base64'));
    const params = new URLSearchParams(data);
    if (authority.beforeReply) await authority.beforeReply(params.get('token'));
    res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify(tokens.get(params.get('token')) ?? { active: false }));
  });
  introspection.listen(0, '127.0.0.1'); await once(introspection, 'listening');
  const ledger = new RequestLedger(directory), audit = [];
  const broker = new DeviceBroker({ ledger, pollMs: 100, ...options.broker, audit: event => audit.push(event) });
  const verifier = createIntrospectionVerifier({ issuer, resource, introspectionURL: 'http://127.0.0.1:' + introspection.address().port + '/introspect', clientID: 'fixture-id', clientSecret: 'fixture-secret', allowLoopback: true });
  const gateway = createGatewayHTTP({ broker, verifyToken: verifier, publicURL, issuer, ...options.http });
  const server = createNodeServer(gateway, publicURL); server.listen(0, '127.0.0.1'); await once(server, 'listening');
  const port = server.address().port;
  t.after(async () => {
    broker.close(); await gateway.close(); server.closeAllConnections(); introspection.closeAllConnections();
    await Promise.all([new Promise(resolve => server.close(resolve)), new Promise(resolve => introspection.close(resolve))]);
    ledger.close(); rmSync(directory, { recursive: true, force: true });
  });
  return {
    port, broker, ledger, directory, audit, tokens, authority,
    req: (path, opts) => request(port, path, opts),
    rpc: (method, params = {}, extra = {}) => request(port, '/mcp', { body: { jsonrpc: '2.0', id: randomUUID(), method, params }, headers: { 'MCP-Protocol-Version': '2025-11-25' }, ...extra }),
    modern: (method, params = {}, extra = {}) => request(port, '/mcp', { body: { jsonrpc: '2.0', id: randomUUID(), method, params: { ...params, _meta: { 'io.modelcontextprotocol/protocolVersion': '2026-07-28', 'io.modelcontextprotocol/clientInfo': { name: 'gateway-test', version: '1' }, 'io.modelcontextprotocol/clientCapabilities': {} } } }, headers: { 'MCP-Protocol-Version': '2026-07-28', 'Mcp-Method': method, ...(method === 'tools/call' ? { 'Mcp-Name': params.name } : {}) }, ...extra }),
    register: async (payload = registration()) => {
      const response = await request(port, '/v1/devices/register', { token: 'device', body: payload });
      assert.equal(response.status, 200, response.text);
      return { payload, ...response.value };
    }
  };
}

async function names(f) {
  const result = await f.rpc('tools/list'); assert.equal(result.status, 200, result.text);
  assert.ok(result.value?.result?.tools, result.text);
  return result.value.result.tools;
}
async function nativeCall(f, route, { write = false, args = {}, requestID = randomUUID(), token = 'client', extra = {} } = {}) {
  const catalog = await names(f);
  const tool = catalog.find(item => item._meta?.['com.hanlin/logicalToolID'] === (write ? 'documents:edit' : 'documents:read'));
  assert.ok(tool);
  const pending = f.rpc('tools/call', { name: tool.name, arguments: { routeID: route.routeID, requestID, arguments: args, ...extra } }, { token });
  const poll = await f.req('/v1/devices/poll', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  assert.equal(poll.status, 200, poll.text); assert.equal(poll.value.commands.length, 1, poll.text);
  return { pending, command: poll.value.commands[0], tool, requestID };
}

function nativeResult(route, command, effectState = 'confirmedNoEffect', text = 'Actual fixture host response') {
  return { routeID: route.routeID, sessionID: route.payload.session.id, requestID: command.requestID, result: { effectState, content: [{ type: 'text', text }], structuredContent: { originalReceipt: { context: structuredClone(route.payload.session.context), effectState, result: { fixtureNativeReceipt: true } } } } };
}

test('OAuth resource metadata and missing auth challenge expose no native content', async t => {
  const f = await fixture(t);
  const metadata = await f.req('/.well-known/oauth-protected-resource/mcp', { token: null, method: 'GET' });
  assert.equal(metadata.status, 200); assert.equal(metadata.value.resource, resource); assert.deepEqual(metadata.value.authorization_servers, [issuer]);
  const denied = await f.rpc('tools/list', {}, { token: null });
  assert.equal(denied.status, 401); assert.match(denied.headers['www-authenticate'], /resource_metadata=/u);
  assert.equal(denied.headers['cache-control'], 'no-store');
  assert.deepEqual(metadata.value.scopes_supported, [SCOPES.read, SCOPES.write]);
  const connectorScope = denied.headers['www-authenticate'].match(/scope="([^"]+)"/u)?.[1];
  assert.equal(connectorScope, metadata.value.scopes_supported.join(' '));

  const deviceDenied = await f.req('/v1/devices/register', { token: null });
  assert.equal(deviceDenied.status, 401);
  assert.doesNotMatch(deviceDenied.headers['www-authenticate'], /scope="hanlin.tools/u);
});

test('trusted introspection rejects revoked, expired, wrong-audience, wrong-issuer and missing account claims', async t => {
  const f = await fixture(t);
  const bad = [{ active: false }, { exp: 1 }, { aud: 'https://other.test/mcp' }, { iss: 'https://evil.test' }, { account_id: undefined }, { tenant_id: undefined }, { token_type: 'ID' }];
  for (const value of bad) {
    f.tokens.set('bad', claims(value));
    const response = await f.rpc('tools/list', {}, { token: 'bad' }); assert.equal(response.status, 401, JSON.stringify(value));
  }
});

test('real legacy initialize and modern discover share one native registry', async t => {
  const f = await fixture(t); await f.register();
  const initial = await f.rpc('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'fixture-client', version: '1' } });
  assert.equal(initial.status, 200, initial.text); assert.equal(initial.value.result.protocolVersion, '2025-11-25');
  const discover = await f.modern('server/discover');
  assert.equal(discover.status, 200, discover.text); assert.ok(discover.value.result.supportedVersions.includes('2026-07-28'));
  const legacy = await f.rpc('tools/list'), modern = await f.modern('tools/list');
  assert.deepEqual(modern.value.result.tools.map(x => x.name), legacy.value.result.tools.map(x => x.name));
  assert.equal(modern.headers['cache-control'], 'no-store'); assert.equal(modern.headers['mcp-session-id'], undefined);
});

test('MCP protocol/header disagreement, untrusted Host and Origin are rejected before native dispatch', async t => {
  const f = await fixture(t); await f.register();
  const mismatch = await f.modern('tools/list', {}, { headers: { 'MCP-Protocol-Version': '2026-07-28', 'Mcp-Method': 'tools/call' } });
  assert.equal(mismatch.status, 400, mismatch.text); assert.equal(mismatch.value.error.code, -32020);
  assert.equal((await f.rpc('tools/list', {}, { headers: { host: 'attacker.test' } })).status, 400);
  assert.equal((await f.rpc('tools/list', {}, { headers: { origin: 'https://attacker.test' } })).status, 403);
  assert.equal((await f.req('/mcp?access_token=secret', { body: {} })).status, 400);
  assert.equal(f.broker.requests.size, 0);
});

test('device binding, scene replacement, UInt64 capability revision and selection opt-in fail closed', async t => {
  const f = await fixture(t); const payload = registration();
  assert.equal((await f.req('/v1/devices/register', { token: 'wrong-device', body: payload })).status, 403);
  const selected = registration(); selected.session.context.selectionReferences = ['private-selection'];
  assert.equal((await f.req('/v1/devices/register', { token: 'device', body: selected })).status, 403);
  assert.equal((await f.req('/v1/devices/register', { token: 'device', body: registration({ capabilityRevision: 18446744073709551615 }) })).status, 400);
  const route = await f.register(payload);
  assert.equal((await f.req('/v1/devices/register', { token: 'device', body: payload })).status, 409);
  assert.equal((await f.req('/v1/devices/heartbeat', { token: 'device', body: { routeID: route.routeID, sessionID: payload.session.id, capabilityRevision: '1' } })).status, 409);
});

test('tenant and account isolation hides routes and refuses foreign revocation/results', async t => {
  const f = await fixture(t); const route = await f.register();
  const list = await f.rpc('tools/call', { name: 'hanlin_list_routes', arguments: {} }, { token: 'other' });
  assert.deepEqual(list.value.result.structuredContent.routes, []);
  f.tokens.set('foreign-device', claims({ sub: 'user-b', tenant_id: 'tenant-b', account_id: 'account-b', scope: SCOPES.device, device_id: 'ipad-a', app_id: 'notebook' }));
  const revoke = await f.req('/v1/devices/revoke', { token: 'foreign-device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  assert.equal(revoke.status, 404); assert.equal(f.broker.routes.size, 1);
});

test('native read traverses actual HTTP poll/result and preserves full authoritative receipt', async t => {
  const f = await fixture(t); const route = await f.register();
  const call = await nativeCall(f, route);
  assert.equal(call.command.alias, 'document.read'); assert.equal(call.command.sessionID, route.payload.session.id); assert.deepEqual(call.command.context, route.payload.session.context);
  assert.equal(call.command.capabilityRevision, '18446744073709551615');
  const submitted = await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command) });
  assert.equal(submitted.status, 200, submitted.text);
  const response = await call.pending; assert.equal(response.status, 200, response.text);
  assert.equal(response.value.result.content[0].text, 'Actual fixture host response');
  assert.deepEqual(response.value.result.structuredContent.originalReceipt.context, route.payload.session.context);
  const heart = await f.req('/v1/devices/heartbeat', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id, capabilityRevision: route.payload.capabilityRevision } });
  assert.deepEqual(heart.value.clientNames, ['Authenticated test client']);
});

test('write opt-in and OAuth write scope both restrict catalog; stale revision never reaches native', async t => {
  const f = await fixture(t); const route = await f.register();
  const readCatalog = await f.rpc('tools/list', {}, { token: 'read' });
  assert.equal(readCatalog.value.result.tools.some(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:edit'), false);
  const tool = (await names(f)).find(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:edit');
  const stale = await f.rpc('tools/call', { name: tool.name, arguments: { routeID: route.routeID, requestID: randomUUID(), arguments: { text: 'change' }, expectedRevision: 'old' } });
  assert.equal(stale.value.result.isError, true); assert.equal(stale.value.result.structuredContent.error, 'stale_revision');
  assert.equal(f.broker.requests.size, 0);
  await f.req('/v1/devices/revoke', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  await f.register(registration({ allowsWrites: false }));
  assert.equal((await names(f)).some(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:edit'), false);
});

test('delivered write is never replayed, changed input conflicts, and receipt lookup is metadata only', async t => {
  const f = await fixture(t); const route = await f.register();
  const call = await nativeCall(f, route, { write: true, args: { text: 'PRIVATE DOCUMENT PAYLOAD' }, extra: { expectedRevision: 'revision-1' } });
  const secondPoll = await f.req('/v1/devices/poll', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  assert.deepEqual(secondPoll.value.commands, []);
  await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command, 'confirmedCommitted', 'PRIVATE RESULT') });
  assert.equal((await call.pending).value.result.isError, false);
  const replay = await f.rpc('tools/call', { name: call.tool.name, arguments: { routeID: route.routeID, requestID: call.requestID, arguments: { text: 'PRIVATE DOCUMENT PAYLOAD' }, expectedRevision: 'revision-1' } });
  assert.equal(replay.value.result.structuredContent.error, 'duplicate_request');
  const changed = await f.rpc('tools/call', { name: call.tool.name, arguments: { routeID: route.routeID, requestID: call.requestID, arguments: { text: 'DIFFERENT' } } });
  assert.equal(changed.value.result.structuredContent.error, 'idempotency_conflict');
  const receipt = await f.rpc('tools/call', { name: 'hanlin_get_receipt', arguments: { requestID: call.requestID } });
  assert.equal(receipt.value.result.structuredContent.effectState, 'confirmedCommitted');
  assert.equal(receipt.text.includes('PRIVATE'), false);
  for (const file of readdirSync(f.directory)) assert.equal(readFileSync(join(f.directory, file)).includes(Buffer.from('PRIVATE')), false, file);
  assert.equal(JSON.stringify(f.audit).includes('PRIVATE'), false);
});

test('disconnect after delivery reports uncertain; late receipt reconciles without reviving output or route', async t => {
  const f = await fixture(t); const route = await f.register();
  const call = await nativeCall(f, route, { write: true, args: { text: 'edit' } });
  await f.req('/v1/devices/revoke', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  const interrupted = await call.pending;
  assert.equal(interrupted.value.result.structuredContent.effectState, 'uncertain');
  const late = await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command, 'confirmedCommitted', 'do not re-deliver') });
  assert.equal(late.status, 200, late.text); assert.equal(f.broker.routes.size, 0);
  assert.equal(f.broker.receipt(validatePrincipal(claims(), { issuer, resource }), call.requestID).effectState, 'confirmedCommitted');
  assert.equal(interrupted.text.includes('do not re-deliver'), false);
  const next = await f.register();
  const replay = await f.rpc('tools/call', { name: call.tool.name, arguments: { routeID: next.routeID, requestID: call.requestID, arguments: { text: 'edit' } } });
  assert.equal(replay.value.result.structuredContent.error, 'idempotency_conflict');
});

test('deadline after delivery returns uncertainty and enqueues cancellation exactly once', async t => {
  const f = await fixture(t, { broker: { callMs: 250 } }); const route = await f.register();
  const call = await nativeCall(f, route, { write: true, args: { text: 'edit' } });
  const result = await call.pending;
  assert.equal(result.value.result.structuredContent.error, 'deadline_exceeded'); assert.equal(result.value.result.structuredContent.effectState, 'uncertain');
  const cancel = await f.req('/v1/devices/poll', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  assert.deepEqual(cancel.value.commands, [{ kind: 'cancel', requestID: call.requestID }]);
});

test('lease expiry becomes offline with no phantom connected route', async t => {
  const f = await fixture(t); const route = await f.register();
  f.broker.routes.get(route.routeID).leaseExpiresAt = Date.now() - 1;
  const beat = await f.req('/v1/devices/heartbeat', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id, capabilityRevision: route.payload.capabilityRevision } });
  assert.equal(beat.status, 409); assert.equal(beat.value.error, 'device_offline');
  const routes = await f.rpc('tools/call', { name: 'hanlin_list_routes', arguments: {} }); assert.deepEqual(routes.value.result.structuredContent.routes, []);
});

test('wrong-scope native result is rejected and client revocation suppresses pending private output', async t => {
  const f = await fixture(t); const route = await f.register(); const call = await nativeCall(f, route);
  const bad = nativeResult(route, call.command); bad.result.structuredContent.originalReceipt.context.namespace.account = 'wrong';
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body: bad })).status, 409);
  f.tokens.set('client', { active: false });
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command, 'confirmedNoEffect', 'SECRET NATIVE OUTPUT') })).status, 200);
  const revoked = await call.pending;
  assert.equal(revoked.value.result.isError, true); assert.equal(revoked.text.includes('SECRET NATIVE OUTPUT'), false);
});

test('duplicate keys, deep/oversized input, external schema references and undeclared args are rejected', async t => {
  const f = await fixture(t); const route = await f.register();
  assert.equal((await f.req('/v1/devices/heartbeat', { token: 'device', raw: '{"routeID":"a","routeID":"b"}' })).value.error, 'duplicate_json_key');
  assert.equal((await f.req('/mcp', { raw: '['.repeat(42) + '0' + ']'.repeat(42) })).value.error, 'json_depth_exceeded');
  assert.equal((await f.req('/mcp', { raw: Buffer.from([123,34,120,34,58,34,255,34,125]) })).value.error, 'invalid_utf8');
  assert.equal((await f.req('/mcp', { raw: JSON.stringify({ data: 'x'.repeat(524288) }) })).status, 413);
  const external = registration(); external.tools[0].inputSchema.properties.value = { $ref: 'https://attacker.test/schema' };
  assert.equal((await f.req('/v1/devices/register', { token: 'device', body: external })).value.error, 'external_schema_reference');
  const tool = (await names(f)).find(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:edit');
  const invalid = await f.rpc('tools/call', { name: tool.name, arguments: { routeID: route.routeID, requestID: randomUUID(), arguments: { text: 'x', shell: 'rm' } } });
  assert.equal(invalid.value.result.isError, true); assert.equal(f.broker.requests.size, 0);
});

test('exact original numeric argument bytes survive the MCP adapter', async t => {
  const f = await fixture(t); const route = await f.register();
  const tool = (await names(f)).find(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:read');
  const id = randomUUID();
  const raw = `{"jsonrpc":"2.0","id":"numeric","method":"tools/call","params":{"name":${JSON.stringify(tool.name)},"arguments":{"routeID":${JSON.stringify(route.routeID)},"requestID":${JSON.stringify(id)},"arguments":{"value":9007199254740993}}}}`;
  const pending = f.req('/mcp', { raw, headers: { 'MCP-Protocol-Version': '2025-11-25' } });
  const poll = await f.req('/v1/devices/poll', { token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id } });
  assert.equal(poll.value.commands[0].argumentsJSON, '{"value":9007199254740993}');
  await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, poll.value.commands[0]) });
  assert.equal((await pending).value.result.isError, false);
});

test('schema internal references retain native scope inside wrapper', async t => {
  const f = await fixture(t); const payload = registration();
  payload.tools[0].inputSchema = { type: 'object', $defs: { value: { type: 'string' } }, properties: { value: { $ref: '#/$defs/value' } }, required: ['value'], additionalProperties: false };
  const route = await f.register(payload); const call = await nativeCall(f, route, { args: { value: 'kept' } });
  await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command) });
  assert.equal((await call.pending).value.result.isError, false);
});

test('rate limits are bounded and production verifier cannot use HTTP or missing credentials', async t => {
  const f = await fixture(t, { http: { requestsPerMinute: 2 } });
  assert.equal((await f.rpc('tools/list')).status, 200); assert.equal((await f.rpc('tools/list')).status, 200);
  const limited = await f.rpc('tools/list'); assert.equal(limited.status, 429); assert.equal(limited.headers['retry-after'], '60');
  assert.throws(() => createIntrospectionVerifier({ issuer: 'http://accounts.test', resource, introspectionURL: 'http://accounts.test/token', clientID: 'a', clientSecret: 'b' }));
  assert.throws(() => createIntrospectionVerifier({ issuer, resource, introspectionURL: issuer + '/introspect', clientID: 'a' }));
});

test('durable reservation survives restart and records interrupted writes without payloads', t => {
  const directory = mkdtempSync(join(tmpdir(), 'hanlin-ledger-test-')); t.after(() => rmSync(directory, { recursive: true, force: true }));
  const principal = validatePrincipal(claims(), { issuer, resource }); const requestID = randomUUID();
  let ledger = new RequestLedger(directory); const key = ledger.identity(principal, requestID), fingerprint = ledger.hash(['PRIVATE', 'arguments']);
  ledger.reserve(key, fingerprint, true); ledger.mark(key, 'uncertain', 'delivered'); ledger.close();
  ledger = new RequestLedger(directory);
  assert.equal(ledger.get(key).effect, 'uncertain'); assert.equal(ledger.get(key).status, 'interrupted');
  assert.throws(() => ledger.reserve(key, fingerprint, true), { code: 'duplicate_request' });
  assert.throws(() => ledger.reserve(key, ledger.hash('changed'), true), { code: 'idempotency_conflict' });
  ledger.close();
  for (const file of readdirSync(directory)) assert.equal(readFileSync(join(directory, file)).includes(Buffer.from('PRIVATE')), false, file);
});

test('raw argument extraction rejects escaped duplicate names and retains nested JSON exactly', () => {
  assert.throws(() => parseWireJSON('{"a":1,"\\u0061":2}'), { code: 'duplicate_json_key' });
  assert.equal(parseWireJSON('{"params":{"arguments":{"arguments": { "a": [true, null, "x\\\"y"] }}}}').argumentJSON, '{ "a": [true, null, "x\\\"y"] }');
});

test('UUID casing interoperates with Foundation and two live scenes require the chosen route', async t => {
  const f = await fixture(t); const first = await f.register(); const second = await f.register();
  const routes = await f.rpc('tools/call', { name: 'hanlin_list_routes', arguments: {} });
  assert.equal(routes.value.result.structuredContent.routes.length, 2);
  const tool = (await names(f)).find(x => x._meta?.['com.hanlin/logicalToolID'] === 'documents:read');
  const requestID = randomUUID();
  const pending = f.rpc('tools/call', { name: tool.name, arguments: { routeID: second.routeID.toUpperCase(), requestID: requestID.toUpperCase(), arguments: {} } });
  const poll = await f.req('/v1/devices/poll', { token: 'device', body: { routeID: second.routeID.toUpperCase(), sessionID: second.payload.session.id.toUpperCase() } });
  assert.equal(poll.value.commands[0].routeID, second.routeID);
  assert.equal(poll.value.commands[0].requestID, requestID);
  assert.equal(f.broker.routes.get(first.routeID).queue.length, 0);
  const body = nativeResult(second, poll.value.commands[0]); body.routeID = body.routeID.toUpperCase(); body.sessionID = body.sessionID.toUpperCase(); body.requestID = body.requestID.toUpperCase();
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body })).status, 200);
  assert.equal((await pending).value.result.isError, false);
  const revoke = await f.req('/v1/devices/revoke', { token: 'device', body: { routeID: second.routeID.toUpperCase(), sessionID: second.payload.session.id.toUpperCase() } });
  assert.equal(revoke.status, 200); assert.equal(f.broker.routes.size, 1);
});

test('native uncertain outcome cannot be rendered as successful or replayed', async t => {
  const f = await fixture(t); const route = await f.register();
  const call = await nativeCall(f, route, { write: true, args: { text: 'edit' } });
  const body = nativeResult(route, call.command, 'uncertain', 'Incorrect success label'); body.result.isError = false;
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body })).status, 200);
  const response = await call.pending;
  assert.equal(response.value.result.isError, true); assert.equal(response.text.includes('Incorrect success label'), false);
  assert.match(response.value.result.content[0].text, /uncertain/u);
});

test('exclusive ledger admission prevents a second process from rewriting active delivery', t => {
  const directory = mkdtempSync(join(tmpdir(), 'hanlin-ledger-owner-')); t.after(() => rmSync(directory, { recursive: true, force: true }));
  const ledger = new RequestLedger(directory);
  try {
    ledger.reserve('key', 'fingerprint', true); ledger.mark('key', 'uncertain', 'delivered');
    assert.throws(() => new RequestLedger(directory), /locked/u);
    assert.equal(ledger.get('key').status, 'delivered');
  } finally { ledger.close(); }
});

test('native transport-only failure is sanitized, does not invent a receipt, and can reconcile later', async t => {
  const f = await fixture(t); const route = await f.register();
  for (const write of [false, true]) {
    const call = await nativeCall(f, route, { write, args: write ? { text: 'edit' } : {} });
    const body = {
      routeID: route.routeID, sessionID: route.payload.session.id, requestID: call.requestID,
      result: { effectState: 'uncertain', isError: true,
        content: [{ type: 'text', text: 'PRIVATE DIAGNOSTIC MUST NOT LEAVE THE DEVICE' }],
        structuredContent: { bridgeError: 'deliveryUnconfirmed', untrusted: 'PRIVATE BODY' },
        reconciliationReference: call.requestID }
    };
    const submitted = await f.req('/v1/devices/result', { token: 'device', body });
    assert.equal(submitted.status, 200, submitted.text);
    const response = await call.pending;
    assert.equal(response.value.result.isError, true);
    assert.equal(response.text.includes('PRIVATE'), false);
    assert.equal(response.value.result.structuredContent.originalReceipt, undefined);
    const principal = validatePrincipal(claims(), { issuer, resource });
    const pendingReceipt = f.broker.receipt(principal, call.requestID);
    assert.equal(pendingReceipt.effectState, write ? 'uncertain' : 'confirmedNoEffect');
    assert.equal(pendingReceipt.status, 'native_delivery_unconfirmed');
    assert.equal((await f.req('/v1/devices/result', { token: 'device', body })).status, 409);
    const later = await f.req('/v1/devices/result', { token: 'device',
      body: nativeResult(route, call.command, write ? 'confirmedCommitted' : 'confirmedNoEffect', 'late private content') });
    assert.equal(later.status, 200, later.text);
    assert.equal(f.broker.receipt(principal, call.requestID).status, 'completed');
    assert.equal(response.text.includes('late private content'), false);
  }
});

test('receiptless success and unmarked native failure remain rejected', async t => {
  const f = await fixture(t); const route = await f.register();
  const call = await nativeCall(f, route);
  const body = nativeResult(route, call.command);
  delete body.result.structuredContent;
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body })).status, 409);
  body.result.isError = true;
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body })).status, 409);
  assert.equal((await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, call.command) })).status, 200);
  await call.pending;
});

async function queuedCall(f, route, { write = true, args = { text: 'authorized before revocation' }, signal } = {}) {
  const tool = (await names(f)).find(item =>
    item._meta?.['com.hanlin/logicalToolID'] === (write ? 'documents:edit' : 'documents:read'));
  const requestID = randomUUID();
  let reserved;
  const reservation = new Promise(resolve => { reserved = resolve; });
  const originalAudit = f.broker.audit;
  f.broker.audit = event => {
    originalAudit(event);
    if (event.event === 'invocation_reserved') reserved();
  };
  const pending = f.rpc('tools/call', {
    name: tool.name, arguments: { routeID: route.routeID, requestID, arguments: args }
  }, { signal });
  pending.catch(() => {});
  await reservation;
  f.broker.audit = originalAudit;
  return { pending, requestID, tool, args };
}

for (const [label, replacement, error] of [
  ['revoked originating client', { active: false }, 'invalid_token'],
  ['originating client without write scope', claims({ scope: SCOPES.read }), 'insufficient_scope'],
  ['originating client without read scope', claims({ scope: SCOPES.write }), 'insufficient_scope'],
  ...['sub', 'tenant_id', 'account_id', 'client_id'].map(key => ['originating client with changed ' + key, claims({ [key]: 'changed' }), 'invalid_token'])
]) {
  test(label + ' cannot dispatch an already queued write', { timeout: 5000 }, async t => {
    const f = await fixture(t);
    const route = await f.register();
    const call = await queuedCall(f, route);
    f.tokens.set('client', replacement);

    const poll = await f.req('/v1/devices/poll', {
      token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
    });
    assert.equal(poll.status, 200, poll.text);
    assert.deepEqual(poll.value.commands, [], 'No native command may cross the revoked grant');
    const response = await call.pending;
    assert.equal(response.value.result.isError, true);
    assert.equal(response.value.result.structuredContent.error, error);
    f.tokens.set('renewed-client', claims());
    const receipt = await f.rpc('tools/call', {
      name: 'hanlin_get_receipt', arguments: { requestID: call.requestID }
    }, { token: 'renewed-client' });
    assert.equal(receipt.value.result.structuredContent.effectState, 'notDispatched');
    const replay = await f.rpc('tools/call', {
      name: call.tool.name,
      arguments: { routeID: route.routeID, requestID: call.requestID, arguments: call.args }
    }, { token: 'renewed-client' });
    assert.equal(replay.value.result.structuredContent.error, 'duplicate_request');
  });
}

function holdIntrospection(f, expectedToken = 'client', occurrence = 1) {
  let release, entered;
  const held = new Promise(resolve => { release = resolve; });
  const started = new Promise(resolve => { entered = resolve; });
  f.authority.beforeReply = async token => {
    if (token !== expectedToken || --occurrence > 0) return;
    f.authority.beforeReply = undefined;
    entered();
    await held;
  };
  return { started, release };
}

test('queued command authorization keeps one poll owner and delivers exactly once', { timeout: 5000 }, async t => {
  const f = await fixture(t), route = await f.register();
  const call = await queuedCall(f, route);
  const gate = holdIntrospection(f);
  const body = { routeID: route.routeID, sessionID: route.payload.session.id };
  const first = f.req('/v1/devices/poll', { token: 'device', body });
  try {
    await gate.started;
    const concurrent = await f.req('/v1/devices/poll', { token: 'device', body });
    assert.equal(concurrent.status, 409);
    assert.equal(concurrent.value.error, 'poll_already_active');
  } finally { gate.release(); }
  const delivered = await first;
  assert.equal(delivered.status, 200, delivered.text);
  assert.equal(delivered.value.commands.length, 1);
  assert.equal(delivered.value.commands[0].requestID, call.requestID);
  const empty = await f.req('/v1/devices/poll', { token: 'device', body });
  assert.deepEqual(empty.value.commands, []);
  await f.req('/v1/devices/result', {
    token: 'device', body: nativeResult(route, delivered.value.commands[0], 'confirmedCommitted')
  });
  assert.equal((await call.pending).value.result.isError, false);
});

test('route revocation and reconnect during queued authorization cannot revive an old command', { timeout: 5000 }, async t => {
  const f = await fixture(t), route = await f.register();
  const call = await queuedCall(f, route), gate = holdIntrospection(f);
  const first = f.req('/v1/devices/poll', {
    token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
  });
  let successor;
  try {
    await gate.started;
    assert.equal((await f.req('/v1/devices/revoke', {
      token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
    })).status, 200);
    const payload = structuredClone(route.payload);
    payload.session.id = randomUUID();
    payload.session.context.generation = randomUUID();
    successor = await f.register(payload);
  } finally { gate.release(); }
  const oldPoll = await first;
  assert.equal(oldPoll.status, 409, oldPoll.text);
  const response = await call.pending;
  assert.equal(response.value.result.structuredContent.effectState, 'notDispatched');
  const newPoll = await f.req('/v1/devices/poll', {
    token: 'device', body: { routeID: successor.routeID, sessionID: successor.payload.session.id }
  });
  assert.deepEqual(newPoll.value.commands, []);
});

test('queued authorization rechecks the native deadline after the issuer await', { timeout: 5000 }, async t => {
  let now = Date.now();
  const f = await fixture(t, { broker: { clock: () => now, callMs: 10000 } });
  const route = await f.register(), call = await queuedCall(f, route);
  const gate = holdIntrospection(f);
  const poll = f.req('/v1/devices/poll', {
    token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
  });
  try { await gate.started; now += 10001; }
  finally { gate.release(); }
  const response = await poll;
  assert.equal(response.status, 200, response.text);
  assert.deepEqual(response.value.commands, []);
  const result = await call.pending;
  assert.equal(result.value.result.structuredContent.error, 'deadline_exceeded');
  assert.equal(result.value.result.structuredContent.effectState, 'notDispatched');
});

test('cancelled originating HTTP request cannot dispatch after its authorization resumes', { timeout: 5000 }, async t => {
  const f = await fixture(t), route = await f.register();
  const controller = new AbortController();
  const call = await queuedCall(f, route, { signal: controller.signal });
  const gate = holdIntrospection(f);
  const poll = f.req('/v1/devices/poll', {
    token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
  });
  let cancellationObserved;
  const cancelled = new Promise(resolve => { cancellationObserved = resolve; });
  const originalFinish = f.broker.finish.bind(f.broker);
  f.broker.finish = (record, reason) => {
    originalFinish(record, reason);
    if (record.requestID === call.requestID && reason === 'cancelled') cancellationObserved();
  };
  try {
    await gate.started;
    controller.abort();
    await assert.rejects(call.pending, { name: 'AbortError' });
    await cancelled;
  } finally { gate.release(); }
  const response = await poll;
  assert.equal(response.status, 200, response.text);
  assert.deepEqual(response.value.commands, []);
  const receipt = await f.rpc('tools/call', {
    name: 'hanlin_get_receipt', arguments: { requestID: call.requestID }
  });
  assert.equal(receipt.value.result.structuredContent.effectState, 'notDispatched');
  assert.equal(receipt.value.result.structuredContent.status, 'cancelled');
});

test('aborted device poll preserves the authorized queued command for one later delivery', { timeout: 5000 }, async t => {
  const f = await fixture(t), route = await f.register();
  const call = await queuedCall(f, route), gate = holdIntrospection(f);
  const controller = new AbortController();
  const body = { routeID: route.routeID, sessionID: route.payload.session.id };
  let pollFinished, abortObserved;
  const finished = new Promise(resolve => { pollFinished = resolve; });
  const abortedOnServer = new Promise(resolve => { abortObserved = resolve; });
  const originalPoll = f.broker.poll.bind(f.broker);
  f.broker.poll = async (...args) => {
    args[2].addEventListener('abort', abortObserved, { once: true });
    try { return await originalPoll(...args); }
    finally { pollFinished(); }
  };
  const aborted = f.req('/v1/devices/poll', { token: 'device', body, signal: controller.signal });
  try {
    await gate.started;
    controller.abort();
    await assert.rejects(aborted, { name: 'AbortError' });
    await abortedOnServer;
  } finally { gate.release(); }
  await finished;
  const next = await f.req('/v1/devices/poll', { token: 'device', body });
  assert.equal(next.status, 200, next.text);
  assert.equal(next.value.commands.length, 1);
  assert.equal(next.value.commands[0].requestID, call.requestID);
  await f.req('/v1/devices/result', {
    token: 'device', body: nativeResult(route, next.value.commands[0], 'confirmedCommitted')
  });
  assert.equal((await call.pending).value.result.isError, false);
  assert.deepEqual((await f.req('/v1/devices/poll', { token: 'device', body })).value.commands, []);
});

test('route revocation during final device authorization suppresses prepared commands', { timeout: 5000 }, async t => {
  const f = await fixture(t), route = await f.register();
  const call = await queuedCall(f, route);
  const gate = holdIntrospection(f, 'device', 2);
  const poll = f.req('/v1/devices/poll', {
    token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
  });
  try {
    await gate.started;
    assert.equal((await f.req('/v1/devices/revoke', {
      token: 'device', body: { routeID: route.routeID, sessionID: route.payload.session.id }
    })).status, 200);
  } finally { gate.release(); }
  const response = await poll;
  assert.equal(response.status, 409, response.text);
  assert.equal(response.value.error, 'device_offline');
  const result = await call.pending;
  assert.equal(result.value.result.structuredContent.effectState, 'notDispatched');
});

test('large authorized catalogs paginate across wire versions and reject stale or foreign cursors', async t => {
  const f = await fixture(t);
  const template = registration().tools[0];
  const tools = Array.from({ length: 160 }, (_, i) => ({
    ...template, alias: 'document.read' + i, logicalToolID: 'documents:read' + i,
    description: 'x'.repeat(2500), readOnly: i !== 159
  }));
  const route = await f.register(registration({ tools }));
  const first = (await f.rpc('tools/list')).value.result;
  assert.ok(first.nextCursor);
  const second = (await f.modern('tools/list', { cursor: first.nextCursor })).value.result;
  assert.equal(second.nextCursor, undefined);
  const listed = [...first.tools, ...second.tools];
  assert.equal(listed.length, tools.length + 2);
  assert.equal(new Set(listed.map(tool => tool.name)).size, listed.length);
  assert.equal(listed.at(-1)._meta['com.hanlin/logicalToolID'], 'documents:read159');
  const requestID = randomUUID();
  const pending = f.rpc('tools/call', { name: listed.at(-1).name, arguments: {
    routeID: route.routeID, requestID, arguments: {}, expectedRevision: 'revision-1'
  } });
  const poll = await f.req('/v1/devices/poll', { token: 'device', body: {
    routeID: route.routeID, sessionID: route.payload.session.id
  } });
  assert.equal(poll.value.commands.length, 1);
  const [command] = poll.value.commands;
  assert.equal(command.requestID, requestID);
  await f.req('/v1/devices/result', { token: 'device', body: nativeResult(route, command, 'confirmedCommitted') });
  assert.equal((await pending).value.result.isError, false);
  for (const token of ['read', 'other']) {
    const denied = await f.rpc('tools/list', { cursor: first.nextCursor }, { token });
    assert.equal(denied.value.error.code, -32602);
  }
  await f.register(registration());
  const changed = await f.rpc('tools/list', { cursor: first.nextCursor });
  assert.equal(changed.value.error.code, -32602);
});

test('registration over 512 KiB is atomic and bound to the original device and ordered offset', async t => {
  const f = await fixture(t);
  const tools = Array.from({ length: 240 }, (_, i) => ({
    ...registration().tools[0], alias: 'book.' + i, logicalToolID: 'reader:' + i, description: 'x'.repeat(3000)
  }));
  assert.ok(Buffer.byteLength(JSON.stringify(tools)) > 524288);
  const route = await f.register(registration({ catalogSize: tools.length, tools: [] }));
  const body = { routeID: route.routeID, sessionID: route.payload.session.id };
  const post = (offset, page, token = 'device') =>
    f.req('/v1/devices/catalog', { token, body: { ...body, offset, tools: page } });
  assert.equal((await post(0, tools.slice(0, 120), 'wrong-device')).status, 404);
  const device = f.tokens.get('device');
  for (const changed of [{ client_id: 'replacement' }, { account_id: 'replacement' }, { tenant_id: 'replacement' }]) {
    f.tokens.set('device', { ...device, ...changed });
    assert.equal((await post(0, [tools[0]])).status, 404);
  }
  f.tokens.set('device', { ...device, active: false });
  assert.equal((await post(0, [tools[0]])).status, 401);
  f.tokens.set('device', device);
  assert.deepEqual((await post(0, tools.slice(0, 120))).value, { accepted: true, offset: 120, complete: false });
  assert.equal((await names(f)).length, 2);
  assert.equal((await post(0, [tools[0]])).status, 409);
  assert.equal((await post(120, [tools[120], tools[0]])).status, 400);
  assert.deepEqual((await post(120, tools.slice(120))).value, { accepted: true, offset: 240, complete: true });
  assert.equal((await post(240, [tools[0]])).status, 409);
  assert.ok((await names(f)).length > 2);
  const partial = await f.register(registration({ catalogSize: 2, tools: [] }));
  const abandoned = { routeID: partial.routeID, sessionID: partial.payload.session.id };
  assert.equal((await f.req('/v1/devices/revoke', { token: 'device', body: abandoned })).status, 200);
  assert.equal((await f.req('/v1/devices/catalog', { token: 'device',
    body: { ...abandoned, offset: 0, tools: tools.slice(0, 2) } })).status, 409);
});

test('route discovery pages a single large scene and multiple apps across heartbeats', async t => {
  const f = await fixture(t);
  const tools = Array.from({ length: 660 }, (_, i) => ({
    ...registration().tools[0], alias: 'read.' + i, logicalToolID: 'מסמך'.repeat(55) + i
  }));
  const route = await f.register(registration({ tools }));
  const other = registration({ appName: 'Pinkha', tools: [] });
  other.session.context.namespace.app = 'pinkha';
  f.tokens.set('pinkha', claims({ client_id: 'native-pinkha', scope: SCOPES.device, device_id: 'ipad-a', app_id: 'pinkha' }));
  const second = await f.req('/v1/devices/register', { token: 'pinkha', body: other });
  assert.equal(second.status, 200);
  const list = (cursor, token = 'client') =>
    f.modern('tools/call', { name: 'hanlin_list_routes', arguments: { cursor } }, { token });
  let page = await list();
  assert.ok(Buffer.byteLength(page.text) < 524288);
  const first = page.value.result.structuredContent;
  assert.ok(first.nextCursor);
  const received = [...first.routes];
  const body = { routeID: route.routeID, sessionID: route.payload.session.id };
  const heartbeat = await f.req('/v1/devices/heartbeat', { token: 'device', body: {
    ...body, capabilityRevision: route.payload.capabilityRevision
  } });
  assert.equal(heartbeat.status, 200);
  let cursor = first.nextCursor;
  while (cursor) {
    page = await list(cursor);
    assert.ok(Buffer.byteLength(page.text) < 524288);
    const result = page.value.result.structuredContent;
    received.push(...result.routes);
    cursor = result.nextCursor;
  }
  assert.equal(received.at(-1).routeID, second.value.routeID);
  assert.deepEqual(received.at(-1).tools, []);
  assert.deepEqual(received.filter(r => r.routeID === route.routeID).flatMap(r => r.tools.map(x => x.alias)),
    tools.map(x => x.alias));
  for (const token of ['read', 'other']) {
    assert.equal((await list(first.nextCursor, token)).value.result.structuredContent.error, 'invalid_route_cursor');
  }
  await f.req('/v1/devices/revoke', { token: 'device', body });
  assert.equal((await list(first.nextCursor)).value.result.structuredContent.error, 'invalid_route_cursor');
});

test('one account can use available scenes beyond eight while respecting shared capacity', async t => {
  const f = await fixture(t, { broker: { maxRoutes: 9 } });
  for (let i = 0; i < 9; i++) await f.register();
  const result = await f.rpc('tools/call', { name: 'hanlin_list_routes', arguments: {} });
  assert.equal(result.value.result.structuredContent.routes.length, 9);
  const overflow = await f.req('/v1/devices/register', { token: 'device', body: registration() });
  assert.equal(overflow.status, 429);
  assert.equal(overflow.value.error, 'route_capacity');
});

test('product aliases, prefixed aggregate, exact host grants and stale calls', async t => {
  const device = registration();
  const context = device.session.context;
  const grant = { service: 'notebook', app_id: 'approved.bundle', device_id: device.deviceID,
    namespace: context.namespace, scene_id: context.sceneID, generation: context.generation };
  const verify = async () => validatePrincipal(claims({ host_grants: [grant] }), { issuer, resource });
  const f = await fixture(t, { http: { productVerifiers: { notebook: { issuer, verify } } } });
  for (const alias of ['/machberet', '/notebook', '/mcp/notebook']) {
    const meta = await f.req('/.well-known/oauth-protected-resource' + alias, { method: 'GET' });
    assert.equal(meta.value.resource, publicURL + '/machberet');
    assert.match((await f.req(alias, { token: null })).headers['www-authenticate'], /machberet/);
  }
  assert.equal((await f.rpc('tools/list')).status, 401);
  Object.assign(f.tokens.get('device'), { app_id: grant.app_id, host_grants: [grant] });
  Object.assign(f.tokens.get('client'), { host_grants: [grant] });
  const wrong = structuredClone(device);
  wrong.session.context.namespace.workspace = 'other';
  assert.equal((await f.req('/v1/devices/register', { token: 'device', body: wrong })).status, 403);
  const route = await f.register(device);
  const rpc = (path, method, params) => f.req(path, {
    body: { jsonrpc: '2.0', id: randomUUID(), method, params },
    headers: { 'MCP-Protocol-Version': '2025-11-25' }
  });
  for (const alias of ['/machberet', '/notebook', '/mcp/notebook']) {
    const list = await rpc(alias, 'tools/list', {});
    assert.deepEqual(list.value.result.tools.slice(2).map(t => t.name), ['document.read', 'document.edit']);
  }
  assert.deepEqual((await names(f)).slice(2).map(t => t.name), ['machberet__document.read', 'machberet__document.edit']);
  f.tokens.get('client').host_grants = [{ ...grant, generation: randomUUID() }];
  assert.equal((await names(f)).length, 2);
  const stale = await rpc('/mcp', 'tools/call', { name: 'machberet__document.read',
    arguments: { routeID: route.routeID, requestID: randomUUID(), arguments: {} } });
  assert.equal(stale.value.result.isError, true);
  assert.equal(stale.value.result.content[0].text, 'not available');
});

test('two devices with different effects under one alias have distinct names', async t => {
  const first = registration(), second = registration();
  second.tools[0].readOnly = false;
  const f = await fixture(t);
  const grants = [first, second].map(({ session: { context } }) => ({
    service: 'notebook', app_id: 'notebook', device_id: first.deviceID,
    namespace: context.namespace, scene_id: context.sceneID, generation: context.generation
  }));
  f.tokens.get('client').host_grants = grants;
  for (const [i, device] of [first, second].entries()) {
    f.tokens.get('device').host_grants = [grants[i]];
    await f.register(device);
  }
  const tools = (await names(f)).slice(2);
  assert.equal(tools.length, 3);
  assert.equal(new Set(tools.map(tool => tool.name)).size, 3);
  assert.equal(tools.filter(tool => tool.name.startsWith('machberet__document.read__')).length, 2);
});

test('device enrollment is read live at each grant check, including after revocation', async () => {
  let enabled = true;
  const verify = createIntrospectionVerifier({
    issuer, resource, introspectionURL: issuer + '/introspect',
    clientID: 'fixture', clientSecret: randomUUID(),
    fetchImpl: async (_url, params) => {
      assert.equal(params.cache, 'no-store');
      assert.equal(params.headers['cache-control'], 'no-cache, no-store');
      return Response.json(enabled ? claims() : { active: false });
    }
  });
  const access = randomUUID();
  assert.equal((await verify(access)).subject, 'user-a');
  enabled = false;
  await assert.rejects(verify(access), { code: 'invalid_token' });
});
