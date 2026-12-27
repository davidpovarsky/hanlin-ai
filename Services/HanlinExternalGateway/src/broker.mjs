import { deviceProduct, permits, products } from './products.mjs';
import { randomUUID } from 'node:crypto';
import { GatewayError, boundedString, canonical, digest, fail, isObject, revision, strictKeys, uuid } from './errors.mjs';
import { SCOPES, requireScope, sameAccount, sameGrant } from './auth.mjs';

const EFFECTS = new Set(['notDispatched', 'confirmedNoEffect', 'confirmedCommitted', 'uncertain']);
const iso = milliseconds => new Date(milliseconds).toISOString();
const descriptorIdentity = tool => canonical([tool.logicalToolID, tool.alias, tool.inputSchema, tool.readOnly, tool.requiresSelection ?? false]);
const baseName = (route, tool, principal) => route.product ?
  (principal.product ? '' : products[route.product] + '__') + tool.alias :
  'hanlin_' + digest([route.session.context.namespace.app, tool.logicalToolID]).slice(0, 24) + '_' + digest(descriptorIdentity(tool)).slice(0, 8);
const responseError = (code, effectState = 'notDispatched') => ({ isError: true, content: [{ type: 'text', text: code }], structuredContent: { error: code, effectState } });

function validateContext(context) {
  strictKeys(context, ['namespace', 'sceneID', 'generation', 'objectReference', 'selectionReferences', 'sourceRevision', 'localeIdentifier'], ['namespace', 'sceneID', 'generation', 'selectionReferences', 'localeIdentifier']);
  strictKeys(context.namespace, ['app', 'account', 'workspace', 'space'], ['app', 'account', 'workspace', 'space']);
  Object.values(context.namespace).forEach(value => boundedString(value));
  uuid(context.sceneID); uuid(context.generation);
  if (context.objectReference != null) boundedString(context.objectReference, 1024);
  if (context.sourceRevision != null) boundedString(context.sourceRevision, 512);
  boundedString(context.localeIdentifier, 64);
  if (!Array.isArray(context.selectionReferences) || context.selectionReferences.length > 64) fail('invalid_selection', 400);
  context.selectionReferences.forEach(value => boundedString(value, 1024));
}

function validateSchema(value, depth = 0) {
  if (depth > 32) fail('invalid_tool_schema', 400);
  if (Array.isArray(value)) return value.forEach(item => validateSchema(item, depth + 1));
  if (!isObject(value)) return;
  for (const [key, item] of Object.entries(value)) {
    if (['$ref', '$dynamicRef'].includes(key) && (typeof item !== 'string' || !item.startsWith('#'))) fail('external_schema_reference', 400);
    validateSchema(item, depth + 1);
  }
}

function validateTools(tools, previous) {
  if (!Array.isArray(tools)) fail('invalid_catalog', 400);
  const aliases = new Set(), identities = new Set();
  for (const tool of tools) {
    strictKeys(tool, ['alias', 'logicalToolID', 'title', 'description', 'inputSchema', 'readOnly', 'requiresSelection'], ['alias', 'logicalToolID', 'description', 'inputSchema', 'readOnly']);
    boundedString(tool.alias); boundedString(tool.logicalToolID, 512); boundedString(tool.description, 4096);
    if (tool.title != null) boundedString(tool.title, 256);
    if (typeof tool.readOnly !== 'boolean' || (tool.requiresSelection != null && typeof tool.requiresSelection !== 'boolean') || !isObject(tool.inputSchema) || tool.inputSchema.type !== 'object' || Buffer.byteLength(JSON.stringify(tool.inputSchema)) > 32768) fail('invalid_catalog', 400);
    if (aliases.has(tool.alias) || identities.has(tool.logicalToolID) || previous?.aliases.has(tool.alias) || previous?.identities.has(tool.logicalToolID)) fail('duplicate_catalog_tool', 400);
    aliases.add(tool.alias); identities.add(tool.logicalToolID); validateSchema(tool.inputSchema);
  }
  return { aliases, identities };
}

export class DeviceBroker {
  constructor({ ledger, clock = Date.now, leaseMs = 30000, heartbeatSeconds = 10, pollMs = 20000, callMs = 30000, maxRoutes = 100, maxRequests = 1000, audit = () => {} }) {
    this.ledger = ledger; this.clock = clock; this.leaseMs = leaseMs; this.heartbeatSeconds = heartbeatSeconds;
    this.pollMs = pollMs; this.callMs = callMs; this.maxRoutes = maxRoutes; this.maxRequests = maxRequests; this.audit = audit;
    this.routes = new Map(); this.requests = new Map(); this.closed = false;
  }

  register(principal, body) {
    requireScope(principal, SCOPES.device, this.clock);
    strictKeys(body, ['wireVersion', 'deviceID', 'deviceName', 'appName', 'session', 'capabilityRevision', 'tools', 'allowsSelection', 'allowsWrites', 'catalogSize'], ['wireVersion', 'deviceID', 'deviceName', 'appName', 'session', 'capabilityRevision', 'tools']);
    if (body.wireVersion !== 1) fail('unsupported_wire_version', 400);
    boundedString(body.deviceID); boundedString(body.deviceName); boundedString(body.appName);
    strictKeys(body.session, ['id', 'conversationID', 'context'], ['id', 'conversationID', 'context']);
    uuid(body.session.id); uuid(body.session.conversationID); validateContext(body.session.context); revision(body.capabilityRevision);
    const product = deviceProduct(principal, body);
    if (body.deviceID !== principal.deviceID) fail('device_scope_mismatch', 403);
    if ((body.allowsSelection !== undefined && typeof body.allowsSelection !== 'boolean') || (body.allowsWrites !== undefined && typeof body.allowsWrites !== 'boolean')) fail('invalid_opt_in', 400);
    if (body.session.context.selectionReferences.length && body.allowsSelection !== true) fail('selection_not_authorized', 403);
    if (body.catalogSize !== undefined && (!Number.isSafeInteger(body.catalogSize) || body.catalogSize <= 0 ||
        !Array.isArray(body.tools) || body.tools.length !== 0)) fail('invalid_catalog', 400);
    const index = validateTools(body.tools);
    this.sweep();
    if (this.closed) fail('gateway_stopping', 503);
    if (this.routes.size >= this.maxRoutes) fail('route_capacity', 429);
    // Register is not an implicit context replacement. The prior scene must first
    // be explicitly revoked or expire; a retry cannot hijack a live scene.
    if ([...this.routes.values()].some(route => sameAccount(principal, route.principal) && route.deviceID === body.deviceID && uuid(route.session.context.sceneID) === uuid(body.session.context.sceneID))) fail('scene_already_registered', 409);
    const routeID = randomUUID();
    const route = { ...structuredClone(body), product, allowsSelection: body.allowsSelection === true, allowsWrites: body.allowsWrites === true, routeID, principal, leaseExpiresAt: Math.min(this.clock() + this.leaseMs, principal.expiresAt), queue: [], poll: undefined, clients: new Map() };
    route.catalogBytes = Buffer.byteLength(JSON.stringify(body.tools));
    this.checkCatalogCapacity(route.catalogBytes);
    if (body.catalogSize !== undefined) route.pendingCatalog = index;
    this.routes.set(routeID, route);
    this.auditEvent(route.pendingCatalog ? 'catalog_started' : 'route_registered', route);
    return { wireVersion: 1, routeID, leaseExpiresAt: iso(route.leaseExpiresAt), heartbeatIntervalSeconds: this.heartbeatSeconds, clientNames: [] };
  }

  // Share the previous worst-case registration memory budget across routes.
  // Large catalogs can use idle capacity without raising the HTTP body limit.
  checkCatalogCapacity(bytes) {
    for (const route of this.routes.values()) bytes += route.catalogBytes;
    if (bytes > this.maxRoutes * 524288) fail('catalog_capacity', 503);
  }

  appendCatalog(principal, body) {
    const fields = ['routeID', 'sessionID', 'offset', 'tools'];
    strictKeys(body, fields, fields);
    const route = this.deviceRoute(principal, body, true);
    if (route.principal.clientID !== principal.clientID) fail('route_not_found', 404);
    if (!route.pendingCatalog || body.offset !== route.tools.length) fail('stale_catalog_page', 409);
    if (!Array.isArray(body.tools) || !body.tools.length ||
        body.tools.length > route.catalogSize - body.offset) fail('invalid_catalog', 400);
    const page = validateTools(body.tools, route.pendingCatalog);
    const bytes = Buffer.byteLength(JSON.stringify(body.tools));
    this.checkCatalogCapacity(bytes);
    route.tools.push(...structuredClone(body.tools));
    route.catalogBytes += bytes;
    for (const alias of page.aliases) route.pendingCatalog.aliases.add(alias);
    for (const id of page.identities) route.pendingCatalog.identities.add(id);
    if (route.tools.length === route.catalogSize) {
      delete route.pendingCatalog;
      this.auditEvent('route_registered', route);
    }
    return { accepted: true, offset: route.tools.length, complete: !route.pendingCatalog };
  }

  deviceRoute(principal, body, allowPending = false) {
    requireScope(principal, SCOPES.device, this.clock); const routeID = uuid(body.routeID); uuid(body.sessionID);
    this.sweep();
    const route = this.routes.get(routeID);
    if (!route || (route.pendingCatalog && !allowPending)) fail('device_offline', 409);
    if (!sameGrant(principal, route.principal) || principal.deviceID !== route.deviceID || principal.appID !== route.principal.appID || uuid(body.sessionID) !== uuid(route.session.id)) fail('route_not_found', 404);
    return route;
  }

  heartbeat(principal, body) {
    strictKeys(body, ['routeID', 'sessionID', 'capabilityRevision'], ['routeID', 'sessionID', 'capabilityRevision']);
    const route = this.deviceRoute(principal, body);
    if (revision(body.capabilityRevision) !== route.capabilityRevision) fail('stale_capability', 409);
    route.leaseExpiresAt = Math.min(this.clock() + this.leaseMs, principal.expiresAt);
    return this.availability(route);
  }

  async poll(principal, body, signal, authorizeDevice) {
    strictKeys(body, ['routeID', 'sessionID'], ['routeID', 'sessionID']);
    const route = this.deviceRoute(principal, body);
    if (typeof authorizeDevice !== 'function') fail('authorization_unavailable', 503);
    if (route.pollActive) fail('poll_already_active', 409);
    route.pollActive = true;
    try {
      if (!route.queue.length) {
        await new Promise(resolve => {
          const done = () => { clearTimeout(timer); signal?.removeEventListener('abort', done); route.poll = undefined; resolve(); };
          const timer = setTimeout(done, Math.min(this.pollMs, route.leaseExpiresAt - this.clock()));
          route.poll = done;
          signal?.addEventListener('abort', done, { once: true });
          if (signal?.aborted) done();
        });
      }
      if (signal?.aborted) fail('poll_cancelled', 499);
      this.deviceRoute(principal, body);
      const currentDevice = await authorizeDevice();
      if (signal?.aborted) fail('poll_cancelled', 499);
      this.deviceRoute(currentDevice, body);
      const commands = [];
      // Keep the command queued until authorization completes. An interrupted
      // poll must not lose an invocation or let a second poll deliver it.
      const command = route.queue[0];
      if (command?.kind === 'invoke') {
        const record = this.requests.get(command.requestID);
        if (!record || record.settled) route.queue.shift();
        else {
          try { await record.authorize(); }
          catch (error) {
            this.finish(record, error instanceof GatewayError ? error.code : 'authorization_unavailable');
          }
          if (signal?.aborted) fail('poll_cancelled', 499);
          this.deviceRoute(currentDevice, body);
          if (!record.settled && record.deadline <= this.clock()) this.finish(record, 'deadline_exceeded');
          if (!record.settled) {
            // Route, cancellation and deadline are checked again after the issuer
            // await. Journal delivery before allowing any native bytes out.
            this.ledger.mark(record.key, record.isWrite ? 'uncertain' : 'confirmedNoEffect', 'delivered');
            record.delivered = true;
            route.queue.shift();
            commands.push(command);
          }
        }
      } else if (command) {
        route.queue.shift();
        commands.push(command);
      }
      // One bounded command per response; later commands retain their own grant.
      return { commands, ...this.availability(route) };
    } finally {
      route.pollActive = false;
    }
  }

  revoke(principal, body) {
    strictKeys(body, ['routeID', 'sessionID'], ['routeID', 'sessionID']);
    const route = this.deviceRoute(principal, body, true);
    this.closeRoute(route, 'device_disconnected');
    return { revoked: true };
  }

  visibleRoutes(principal) {
    requireScope(principal, SCOPES.read, this.clock); this.sweep();
    return [...this.routes.values()].filter(route => !route.pendingCatalog && sameAccount(principal, route.principal) && permits(principal, route));
  }

  // Two installed versions may expose one alias with incompatible schemas or effects.
  // Only identical descriptors share a name. Never dispatch a write via a read descriptor.
  names(principal, routes) {
    const identities = new Map();
    for (const route of routes) for (const tool of this.availableTools(route, principal)) {
      const name = baseName(route, tool, principal);
      if (!identities.has(name)) identities.set(name, new Set());
      identities.get(name).add(descriptorIdentity(tool));
    }
    return (route, tool) => {
      const name = baseName(route, tool, principal);
      if (identities.get(name)?.size > 1 || ['hanlin_list_routes', 'hanlin_get_receipt'].includes(name)) {
        return name + '__' + digest(descriptorIdentity(tool)).slice(0, 16);
      }
      return name;
    };
  }

  listRoutes(principal) {
    const routes = this.visibleRoutes(principal), toolName = this.names(principal, routes);
    return routes.map(route => ({ routeID: route.routeID, appName: route.appName, appID: route.session.context.namespace.app, deviceName: route.deviceName, deviceID: route.deviceID, sceneID: route.session.context.sceneID, capabilityRevision: route.capabilityRevision, leaseExpiresAt: iso(route.leaseExpiresAt), allowsSelection: route.allowsSelection, allowsWrites: route.allowsWrites && principal.scopes.includes(SCOPES.write), tools: this.availableTools(route, principal).map(tool => ({ name: toolName(route, tool), alias: tool.alias, logicalToolID: tool.logicalToolID })) }));
  }

  availableTools(route, principal) {
    return route.tools.filter(tool => (tool.readOnly || (route.allowsWrites && principal.scopes.includes(SCOPES.write))) && (!tool.requiresSelection || route.allowsSelection));
  }

  catalog(principal) {
    const result = new Map();
    const routes = this.visibleRoutes(principal), toolName = this.names(principal, routes);
    for (const route of routes) for (const tool of this.availableTools(route, principal)) {
      const name = toolName(route, tool);
      if (result.has(name)) continue;
      result.set(name, {
        name, title: tool.title ?? `${route.appName}: ${tool.alias}`, description: `${tool.description}\nChoose the exact live device and scene using hanlin_list_routes. Native consent and current revision are required.`,
        inputSchema: { ...(tool.inputSchema.$schema ? { $schema: tool.inputSchema.$schema } : {}), type: 'object', additionalProperties: false, required: ['routeID', 'requestID', 'arguments'], properties: { routeID: { type: 'string', format: 'uuid' }, requestID: { type: 'string', format: 'uuid', description: 'A new UUID for this logical operation; reuse only to reconcile, never to repeat a write.' }, arguments: { ...tool.inputSchema, $id: 'urn:hanlin:input:' + digest(descriptorIdentity(tool)) }, expectedRevision: { type: 'string', minLength: 1, maxLength: 512 } } },
        annotations: { readOnlyHint: tool.readOnly, destructiveHint: !tool.readOnly, idempotentHint: false, openWorldHint: false },
        _meta: { securitySchemes: [{ type: 'oauth2', scopes: tool.readOnly ? [SCOPES.read] : [SCOPES.read, SCOPES.write] }], 'com.hanlin/logicalToolID': tool.logicalToolID }
      });
    }
    return [...result.values()];
  }

  async invoke(principal, name, envelope, argumentsJSON, signal, authorize) {
    requireScope(principal, SCOPES.read, this.clock);
    if (typeof authorize !== 'function') fail('authorization_unavailable', 503);
    strictKeys(envelope, ['routeID', 'requestID', 'arguments', 'expectedRevision'], ['routeID', 'requestID', 'arguments']);
    const routeID = uuid(envelope.routeID), requestID = uuid(envelope.requestID);
    if (!isObject(envelope.arguments) || typeof argumentsJSON !== 'string' || Buffer.byteLength(argumentsJSON) > 131072) fail('invalid_arguments', 400);
    if (envelope.expectedRevision != null) boundedString(envelope.expectedRevision, 512);
    const routes = this.visibleRoutes(principal), toolName = this.names(principal, routes);
    const route = routes.find(item => item.routeID === routeID);
    if (!route) fail('device_offline', 409, { guidance: 'Open the app, then choose its current device and scene.' });
    const tool = route.tools.find(item => toolName(route, item) === name);
    if (!tool) fail('unknown_tool', 404);
    if (envelope.expectedRevision != null && envelope.expectedRevision !== route.session.context.sourceRevision) fail('stale_revision', 409);
    if (!tool.readOnly) { requireScope(principal, SCOPES.write, this.clock); if (!route.allowsWrites) fail('writes_not_authorized', 403); }
    if (tool.requiresSelection && !route.allowsSelection) fail('selection_not_authorized', 403);
    if (signal?.aborted) fail('cancelled', 409);
    this.sweep();
    if (this.closed || this.requests.size >= this.maxRequests) fail('request_capacity', 503);
    // A request UUID is unique inside this gateway even across differently scoped
    // callers; collisions never replace an in-flight command owned by another caller.
    const key = this.ledger.identity(principal, requestID);
    const fingerprint = this.ledger.hash([routeID, route.session, route.capabilityRevision, tool.alias, argumentsJSON, envelope.expectedRevision ?? null]);
    if (this.requests.has(requestID) && this.requests.get(requestID).key !== key) fail('duplicate_request', 409);
    this.ledger.reserve(key, fingerprint, !tool.readOnly);
    const deadline = Math.min(this.clock() + this.callMs, route.leaseExpiresAt, principal.expiresAt);
    const record = { key, requestID, routeID: route.routeID, sessionID: route.session.id, principal, devicePrincipal: route.principal, deviceID: route.deviceID, appID: route.principal.appID, context: route.session.context, isWrite: !tool.readOnly, delivered: false, settled: false, createdAt: this.clock(), deadline, authorize };
    const promise = new Promise(resolve => { record.resolve = resolve; });
    this.requests.set(requestID, record);
    record.timer = setTimeout(() => this.finish(record, 'deadline_exceeded'), Math.max(1, deadline - this.clock()));
    record.abort = () => this.finish(record, 'cancelled'); record.signal = signal;
    signal?.addEventListener('abort', record.abort, { once: true });
    route.clients.set(principal.clientID, { name: principal.clientName, at: this.clock(), expiresAt: principal.expiresAt });
    route.queue.push({ kind: 'invoke', requestID, runID: randomUUID(), step: 0, providerCallID: requestID, routeID: route.routeID, sessionID: route.session.id, context: route.session.context, capabilityRevision: route.capabilityRevision, alias: tool.alias, argumentsJSON, ...(envelope.expectedRevision != null ? { expectedRevision: envelope.expectedRevision } : {}), deadline: iso(deadline) });
    route.poll?.();
    this.auditEvent('invocation_reserved', route);
    return promise;
  }

  result(principal, body) {
    requireScope(principal, SCOPES.device, this.clock);
    strictKeys(body, ['routeID', 'sessionID', 'requestID', 'result'], ['routeID', 'sessionID', 'requestID', 'result']);
    const record = this.requests.get(uuid(body.requestID));
    if (!record || !sameGrant(principal, record.devicePrincipal) || principal.deviceID !== record.deviceID || principal.appID !== record.appID || uuid(body.routeID) !== record.routeID || uuid(body.sessionID) !== uuid(record.sessionID) || !record.delivered) fail('request_not_found', 404);
    strictKeys(body.result, ['effectState', 'content', 'structuredContent', 'isError', 'reconciliationReference'], ['effectState', 'content']);
    const result = body.result;
    if (!EFFECTS.has(result.effectState) || !Array.isArray(result.content) || result.content.length > 16 || (result.isError !== undefined && typeof result.isError !== 'boolean') || Buffer.byteLength(JSON.stringify(result)) > 262144) fail('invalid_result', 400);
    for (const content of result.content) {
      strictKeys(content, ['type', 'text'], ['type', 'text']);
      if (content.type !== 'text' || typeof content.text !== 'string') fail('invalid_result', 400);
    }
    if (result.structuredContent != null && !isObject(result.structuredContent)) fail('invalid_result', 400);
    if (result.reconciliationReference != null) boundedString(result.reconciliationReference, 512);
    const receipt = result.structuredContent?.originalReceipt;
    const deliveryFailure = receipt === undefined && result.isError === true &&
      result.structuredContent?.bridgeError === 'deliveryUnconfirmed';
    if (deliveryFailure) {
      // This is transport evidence, never a fabricated native receipt or rollback.
      // Derive the effect from the already authenticated/delivered request, and
      // discard every caller-supplied content field before exposing metadata.
      result.effectState = record.isWrite ? 'uncertain' : 'confirmedNoEffect';
      result.content = [{ type: 'text', text: 'Native result delivery could not be confirmed. Reconcile in the original app before retrying.' }];
      result.structuredContent = { bridgeError: 'deliveryUnconfirmed', effectState: result.effectState };
    } else {
      if (!record.isWrite && ['confirmedCommitted', 'uncertain'].includes(result.effectState)) fail('invalid_read_effect', 409);
      if (!isObject(receipt) || receipt.effectState !== result.effectState || canonical(receipt.context) !== canonical(record.context)) fail('result_scope_mismatch', 409);
    }
    // A later real receipt may improve an earlier unconfirmed transport outcome.
    if (record.received && !(record.deliveryFailure && !deliveryFailure)) fail('duplicate_result', 409);
    record.received = true; record.deliveryFailure = deliveryFailure;
    this.ledger.mark(record.key, result.effectState, deliveryFailure ? 'native_delivery_unconfirmed' : 'completed');
    const route = this.routes.get(record.routeID);
    if (!record.settled && route && route.leaseExpiresAt > this.clock() && principal.expiresAt > this.clock() && record.principal.expiresAt > this.clock() && record.deadline > this.clock()) {
      this.settle(record, { content: result.effectState === 'uncertain' ? [{ type: 'text', text: 'The operation outcome is uncertain. Reconcile it in the original app before retrying.' }] : result.content, ...(result.structuredContent ? { structuredContent: result.structuredContent } : {}), isError: result.isError === true || result.effectState === 'uncertain' });
    } else if (!record.settled) this.settle(record, responseError('late_result_requires_reconciliation', result.effectState));
    // Only metadata is retained. Late receipts reconcile durable delivery, never
    // revive a revoked route or re-deliver private data to an expired caller.
    return { accepted: true };
  }

  receipt(principal, requestID) {
    requireScope(principal, SCOPES.read, this.clock);
    const row = this.ledger.get(this.ledger.identity(principal, uuid(requestID)));
    if (!row) fail('request_not_found', 404);
    return { requestID: uuid(requestID), effectState: row.effect, status: row.status, updatedAt: iso(row.updatedAt), replayed: false };
  }

  finish(record, code) {
    if (record.settled) return;
    const effect = record.delivered && record.isWrite ? 'uncertain' : record.delivered ? 'confirmedNoEffect' : 'notDispatched';
    this.ledger.mark(record.key, effect, code);
    const route = this.routes.get(record.routeID);
    if (route && record.delivered) { route.queue.push({ kind: 'cancel', requestID: record.requestID }); route.poll?.(); }
    else if (route) route.queue = route.queue.filter(command => command.requestID !== record.requestID);
    this.settle(record, responseError(code, effect));
  }

  settle(record, result) {
    record.settled = true; record.settledAt = this.clock(); clearTimeout(record.timer);
    record.signal?.removeEventListener('abort', record.abort);
    const resolve = record.resolve; record.resolve = undefined; record.signal = undefined; record.abort = undefined; record.authorize = undefined;
    resolve(result);
  }

  closeRoute(route, reason) {
    for (const record of this.requests.values()) if (record.routeID === route.routeID) this.finish(record, reason);
    route.queue = []; this.routes.delete(route.routeID); route.poll?.();
    this.auditEvent(reason, route);
  }

  availability(route) {
    const now = this.clock();
    return { leaseExpiresAt: iso(route.leaseExpiresAt), clientNames: [...new Set([...route.clients.values()].filter(client => now - client.at < 60000 && client.expiresAt > now).map(client => client.name))] };
  }

  sweep() {
    const now = this.clock();
    for (const route of this.routes.values()) if (route.leaseExpiresAt <= now) this.closeRoute(route, 'device_offline');
    for (const [id, record] of this.requests) if (record.settled && now - record.settledAt > 300000) this.requests.delete(id);
  }

  auditEvent(event, route) { this.audit({ event, routeHash: digest(route.routeID).slice(0, 16), at: iso(this.clock()) }); }
  close() { this.closed = true; for (const route of this.routes.values()) this.closeRoute(route, 'gateway_stopping'); }
}
