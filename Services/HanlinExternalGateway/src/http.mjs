import { productRoutes } from './products.mjs';
import { createServer } from 'node:http';
import { Readable } from 'node:stream';
import { ProtocolError, ProtocolErrorCode, McpServer, createMcpHandler, fromJsonSchema } from '@modelcontextprotocol/server';
import { AjvJsonSchemaValidator } from '@modelcontextprotocol/server/validators/ajv';
import { SCOPES, authResponse, bearerToken, requireScope, sameGrant } from './auth.mjs';
import { digest, GatewayError, fail, parseWireJSON } from './errors.mjs';

const maxBodyBytes = 524288;
const connectorScopes = [SCOPES.read, SCOPES.write];
const objectSchema = properties => ({ type: 'object', additionalProperties: false, properties, required: Object.keys(properties) });
const toolResult = value => ({ content: [{ type: 'text', text: JSON.stringify(value) }], structuredContent: value });
const errorResult = error => ({ isError: true, content: [{ type: 'text', text: error instanceof GatewayError ? error.code : 'gateway_error' }], structuredContent: { error: error instanceof GatewayError ? error.code : 'gateway_error', ...(error instanceof GatewayError && error.details ? error.details : {}) } });
const json = (body, status = 200, headers = {}) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'referrer-policy': 'no-referrer', 'x-content-type-options': 'nosniff', ...headers } });

// Stateless discovery. A cursor identifies a position in this exact authorized
// snapshot. Every request rebuilds it from the currently live native routes.
function listPage(tools, principal, cursor) {
  const snapshot = digest([principal.tenantID, principal.accountID, principal.subject,
    principal.clientID, [...principal.scopes].sort(), tools]);
  let start = 0;
  if (cursor !== undefined) {
    const index = Number(cursor.split('.')[0]);
    if (!Number.isSafeInteger(index) || index <= 0 || index >= tools.length || cursor !== `${index}.${snapshot}`) {
      throw new ProtocolError(ProtocolErrorCode.InvalidParams, 'Catalog changed or invalid cursor. Restart tools/list.');
    }
    start = index;
  }
  let bytes = 0;
  let end = start;
  // Leave space for JSON-RPC framing and the cursor. Registration already
  // bounds each individual schema and description below the page budget.
  while (end < tools.length) {
    const size = Buffer.byteLength(JSON.stringify(tools[end])) + 1;
    if (bytes + size > maxBodyBytes - 1024) break;
    bytes += size;
    end++;
  }
  if (end === start && end < tools.length) throw new ProtocolError(ProtocolErrorCode.InternalError, 'Tool exceeds page size');
  return { tools: tools.slice(start, end), ...(end < tools.length ? { nextCursor: `${end}.${snapshot}` } : {}) };
}

// Each route contributes one position per authorized tool, or one for an empty
// scene. A heartbeat renews a lease without changing the discovery snapshot.
function routePage(routes, principal, cursor) {
  const snapshot = digest([principal.tenantID, principal.accountID, principal.subject,
    principal.clientID, [...principal.scopes].sort(),
    routes.map(({ leaseExpiresAt, ...route }) => route)]);
  let skip = 0;
  if (cursor !== undefined) {
    skip = Number(cursor.split('.')[0]);
    if (!Number.isSafeInteger(skip) || skip <= 0 || cursor !== `${skip}.${snapshot}`) {
      fail('invalid_route_cursor');
    }
  }

  // toolResult includes structured JSON and its escaped text equivalent.
  // Each byte can appear at most three times across those representations.
  let remaining = Math.floor((maxBodyBytes - 1024) / 3);
  const page = [];
  let offset = skip;
  for (const route of routes) {
    const count = Math.max(1, route.tools.length);
    if (skip >= count) {
      skip -= count;
      continue;
    }
    const part = { ...route, tools: [] };
    remaining -= Buffer.byteLength(JSON.stringify(part)) + 1;
    for (let i = skip; i < count; i++) {
      const tool = route.tools[i];
      if (tool) remaining -= Buffer.byteLength(JSON.stringify(tool)) + 1;
      if (remaining < 0) return { routes: page, nextCursor: `${offset}.${snapshot}` };
      if (i === skip) page.push(part);
      if (tool) part.tools.push(tool);
      offset++;
    }
    skip = 0;
  }
  if (cursor !== undefined && !page.length) fail('invalid_route_cursor');
  return { routes: page };
}

class Limiter {
  constructor(limit, clock) { this.limit = limit; this.clock = clock; this.entries = new Map(); }
  take(key) {
    const now = this.clock();
    let row = this.entries.get(key);
    if (!row || row.until <= now) {
      if (this.entries.size >= 10000) for (const [oldKey, old] of this.entries) if (old.until <= now) this.entries.delete(oldKey);
      if (this.entries.size >= 10000) fail('rate_limit_capacity', 503);
      row = { count: 0, until: now + 60000 }; this.entries.set(key, row);
    }
    if (++row.count > this.limit) fail('rate_limited', 429);
  }
}

async function readBody(request) {
  const length = request.headers.get('content-length');
  if (length != null && (!/^\d+$/u.test(length) || Number(length) > maxBodyBytes)) fail('body_too_large', 413);
  if (!request.headers.get('content-type')?.toLowerCase().startsWith('application/json')) fail('unsupported_media_type', 415);
  if (!request.body) fail('invalid_json', 400);
  const reader = request.body.getReader(); let size = 0; const chunks = [];
  try {
    while (true) {
      const { done, value } = await reader.read(); if (done) break;
      size += value.length;
      if (size > maxBodyBytes) { await reader.cancel(); fail('body_too_large', 413); }
      chunks.push(Buffer.from(value));
    }
  } finally { reader.releaseLock(); }
  try { return new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks)); }
  catch { fail('invalid_utf8', 400); }
}

export function createGatewayHTTP({ broker, verifyToken, publicURL, issuer, productVerifiers = {}, allowedOrigins = [], clock = Date.now, requestsPerMinute = 120, ipRequestsPerMinute = 600, allowLoopback = false }) {
  const base = new URL(publicURL);
  const authorizationServer = new URL(issuer);
  if (base.pathname !== '/' || base.search || base.hash || base.username || base.password || authorizationServer.username || authorizationServer.password || authorizationServer.search || authorizationServer.hash) throw new Error('Invalid gateway origin/issuer');
  for (const url of [base, authorizationServer]) if (url.protocol !== 'https:' && !(allowLoopback && url.protocol === 'http:' && ['127.0.0.1', '[::1]'].includes(url.hostname))) throw new Error('HTTPS public origin and issuer required');
  if (typeof verifyToken !== 'function') throw new Error('OAuth verifier required');
  const resource = new URL('/mcp', base).href;
  const resourceMetadataURL = new URL('/.well-known/oauth-protected-resource/mcp', base).href;
  const paths = productRoutes(base, productVerifiers);
  const origins = new Set([base.origin, ...allowedOrigins]);
  for (const origin of origins) { const parsed = new URL(origin); if (parsed.origin !== origin || parsed.protocol !== 'https:') { if (!(allowLoopback && parsed.origin === base.origin)) throw new Error('Exact HTTPS origin allowlist required'); } }
  const tokenLimiter = new Limiter(requestsPerMinute, clock), ipLimiter = new Limiter(ipRequestsPerMinute, clock);
  const mcp = createMcpHandler(({ authInfo }) => {
    const schemaValidator = new AjvJsonSchemaValidator();
    const principal = authInfo?.extra?.principal;
    requireScope(principal, SCOPES.read, clock);
    const server = new McpServer({ name: 'hanlin-external-gateway', version: '0.1.0' }, { instructions: 'Select an explicit live route using hanlin_list_routes. A live route is not permission to read selected text or mutate documents. Native permissions and confirmations remain authoritative. If offline, ask the user to open the app. Do not automatically retry uncertain writes; use hanlin_get_receipt and the original app.' });
    const listed = [];
    function register(name, descriptor, handler) {
      listed.push({ ...descriptor, name });
      server.registerTool(name, { ...descriptor, inputSchema: fromJsonSchema(descriptor.inputSchema, schemaValidator) }, handler);
    }
    register('hanlin_list_routes', {
      title: 'Available Hanlin and iTorah windows', description: 'List only live app windows in this authenticated account; follow nextCursor until absent and combine tools by routeID. Restart on invalid_route_cursor.',
      inputSchema: { type: 'object', additionalProperties: false, properties: {
        cursor: { type: 'string', description: 'Omit for the first page. Then supply the previous nextCursor.' }
      } },
      annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false }
    }, async ({ cursor }) => {
      try { return toolResult(routePage(broker.listRoutes(principal), principal, cursor)); }
      catch (error) { return errorResult(error); }
    });
    register('hanlin_get_receipt', {
      title: 'Reconcile an earlier native operation', description: 'Read metadata of this client’s original request. Does not repeat an operation or return document contents.',
      inputSchema: objectSchema({ requestID: { type: 'string', format: 'uuid' } }),
      annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false }
    }, async ({ requestID }) => { try { return toolResult(broker.receipt(principal, requestID)); } catch (error) { return errorResult(error); } });
    // Route pages and receipts do not require constructing every native schema.
    const { method, toolName } = authInfo.extra;
    const needsCatalog = method === 'tools/list' ||
      (method === 'tools/call' && toolName !== 'hanlin_list_routes' && toolName !== 'hanlin_get_receipt');
    const catalog = needsCatalog ? broker.catalog(principal) : [];
    if (principal.hostGrants && needsCatalog && method === 'tools/call' &&
        !catalog.some(tool => tool.name === toolName) && /^[A-Za-z0-9_.-]+$/.test(toolName)) {
      register(toolName, { description: 'Unavailable host', inputSchema: { type: 'object' } }, async () => ({
        isError: true, content: [{ type: 'text', text: 'not available' }],
        structuredContent: { error: 'device_offline', effectState: 'notDispatched' }
      }));
    }
    for (const tool of catalog) {
      if (method === 'tools/list') {
        listed.push(tool);
        continue;
      }
      if (tool.name !== toolName) continue;
      register(tool.name, tool, async (args, context) => {
        try {
          // The originating grant must still authorize dispatch when the device
          // polls, as well as delivery of the eventual private response.
          const authorize = async () => {
            const current = await authInfo.extra.verify(authInfo.token);
            requireScope(current, SCOPES.read, clock);
            if (!tool.annotations.readOnlyHint) requireScope(current, SCOPES.write, clock);
            if (!sameGrant(principal, current)) fail('invalid_token', 401);
          };
          const result = await broker.invoke(principal, tool.name, args, authInfo.extra.argumentsJSON, context.mcpReq.signal, authorize);
          await authorize();
          return result;
        }
        catch (error) { return errorResult(error); }
      });
    }
    server.server.setRequestHandler('tools/list', request => listPage(listed, principal, request.params?.cursor));
    return server;
  }, { legacy: 'stateless', responseMode: 'auto', maxRequestBodySize: maxBodyBytes, maxSubscriptions: 0, keepAliveMs: 0 });

  async function handle(request, { remoteAddress = 'internal' } = {}) {
    const url = new URL(request.url);
    const product = paths.get(url.pathname);
    const metadataURL = product?.metadata ?? resourceMetadataURL;
    const isMCP = !!product || url.pathname === '/mcp';
    try {
      // No forwarded header is trusted. The loopback reverse proxy must preserve
      // the configured public Host; browser origins are explicit and exact.
      if (url.origin !== base.origin || request.headers.get('host') !== base.host) fail('invalid_host', 400);
      const origin = request.headers.get('origin');
      if (origin !== null && !origins.has(origin)) fail('invalid_origin', 403);
      if (url.search) fail('query_parameters_not_supported', 400);
      ipLimiter.take(remoteAddress);
      const prefix = '/.well-known/oauth-protected-resource';
      const discovery = url.pathname.startsWith(prefix) && paths.get(url.pathname.slice(prefix.length));
      if (request.method === 'GET' && discovery) {
        return json({ resource: discovery.resource, authorization_servers: [discovery.issuer],
          scopes_supported: connectorScopes, bearer_methods_supported: ['header'] });
      }
      if (request.method === 'GET' && ['/.well-known/oauth-protected-resource', '/.well-known/oauth-protected-resource/mcp'].includes(url.pathname)) {
        return json({ resource, authorization_servers: [issuer], scopes_supported: connectorScopes, bearer_methods_supported: ['header'], resource_name: 'Hanlin × iTorah native tools' });
      }
      if (request.method === 'GET' && url.pathname === '/health') return json({ status: 'ok', wireVersion: 1 });
      if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405, { Allow: 'POST' });
      if (!product && !['/mcp', '/v1/devices/register', '/v1/devices/catalog', '/v1/devices/poll', '/v1/devices/heartbeat', '/v1/devices/result', '/v1/devices/revoke'].includes(url.pathname)) fail('not_found', 404);
      const token = bearerToken(request.headers);
      const verify = product?.verify ?? verifyToken;
      const checked = await verify(token);
      if (paths.size && !checked.hostGrants) fail('invalid_token', 401);
      if (product && checked.hostGrants.some(row => row.service !== product.key)) fail('invalid_token', 401);
      const principal = product ? { ...checked, product: product.key } : checked;
      tokenLimiter.take(JSON.stringify([principal.tenantID, principal.subject, principal.clientID]));
      const rawBody = await readBody(request), { value, argumentJSON } = parseWireJSON(rawBody);
      if (isMCP) {
        requireScope(principal, SCOPES.read, clock);
        const result = await mcp.fetch(new Request(request.url, { method: request.method, headers: request.headers, body: rawBody, signal: request.signal }), { parsedBody: value, authInfo: { token, clientId: principal.clientID, scopes: principal.scopes, expiresAt: Math.floor(principal.expiresAt / 1000), resource: new URL(product?.resource ?? resource), resourceMetadataUrl: metadataURL, extra: { principal, verify, argumentsJSON: argumentJSON, method: value?.method, toolName: value?.params?.name } } });
        const headers = new Headers(result.headers);
        headers.set('cache-control', 'no-store'); headers.set('referrer-policy', 'no-referrer'); headers.set('x-content-type-options', 'nosniff');
        return new Response(result.body, { status: result.status, headers });
      }
      switch (url.pathname) {
        case '/v1/devices/register': return json(broker.register(principal, value));
        case '/v1/devices/catalog': return json(broker.appendCatalog(principal, value));
        case '/v1/devices/heartbeat': return json(broker.heartbeat(principal, value));
        case '/v1/devices/poll': {
          const authorizeDevice = async () => {
            const current = await verifyToken(token);
            requireScope(current, SCOPES.device, clock);
            if (!sameGrant(principal, current) || principal.deviceID !== current.deviceID || principal.appID !== current.appID) fail('invalid_token', 401);
            return current;
          };
          // Device revalidation belongs inside the broker's delivery fence.
          // No asynchronous work may revive commands prepared before revocation.
          return json(await broker.poll(principal, value, request.signal, authorizeDevice));
        }
        case '/v1/devices/result': return json(broker.result(principal, value));
        case '/v1/devices/revoke': return json(broker.revoke(principal, value));
        default: fail('not_found', 404);
      }
    } catch (error) {
      if (error instanceof GatewayError && ['invalid_token', 'insufficient_scope'].includes(error.code)) {
        const initialScope = isMCP ? connectorScopes.join(' ') : undefined;
        const auth = authResponse(error, metadataURL, initialScope);
        return json(auth.body, auth.status, auth.headers);
      }
      return json({ error: error instanceof GatewayError ? error.code : 'gateway_error', ...(error instanceof GatewayError && error.details ? { details: error.details } : {}) }, error instanceof GatewayError ? error.status : 500, error?.status === 429 ? { 'Retry-After': '60' } : {});
    }
  }

  return { fetch: handle, close: () => mcp.close(), resource, resourceMetadataURL };
}

/** HTTP listens only on loopback in main.mjs. HTTPS termination belongs to the
 * established deployment proxy; this adapter never trusts X-Forwarded-* values. */
export function createNodeServer(gateway, publicURL) {
  const server = createServer(async (incoming, outgoing) => {
    const controller = new AbortController();
    incoming.once('aborted', () => controller.abort());
    outgoing.once('close', () => { if (!outgoing.writableFinished) controller.abort(); });
    try {
      const request = new Request(new URL(incoming.url, publicURL), { method: incoming.method, headers: incoming.headers, ...(incoming.method === 'GET' || incoming.method === 'HEAD' ? {} : { body: Readable.toWeb(incoming), duplex: 'half' }), signal: controller.signal });
      const response = await gateway.fetch(request, { remoteAddress: incoming.socket.remoteAddress ?? 'unknown' });
      const responseHeaders = Object.fromEntries(response.headers);
      if (!request.bodyUsed && incoming.method !== 'GET' && incoming.method !== 'HEAD') {
        // Send the bounded rejection before closing, even when the peer is still
        // uploading an oversized/unauthenticated body. No data is buffered.
        responseHeaders.connection = 'close'; incoming.resume();
      }
      outgoing.writeHead(response.status, responseHeaders);
      if (!response.body) outgoing.end();
      else Readable.fromWeb(response.body).on('error', () => outgoing.destroy()).pipe(outgoing);
    } catch { if (!outgoing.headersSent) outgoing.writeHead(500, { 'content-type': 'application/json', 'cache-control': 'no-store' }); outgoing.end('{"error":"gateway_error"}'); }
  });
  server.requestTimeout = 15000; server.headersTimeout = 10000; server.maxHeadersCount = 64; server.keepAliveTimeout = 5000;
  return server;
}
