# PRO-03 — Original Hanlin HTTPS MCP consumer

## Status and exact source

This is a source integration candidate for Hanlin's original application. The complete generated graph and Swift syntax gates passed. Application typechecking, the new test suites, real account linking, and device acceptance remain open.

- Review: [PR #25](https://github.com/davidpovarsky/hanlin-ai/pull/25), stacked on the independently validated [bridge package PR #24](https://github.com/davidpovarsky/hanlin-ai/pull/24).
- Combined source before graph generation: `5f957c5f3afe4300ff51f7effa003950722e5876`.
- First published source: `abb5ba1c57434157a776c89fe009ceccf3c62adb`; its complete tree `70b234ae60c8f88c2b1b93b41c7a0e1a3ed14dad` exactly matches that Google source.
- Generated graph incorporated at `143d1539358201b384d170525e701eedf6f75990`.
- Original-source intake and Apple owner coordination: [1221080217919299](https://app.asana.com/0/0/1221080217919299).

The original MCP consumer only launched embedded Node servers. This candidate adds an HTTPS transport to that consumer. The existing application facade, registry, conversation selection, session, MCPToolBridge and canonical execution authority remain the route for tools. Resources, prompts, argument admission, original result values, cancellation tickets and original installed-package initializer signatures are retained.

## Host integration

The public entry point remains `HanlinApplicationContext.mcp`, through `HanlinApplicationMCP`.

| API | Contract |
| --- | --- |
| `setRemoteCredentialResolver(_:)` | Install the current host's trusted account/resource resolver. Passing nil immediately fences remote admission and drains captured old sessions. Call it when account or trust configuration changes. |
| `registerRemoteServer(configuration:displayName:isGloballyEnabled:isEnabledForNewChats:autoStart:)` | Save public endpoint metadata in the original registry. Registration does not authorize an account or select the server for existing chats. New-chat selection and automatic start default to false. |
| `updateRemoteServer(_:settings:)` | Update a current remote row using its expected old configuration. Stop and registry commit share the controller's admission fence. |
| `authorizeRemoteServer(_:using:)` | Explicit user action: invoke the host's OAuth client using the initiating scene's browser session, then start only the same freshly verified principal/resource. |
| `revokeRemoteServer(_:)` | Revoke the captured credential provider while new requests are fenced. This also works for a globally disabled remote row. |
| Existing `start`, `stop`, `restart`, `tools`, resources/prompts, and selection APIs | Continue through the original provider/controller/session. Automatic activation never opens a login UI. |

`MCPRemoteServerConfiguration` contains a strict HTTPS origin and an exact HTTPS resource endpoint; `endpoint` returns that resource. The origin and resource must have the same host and port. Credentials, fragments and query strings are rejected in stored routing metadata.

The resolver returns `MCPRemoteAuthorizationBinding` with:

- `verifiedIdentity`: the actual issuer, subject and resource established by the host's trusted verification path.
- `credentials`: the existing `HanlinBridgeCredentialProvider` for that account/resource.
- `authorize`: an explicit handler receiving `HanlinBridgeOAuthAuthorizationSession`.

The host must retain the real OAuth client for each binding so its refresh/revocation serialization remains authoritative. Constructing the binding validates shape and resource equality; it does not cryptographically establish an issuer or turn a decoded JWT into a verified principal. Model-provider credentials and placeholder local account identifiers are not shared-account credentials.

`HanlinMCPWebAuthentication.authorizationSession(using:)` adapts the current SwiftUI scene's `webAuthenticationSession`. It uses the installed native HTTPS callback API. The actual callback host needs the app's associated web-credentials domain and signed configuration. The UI reports linking unavailable until a trusted resolver is installed. The availability property reports resolver availability, not successful login.

## Transport and ownership

The pinned official Swift MCP SDK stays at `a0ae212ebf6eab5f754c3129608bc5557637e605`. The managed transport uses its `MCP.Client` and negotiates its supported `2025-11-25` protocol with the gateway's legacy-compatible endpoint.

The remote transport accepts bounded JSON and POST SSE responses, preserves original JSON-RPC bytes and captured schema bytes, refuses redirects, and uses an ephemeral URLSession without persistent cookies, cache or credential storage. It has no GET subscription, automatic request replay or automatic interactive authentication. Unsupported protocol versions, mismatched/duplicate responses, invalid envelopes, oversized data and incomplete SSE frames fail closed.

Each HTTP request obtains credentials for the exact resource. The controller checks the current verified identity, persisted endpoint, resolver revision, explicit-stop intent and session generation before and after credential resolution. The transport checks its own connection epoch and original cancellation ticket immediately before starting the upload.

Explicit Stop fences a start even while its first account resolver is suspended. Stop and restart retire only the observed lifecycle task. Endpoint edits, deletion and revocation fence new admission through their original persistence/revocation operation. A late token, callback or result cannot authorize a successor account.

The original `MCPToolCatalog` has backward-compatible revision overloads. Remote publications and cleanup receive monotonically increasing per-server revisions, and the catalog retains deletion tombstones. Delayed mutations cannot replace or remove a newer catalog. Status counts also require the exact current session and publication revision after asynchronous catalog work.

Cancellation remains advisory for work already submitted remotely. No automatic replay or claim of remote rollback is introduced. Successful tool/resource/prompt content remains the original result. Untrusted JSON-RPC error messages are normalized before settings/status diagnostics.

An initialized MCP client runtime is distinct from a live app/device lease. Actual external-device connection indication continues to use `HanlinBridgeConnectionSnapshot` and its finite lease. The bridge's scene/background policy and expiring status strip remain the source of device-liveness truth; iPadOS background execution is finite.

## Registry compatibility and graph

The remote descriptor explicitly identifies its transport and omits installed npm identity, paths, arguments, environment and package compatibility fields from its encoded representation. Existing installed-package records and initializer signatures remain supported.

Registry schema 2 reads schema 1 and original arrays using the existing verified backup-first transaction. A future/unsupported schema in either copy blocks repair and writes. An already-installed old schema-1 binary cannot be retroactively protected against an interrupted newer write; it must not be used as a downgrade writer against this upgraded registry.

The canonical generator adds both bridge products to the existing aggregate `HanlinSDK` graph. The existing PBX root-package reference and `HanlinApplication` product remain. There is one module owner for the flattened local packages. No extra standalone package reference was added alongside the aggregate graph.

## Verified gates and limits

| Gate | Actual result |
| --- | --- |
| Independent bounded source review | Completed; reviewed races corrected before source freeze. |
| Changed Swift source syntax | 24/24 files passed official Swift 6.4 frontend parsing against the iOS 27 Simulator SDK; the exact later Session qualification also passed. |
| Complete original generator | Exit 0, 8.808 seconds. |
| Original generator `--check` | Exit 0, 3.411 seconds. |
| Generated graph | 127 targets; 621 application Swift source paths; zero remaining local-package edges. |
| Source and dependency integrity | 701 exact staging inputs verified; all 10 original locks unchanged. |
| New application suites | 29 methods / 66 declared cases authored; NOT_RUN. |
| Application typecheck/build, simulator/device execution | NOT_RUN for this candidate. |
| Real issuer/account/callback-domain integration, ChatGPT and four-app E2E | Open. |
| Signing/TestFlight | Open; existing release owners retain their lanes. |

The independent package result in PR #24 remains 54 native methods, 24 actual gateway HTTP tests and an iOS target compile. Those results apply to its unchanged package inputs and do not qualify this new application source.

### New original-application suites

| Suite | Methods | Declared cases | Main purpose |
| --- | ---: | ---: | --- |
| MCPRemoteConfigurationTests | 15 | 35 | Strict endpoint/descriptor encoding, original registry migration, future-schema protection, public configuration and authentication boundaries. |
| MCPRemoteHTTPTransportTests | 8 | 24 | Original Client/Session JSON and SSE behavior, raw schemas, resources/prompts, bounded invalid responses, credential and cancellation races. |
| MCPRemoteControllerAuthorizationTests | 4 | 5 | Original controller and real registry: pre-slot Stop, endpoint CAS, account replacement and enabled/disabled revocation fencing. |
| MCPRemoteCatalogOrderingTests | 2 | 2 | Original catalog: reordered publication/removal and retained per-server tombstones. |

Preserve the original MCPResourcePromptTests 14 methods / 27 cases and the original queued RuntimeAutonomyV3 transport/tool-result/store-renderer membership in the coordinated native request. Reuse accepted unchanged evidence through the existing Apple owner; do not replace the original gate with a standalone shim or repeat unrelated suites.

## Evidence and intake

The checked source/graph receipts are in [evidence/main-consumer-graph](evidence/main-consumer-graph). They retain the initial generator failure under system Python 3.9, which occurred before any Swift manifest evaluation. The successful retry used the installed Python 3.12 interpreter with unchanged generator/source. The syntax results and failed generator attempt remain separately identified.

Generated output SHA-256 values:

- Root `Package.swift`: `3e0a640c3e6d6a601c159f443883793eb5353190e0bcb68b1f7a6a7b653bff93`.
- `unified-package-manifest.json`: `11e5ebe1a8096be2c034579add08bd709c5d52c8892a768c28c3577b02d17919`.

The existing-file `MCP.Method` fix from original PRO-01 commit `66d7b7a82b2c9ae2bfdd092c8dcf6f2e6229455e` is intaken verbatim. The real earlier application failure is retained; this source repair is not represented as a passing app run. It changes no declared generator input, so the generated graph remains exact for the qualified Session successor.

Canonical intake still needs the original source owner, the actual trusted Session/account mapping, and the composed native executor. Production gateway DNS/HTTPS and issuer configuration, actual signed callback/AppGroup profiles, installed corpus, physical iPad lifecycle and real ChatGPT/four-app acceptance remain separate product gates.
