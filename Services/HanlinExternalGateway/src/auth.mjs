import { GatewayError, boundedString, fail, canonical } from './errors.mjs';

export const SCOPES = Object.freeze({ device: 'hanlin.device', read: 'hanlin.tools.read', write: 'hanlin.tools.write' });

function secureURL(value, allowLoopback = false) {
  const url = new URL(value);
  if (url.username || url.password || url.hash || (url.protocol !== 'https:' && !(allowLoopback && url.protocol === 'http:' && ['127.0.0.1', '[::1]'].includes(url.hostname)))) throw new Error('HTTPS configuration required');
  return url;
}

/** The configured authority remains the account/PKCE/token issuer. This resource
 * server never accepts an ID token, token in a URL, or a caller-selected issuer. */
export function createIntrospectionVerifier({ issuer, resource, introspectionURL, clientID, clientSecret, timeoutMs = 5000, allowLoopback = false, fetchImpl = fetch, clock = Date.now }) {
  secureURL(issuer, allowLoopback); secureURL(resource, allowLoopback);
  const endpoint = secureURL(introspectionURL, allowLoopback);
  if (!clientID || !clientSecret) throw new Error('OAuth introspection client configuration required');
  // RFC 6749 section 2.3.1 applies form encoding to each credential separately.
  const formValue = value => new URLSearchParams([['', value]]).toString().slice(1);
  const authorization = 'Basic ' + Buffer.from(formValue(clientID) + ':' + formValue(clientSecret)).toString('base64');
  return async token => {
    if (typeof token !== 'string' || !token.length || token.length > 8192) fail('invalid_token', 401);
    let response;
    try {
      response = await fetchImpl(endpoint, {
        method: 'POST', cache: 'no-store', redirect: 'error', signal: AbortSignal.timeout(timeoutMs),
        headers: { authorization, 'cache-control': 'no-cache, no-store', 'content-type': 'application/x-www-form-urlencoded', accept: 'application/json' },
        body: new URLSearchParams({ token, token_type_hint: 'access_token' })
      });
    } catch { fail('authorization_unavailable', 503); }
    if (!response.ok) fail('authorization_unavailable', 503);
    if (!response.headers.get('content-type')?.toLowerCase().startsWith('application/json')) fail('authorization_unavailable', 503);
    // Bound a compromised/misconfigured authority response as well as client input.
    const reader = response.body.getReader(); let bytes = 0; const chunks = [];
    try {
      while (true) {
        const { done, value } = await reader.read(); if (done) break;
        bytes += value.length;
        if (bytes > 16384) { await reader.cancel(); fail('authorization_unavailable', 503); }
        chunks.push(Buffer.from(value));
      }
    } finally { reader.releaseLock(); }
    let info;
    try { info = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { fail('authorization_unavailable', 503); }
    return validatePrincipal(info, { issuer, resource, clock });
  };
}

export function validatePrincipal(info, { issuer, resource, clock = Date.now }) {
  const audiences = Array.isArray(info.aud) ? info.aud : [info.aud];
  if (info.active !== true || info.iss !== issuer || !audiences.includes(resource) || info.token_type?.toLowerCase() !== 'bearer' || !Number.isSafeInteger(info.exp) || info.exp * 1000 <= clock() || (info.nbf !== undefined && (!Number.isSafeInteger(info.nbf) || info.nbf * 1000 > clock()))) fail('invalid_token', 401);
  try {
    const scopes = typeof info.scope === 'string' ? info.scope.split(' ').filter(Boolean) : [];
    if (!scopes.length || scopes.length > 32) fail('invalid_token', 401);
    const principal = {
      subject: boundedString(info.sub), tenantID: boundedString(info.tenant_id), accountID: boundedString(info.account_id),
      clientID: boundedString(info.client_id), clientName: boundedString(info.client_name ?? info.client_id),
      scopes, expiresAt: info.exp * 1000
    };
    if (info.host_grants !== undefined) {
      if (!Array.isArray(info.host_grants) || !info.host_grants.length) fail('invalid_token', 401);
      principal.hostGrants = info.host_grants;
    }
    if (scopes.includes(SCOPES.device)) {
      principal.deviceID = boundedString(info.device_id);
      principal.appID = boundedString(info.app_id);
    }
    return Object.freeze(principal);
  } catch { fail('invalid_token', 401); }
}

export function requireScope(principal, scope, clock = Date.now) {
  if (!principal || !Number.isFinite(principal.expiresAt) || principal.expiresAt <= clock()) fail('invalid_token', 401);
  if (!principal.scopes.includes(scope)) fail('insufficient_scope', 403, { requiredScope: scope });
}

export function bearerToken(headers) {
  const value = headers.get('authorization');
  if (!value || !/^Bearer [^\s,]+$/u.test(value) || value.length > 8199) fail('invalid_token', 401);
  return value.slice(7);
}

export function sameAccount(a, b) {
  return a.tenantID === b.tenantID && a.subject === b.subject && a.accountID === b.accountID;
}

export function authResponse(error, resourceMetadataURL, initialScope) {
  const status = error instanceof GatewayError ? error.status : 503;
  const code = error instanceof GatewayError ? error.code : 'authorization_unavailable';
  const scope = error.details?.requiredScope ?? (status === 401 ? initialScope : undefined);
  return { status, body: { error: code }, headers: status === 401 || status === 403 ? { 'WWW-Authenticate': `Bearer resource_metadata="${resourceMetadataURL}", error="${status === 403 ? 'insufficient_scope' : 'invalid_token'}"${scope ? `, scope="${scope}"` : ''}` } : {} };
}

export function sameGrant(a, b) {
  return sameAccount(a, b) && a.clientID === b.clientID &&
    canonical(a.hostGrants) === canonical(b.hostGrants);
}
