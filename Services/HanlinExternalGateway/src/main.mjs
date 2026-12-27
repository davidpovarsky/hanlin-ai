import { products } from './products.mjs';
import { resolve } from 'node:path';
import { createIntrospectionVerifier } from './auth.mjs';
import { RequestLedger } from './ledger.mjs';
import { DeviceBroker } from './broker.mjs';
import { createGatewayHTTP, createNodeServer } from './http.mjs';

const required = name => { const value = process.env[name]; if (!value) throw new Error(`Missing ${name}`); return value; };
// There is deliberately no anonymous/test-token mode in the production entry.
const publicURL = required('HANLIN_GATEWAY_PUBLIC_ORIGIN');
const issuer = required('HANLIN_OAUTH_ISSUER');
const verifyToken = createIntrospectionVerifier({ issuer, resource: new URL('/mcp', publicURL).href, introspectionURL: required('HANLIN_OAUTH_INTROSPECTION_URL'), clientID: required('HANLIN_OAUTH_INTROSPECTION_CLIENT_ID'), clientSecret: required('HANLIN_OAUTH_INTROSPECTION_CLIENT_SECRET') });
const productVerifiers = {};
for (const key of (process.env.HANLIN_PRODUCTS ?? '').split(',').filter(Boolean)) {
  if (!Object.hasOwn(products, key) || !issuer.endsWith('/oauth/hanlin')) throw new Error('Invalid product deployment');
  const productIssuer = new URL(key, issuer).href;
  productVerifiers[key] = { issuer: productIssuer, verify: createIntrospectionVerifier({
    issuer: productIssuer, resource: new URL('/' + products[key], publicURL).href,
    introspectionURL: new URL('../' + key + '/introspect', required('HANLIN_OAUTH_INTROSPECTION_URL')).href,
    clientID: required('HANLIN_OAUTH_INTROSPECTION_CLIENT_ID'), clientSecret: required('HANLIN_OAUTH_INTROSPECTION_CLIENT_SECRET')
  }) };
}
const port = Number(process.env.HANLIN_GATEWAY_PORT ?? '18769');
if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('Invalid HANLIN_GATEWAY_PORT');
const ledger = new RequestLedger(resolve(required('HANLIN_GATEWAY_STATE_DIRECTORY')));
const broker = new DeviceBroker({ ledger, audit: event => process.stdout.write(JSON.stringify(event) + '\n') });
const gateway = createGatewayHTTP({ broker, verifyToken, publicURL, issuer, productVerifiers });
const server = createNodeServer(gateway, publicURL);
const sweep = setInterval(() => broker.sweep(), 1000); sweep.unref();
let stopping = false;
async function close() {
  if (stopping) return; stopping = true;
  clearInterval(sweep); broker.close();
  server.close(); server.closeIdleConnections();
  await gateway.close(); ledger.close();
}
process.once('SIGTERM', () => { void close(); }); process.once('SIGINT', () => { void close(); });
server.listen(port, '127.0.0.1', () => process.stdout.write('{"event":"gateway_started","listen":"loopback"}\n'));
