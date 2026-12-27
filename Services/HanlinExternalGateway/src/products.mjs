// OAuth keys and existing device namespaces remain stable across visible renames.
import { canonical, fail, uuid } from './errors.mjs';

export const products = Object.freeze({
  maayanot: 'maayanot', vreader: 'asufot', pinkha: 'ktavim', tachlit: 'tachlit', notebook: 'machberet'
});

export function permits(principal, route) {
  const context = route.session.context;
  if (!principal.hostGrants) return !route.principal.hostGrants && !principal.product;
  return principal.hostGrants.some(grant => grant.service === route.product &&
    (!principal.product || grant.service === principal.product) && grant.app_id === route.principal.appID &&
    grant.device_id === route.deviceID && uuid(grant.scene_id) === uuid(context.sceneID) &&
    uuid(grant.generation) === uuid(context.generation) && canonical(grant.namespace) === canonical(context.namespace));
}

export function deviceProduct(principal, body) {
  if (!principal.hostGrants) {
    if (body.session.context.namespace.app !== principal.appID ||
        body.session.context.namespace.account !== principal.accountID) fail('device_scope_mismatch', 403);
    return;
  }
  const product = principal.hostGrants[0]?.service;
  if (principal.hostGrants.length !== 1 || !Object.hasOwn(products, product) ||
      !permits(principal, { ...body, principal, product })) fail('device_scope_mismatch', 403);
  return product;
}

export function productRoutes(base, verifiers) {
  const paths = new Map();
  for (const [key, { verify, issuer }] of Object.entries(verifiers)) {
    if (!Object.hasOwn(products, key) || typeof verify !== 'function' || new URL(issuer).protocol !== 'https:') {
      throw new Error('Invalid product verifier');
    }
    const slug = products[key];
    const route = { key, verify, issuer, resource: new URL('/' + slug, base).href,
      metadata: new URL('/.well-known/oauth-protected-resource/' + slug, base).href };
    for (const path of ['/' + slug, '/' + key, '/mcp/' + slug, '/mcp/' + key]) paths.set(path, route);
  }
  return paths;
}
