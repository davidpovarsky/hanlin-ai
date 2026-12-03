import assert from 'node:assert/strict';
import test from 'node:test';
import { createIntrospectionVerifier } from '../src/auth.mjs';

test('introspection form-encodes each OAuth Basic credential before joining them', async () => {
  const issuer = 'https://issuer.example';
  const resource = 'https://resource.example/mcp';
  let authorization;
  const verify = createIntrospectionVerifier({
    issuer, resource, introspectionURL: issuer + '/introspect',
    clientID: 'fixture id:+', clientSecret: "fixture !'()~%&=",
    fetchImpl: async (_url, init) => {
      authorization = init.headers.authorization;
      return Response.json({
        active: true, iss: issuer, aud: resource, token_type: 'Bearer', exp: 100,
        sub: 's', tenant_id: 't', account_id: 'a', client_id: 'c', scope: 'hanlin.tools.read'
      });
    },
    clock: () => 0
  });
  await verify('fixture-access-token');
  const expected = 'fixture+id%3A%2B:fixture+%21%27%28%29%7E%25%26%3D';
  assert.equal(authorization, 'Basic ' + Buffer.from(expected).toString('base64'));
});
