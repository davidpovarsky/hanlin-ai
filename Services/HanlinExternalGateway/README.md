# Hanlin external AI gateway

One OAuth-protected MCP resource server for the shared Hanlin native tool boundary.
The device initiates outbound HTTPS requests. No device listener, shell endpoint,
or private document database is introduced.

## Implementation and actual evidence

- Node 24.22.0, pinned `@modelcontextprotocol/server` 2.4.0 and npm lockfile.
- The official SDK serves modern MCP `2026-07-28` and its stateless 2025 protocol
  compatibility path from the same catalog factory. Host/Origin, authentication,
  limits and tenant isolation are enforced outside the SDK.
- The native application publishes a scoped projection of its original
  `HanlinHostCatalog`. The native SDK dispatches through the original
  `HanlinHostDispatcher`; the gateway does not grant native mutation authority.
- `npm test` exercises real loopback HTTP, including real SDK initialization,
  discovery, validation and device request/reply exchanges. The local authority
  and device responders are controlled fixtures. These tests do **not** establish
  a real ChatGPT connection, an installed native app, physical iPad acceptance,
  Apple signing, or permission to deploy.

The existing GSD and Lorvex services were inspected for OAuth reuse. They contain
domain-bound account, PKCE and opaque-token implementations, but the inspected
sources do not expose a shared RFC 7662 authority for Hanlin. No account records,
tokens, credentials, production URLs or authentication services were copied or
modified. A verified issuer and canonical account mapping remain deployment gates.

## Start in an approved deployment

Run `npm ci --ignore-scripts`, provide the existing protected service configuration,
then run `npm start` under its normal nonprivileged service account. Production
startup requires all of:

| Variable | Purpose |
|---|---|
| `HANLIN_GATEWAY_PUBLIC_ORIGIN` | Exact public HTTPS origin, without a path |
| `HANLIN_OAUTH_ISSUER` | Exact trusted authorization issuer |
| `HANLIN_OAUTH_INTROSPECTION_URL` | Approved HTTPS RFC 7662 endpoint; no redirect is followed |
| `HANLIN_OAUTH_INTROSPECTION_CLIENT_ID` | Existing confidential resource-server client ID |
| `HANLIN_OAUTH_INTROSPECTION_CLIENT_SECRET` | Secret from the established service secret store |
| `HANLIN_GATEWAY_STATE_DIRECTORY` | Private local directory for keyed receipt metadata |
| `HANLIN_GATEWAY_PORT` | Optional loopback port, default `18769` |

There is no anonymous or fixture-token mode in the production entry. Its HTTP
listener binds **127.0.0.1 only**. The approved reverse proxy must terminate TLS,
preserve the configured public Host, and enforce its normal connection limits.
The gateway does not trust `Forwarded` or `X-Forwarded-*`. No reverse proxy,
firewall, DNS or production service was changed by this implementation.

The issuer must support the project's actual OAuth linking flow: exact registered
redirects, PKCE S256, state, resource/audience and revocation. This service is the
resource server; it does not issue tokens or implement an account/password store.
Protected Resource Metadata is available at
`/.well-known/oauth-protected-resource/mcp` (root alias also supported) and names
the configured issuer. The resource/audience is exactly `<public-origin>/mcp`.
Metadata and the initial `/mcp` challenge advertise the connector read and write
scopes for a single consent screen. Native device registration uses a separate
scope outside the public MCP discovery and authorization flow.

### Required introspection response

`active: true`, `token_type: "Bearer"`, matching `iss`, matching `aud` (string or
array), valid integer `exp`, and nonempty `sub`, `client_id`, `account_id`,
`tenant_id` are required. Optional `nbf` is enforced. `scope` is space-delimited.
`client_name` is optional; otherwise the actual `client_id` is displayed.

| Scope | Authority at this boundary |
|---|---|
| `hanlin.device` | Native channel; requires `device_id` and `app_id`, both matched to registration |
| `hanlin.tools.read` | Discover only this account's live routes and invoke native read tools |
| `hanlin.tools.write` | Additional outer write eligibility; native opt-in, confirmation and revision checks remain required |

`account_id` must be the exact account identifier used by the host's original
`HanlinConversationNamespace`; it is never inferred from an email address.
`tenant_id`, `sub` and `account_id` must all match across a client and native route.
Tokens are introspected on each request and again before delivering a pending
native result or poll command. Before an invocation leaves its queue, its
originating client grant is revalidated for the same subject, tenant, account and
client, with read scope and any required write scope. Revocation or a changed
grant settles the queued operation as `notDispatched`; the original request ID
remains reserved and cannot be replayed. Revocation also suppresses private reply
delivery. Token values are never placed in device commands, audit logs or receipt
storage.

## Native wire version 1

Every native endpoint is an authenticated `POST` with JSON. UUIDs are compared
case-insensitively for Foundation interoperability; original host-context strings
and identifiers are not rewritten. Dates are ISO 8601 UTC with fractional seconds.
`capabilityRevision` is an exact decimal UInt64 **string**, never a JS number.

### Register

`POST /v1/devices/register`

```json
{
  "wireVersion": 1,
  "deviceID": "issuer-bound-device",
  "deviceName": "Device display name",
  "appName": "Notebook",
  "session": {
    "id": "00000000-0000-4000-8000-000000000001",
    "conversationID": "00000000-0000-4000-8000-000000000002",
    "context": {
      "namespace": {"app":"notebook","account":"account-id","workspace":"workspace-id","space":"space-id"},
      "sceneID": "00000000-0000-4000-8000-000000000003",
      "generation": "00000000-0000-4000-8000-000000000004",
      "objectReference": "opaque-document-reference",
      "selectionReferences": [],
      "sourceRevision": "current-revision",
      "localeIdentifier": "he"
    }
  },
  "capabilityRevision": "1",
  "allowsSelection": false,
  "allowsWrites": false,
  "tools": [{
    "alias": "document.read",
    "logicalToolID": "provider-instance:local-tool-id",
    "description": "Read an authorized native document",
    "inputSchema": {"type":"object","properties":{},"additionalProperties":false},
    "readOnly": true,
    "requiresSelection": false
  }]
}
```

`objectReference` and `sourceRevision` are optional. Selection references are
allowed only after native explicit opt-in; missing opt-in flags default to false.
A registered scene cannot be replaced implicitly. Revoke or expire its old route,
invalidate the old session and register a fresh native session/context generation.

Response: `{wireVersion:1, routeID, leaseExpiresAt,
heartbeatIntervalSeconds:10, clientNames:[]}`. Lease duration is 30 seconds and is
capped by the authenticated device token's expiration.

### Poll, heartbeat, result and disconnect

| Endpoint | Body | Response |
|---|---|---|
| `/v1/devices/poll` | `{routeID,sessionID}` | `{commands,leaseExpiresAt,clientNames}`; bounded 20-second wait; one bounded command per response |
| `/v1/devices/heartbeat` | `{routeID,sessionID,capabilityRevision}` | `{leaseExpiresAt,clientNames}` |
| `/v1/devices/result` | `{routeID,sessionID,requestID,result}` | `{accepted:true}` |
| `/v1/devices/revoke` | `{routeID,sessionID}` | `{revoked:true}` |

The poll does not renew the lease. Heartbeats must be driven only by actual native
availability; they cannot keep an invisible suspended app alive. `clientNames`
contains actual recently authenticated clients, not assumed labels.

Invocation command:

```text
{kind:"invoke", requestID, runID, step:0, providerCallID:requestID,
 routeID, sessionID, context, capabilityRevision, alias, argumentsJSON,
 expectedRevision?, deadline}
```

Cancellation command: `{kind:"cancel",requestID}`. The gateway's cancellation does
not prove rollback; the native host must cancel/reconcile through its original
authority.

`result` carries `effectState`, bounded text `content`, optional `isError`,
`reconciliationReference`, and `structuredContent.originalReceipt` containing the
original encoded `HanlinHostExecutionResult`. The original receipt's context and
effect must match the request.

When native delivery fails without a usable receipt, it sends isError=true and
structuredContent.bridgeError="deliveryUnconfirmed". The gateway derives the
conservative effect from its authenticated delivered request, replaces all content
with a safe reconciliation message, and records native_delivery_unconfirmed.
This marker never proves success or rollback and never manufactures a host receipt.
A later real receipt may reconcile metadata without redelivering business content. An uncertain result is always surfaced as an error
requiring reconciliation, even if a malformed caller labels it successful.

## MCP routing and replay semantics

`hanlin_list_routes` lists authorized active app/device/scene routes, without
selected text or document bodies. Call with `{}` for the first page. Small results retain
the original `{ routes }` shape. While `nextCursor` is present, pass it as `cursor`
on the next call and concatenate tool lists for each `routeID`. A large scene may
span pages. Lease renewal does not invalidate the cursor. If the authorized route
set or permissions change, discard partial results and restart on
`invalid_route_cursor`. Each native tool is exposed with a deterministic
MCP name derived from app, logical tool identity and schema revision. The wrapper
requires **routeID**, **requestID**, and native **arguments**, plus optional
**expectedRevision**. There is never an arbitrary default device or scene.

Original arguments are extracted as exact JSON from the accepted request bytes,
not reconstructed after JS number parsing. Duplicate object keys, invalid UTF-8,
excessive nesting and undeclared wrapper arguments are refused. Native JSON Schema
and authority are revalidated by the original host. External schema references
are rejected; internal references keep their native schema scope inside the MCP
wrapper.

Only one poll owns a route while it awaits device and originating-client
authorization. After those awaits, the broker rechecks cancellation, the current
device grant, the original route/session and the native deadline before journaling
or returning any command. A poll cancelled before delivery keeps a still-valid
command queued for the next poll; a cancelled invocation or revoked route cannot
be revived by reconnecting.

Every invocation is durably reserved before enqueueing; delivery is journaled
before returning a poll response. Commands are never re-delivered. A timeout,
cancellation, route revocation or restart after possible write dispatch records
**uncertain**, never fictional rollback. The same client/request ID cannot execute
again, including on another route or generation. Changed inputs conflict.

`hanlin_get_receipt` returns only effect/status metadata for the original
account/client/request. A late native receipt can reconcile metadata after
disconnect, but cannot revive the route or push private contents to an expired or
revoked client. A new request UUID is not evidence that the business operation is
new: the original native durable mutation journal and user confirmation still
own business-level reconciliation.

## Storage, bounds and operations

- One process owns one state directory. SQLite FULL-synchronous reservations use
  a keyed fingerprint; state contains no arguments, documents, result bodies,
  access tokens or full native receipts.
- The generated local HMAC key is mode 0600. Do not copy it into Git, chat or
  public diagnostics. Protect the state directory and use established encrypted
  archive policy for any operational backup.
- Closed receipt metadata is retained for seven days, capped at 50,000 records.
  Active reservations are never evicted to admit new writes. Capacity failure
  rejects new work. Routes are ephemeral; restart makes old routes offline.
- The native bridge limits simultaneous dispatch to 64 operations, independently
  of completed work. It keeps the last 64 completed envelopes for immediate
  replay and one UUID per older request until suspension. Retired IDs require
  reconciliation against the original host or gateway ledger and cannot dispatch
  again. Suspension discards the activation's replay state.
- Single-request device registration remains supported. If a catalog exceeds
  one wire envelope, register with empty tools and a positive catalogSize.
  POST ordered pages to /v1/devices/catalog with routeID, sessionID, offset and
  tools. Each response has accepted, offset (the next position) and complete.
  Only the final page publishes the route. Reject stale offsets without appending,
  revoke interrupted uploads, and start a fresh registration after failure.
  Pending routes expire on the original lease. The shared serialized catalog
  budget equals maxRoutes times 512 KiB across pending and active routes.
- At most 100 live routes by default across accounts, 1,000 in-memory
  invocation metadata records. Completed in-memory metadata expires after five
  minutes. Default input limit is 512 KiB, arguments 128 KiB, native result 256 KiB,
  and each tools/list page 512 KiB including a framing allowance. Follow
  nextCursor until absent. An invalid or stale cursor requires a fresh list
  from the beginning. Each page rechecks the caller and current catalog. Private payloads remain transient only.
- Per-account/client and per-socket rate limits apply. The service is loopback
  behind the approved TLS proxy, so configure the proxy's public connection/IP
  limits as well; forwarded headers do not grant authority.
- Audit output contains event type, a route hash, and timestamp only. It excludes
  tokens, names, document references, arguments, outputs and exception contents.
- `SIGTERM` closes routes and marks outstanding dispatched writes uncertain.
  The single process must not be replicated behind a load balancer until routing
  state and lease ownership have a deliberate shared implementation.

## Required remaining acceptance

Configure and verify the actual issuer/PKCE/account binding and revocation;
deploy behind the approved HTTPS endpoint; install the connector on the actual
supported ChatGPT account; test the real native SDK and all four apps; run physical
iPad two-window, hidden/lock/termination/reconnect cases; verify consent/revision
and durable journal effects in native UI; complete signing/App Groups and the
coordinated release gates. Unit and loopback HTTP success does not close these.

Primary sources used: [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28),
[official TypeScript SDK v2](https://ts.sdk.modelcontextprotocol.io/v2/), and the
inspected published declarations and source of pinned server 2.4.0. Actual client
compatibility must still be demonstrated.

## Account-backed product routes

With iTorah's registered hosts, set `HANLIN_PRODUCTS=maayanot,vreader,pinkha,tachlit,notebook`
on both services. The issuer ends in /oauth/hanlin. Each product uses its own sibling OAuth issuer,
introspection URL and audience. Keep the public origin https://mcp.itorah.pp.ua. Set the trusted reverse
proxy to route these resources, their protected-resource metadata, and /v1/devices/* to this process.

| OAuth service | Public path | Combined prefix |
| --- | --- | --- |
| maayanot | /maayanot | maayanot__ |
| vreader | /asufot | asufot__ |
| pinkha | /ktavim | ktavim__ |
| tachlit | /tachlit | tachlit__ |
| notebook | /machberet | machberet__ |

The native gateway also accepts /<service>, /mcp/<service> and /mcp/<slug>. Keep the independent
/lorvex cloud service, /shortcuts and all other existing paths on their current backends. /mcp
uses one account grant. MCP tool discovery includes the two existing route/receipt helper tools.
An enrolled device and the external client must match the issuer's exact host_grants row. Namespace
account is the local app's account, distinct from the iTorah identity. Route IDs and request IDs
continue to be mandatory for native calls. When multiple live hosts have incompatible schemas or
effects for a single alias, use the disambiguated name published by hanlin_list_routes.
