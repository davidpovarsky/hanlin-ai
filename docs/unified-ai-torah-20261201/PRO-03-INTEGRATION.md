# PRO-03 integration and operator guide

Current publication and acceptance status: [integration checkpoint](evidence/pro03-integration-checkpoint-20261202/README.md) and [acceptance ledger](PRO-03-ACCEPTANCE.md). The immutable intake examples below retain their historical source attribution. Stable consumer SDK99 is unchanged by later evidence commits; the current consumer contracts are Pinkhacead433a and Maktabah77ca8816, with published Pinkha source composition9e189f22. Genuine selected16/14 profile and source-control evidence does not establish installed consumer/native or release acceptance.

Prepared 2026-12-02 02:12 UTC; final package evidence updated 2026-12-02 02:23 UTC. Package gates passed; production and four-application acceptance remains open.

## 1. Exact source baseline and ownership

| Item | Immutable source |
|---|---|
| Guide implementation baseline | hanlin-ai 643e795b5e7577c15095e9b1427acd92aa1c349f |
| Baseline repository tree | a2b5668e2331bd57328608e11ffa1d476b6d853f |
| HanlinExternalBridge package tree | 5e98f2cbb23712df1ebabb04f4ad84797cfd451d |
| HanlinExternalGateway service tree | ac4bb1678e611db56c6a3e90601ad97d66f7443b |
| Shared original source ancestor | f2e6b256ae7b94a0da938f30bd2998d1003fe71c |
| Final tested native source | a5fdf16430697e5e8394bc29c3395797f492fea0 |
| Published identical-source commit | [961f888fee8d309da8020b077cc46ea396dd3d99](https://github.com/davidpovarsky/hanlin-ai/commit/961f888fee8d309da8020b077cc46ea396dd3d99) |
| Integration review | [PR 24](https://github.com/davidpovarsky/hanlin-ai/pull/24) |
| Identical complete source tree | 321bd2bd63971a00d39b056f6977602604b6f2d7 |
| Native security corrections included | 5842cb9bec8447009f4cf3330a7c6a3876882058; exact full parent is recorded in the baseline Git history |

The implementation contract is [PRO-03-CONTRACTS.md](PRO-03-CONTRACTS.md). Native APIs live in [Packages/HanlinExternalBridge](../../Packages/HanlinExternalBridge); the actual service configuration and wire contract live in [the gateway README](../../Services/HanlinExternalGateway/README.md). Native wire version 1 and the MCP protocol version are separate contracts.

New [PRO-03](https://app.asana.com/0/0/1221075810967698) coordinates the unified composition, source pins and joint acceptance for [MASTER](https://app.asana.com/0/0/1221075880840442). [PRO-01](https://app.asana.com/0/0/1221089653672602) owns conversation storage, migration, shared presentation and Hanlin history. [PRO-02](https://app.asana.com/0/0/1221075583825090) owns the corpus/providers, Inspector and domain/consumer adapters.

Existing release lanes remain explicit:

- Unified Documents PRO-03 remains the final application publisher for Notebook, Pinkha and Maktabah under the [existing document integration program](https://app.asana.com/0/1219604672449660/1221023840458267).
- OTZ-PRO-03 remains the producer/owner of the next coordinated combined Debug source/build; its current [continuation task](https://app.asana.com/0/0/1221078755392467) supersedes the comment-capped prior continuation.
- The existing Hanlin PRO-03 lane retains its Hanlin/SDK release and Apple queue obligations.
- The new unified PRO-03 integrates with those owners. This document creates no separate signing lane, product pin change, App Group assignment, deployment or TestFlight publication.

## 2. Immutable intake available now

### PRO-01: source exists; full product mounting remains open

Read-only snapshot: Google /mnt/development/projects/worktrees/hanlin-unified-p1-integration-20261202, branch unified-ai/pro01-integration-20261202, HEAD 4d8777a04f4d528108f95227f9732c8b82ac3d1b, tree c64f9fc4e7ddc8b420a9c7fe055dade34638fec2.

| Source unit | Commit(s) in that integration snapshot | Intake qualification |
|---|---|---|
| SQLite package dependency | 85df999ef40cacba21c74ff7f4227b8c57da8395 | Additive prerequisite for the shared store. |
| Shared host surface | 7821f45d13814a2aab6d2c597de9f0a563ec89e8 | HostSurfaceDescriptor, per-view hanlinHostSurfaceStyle, content-profile mapping; public initializer compatibility issue below remains open in this snapshot. |
| Presentation tests | a54e3175ea3fbe3d4e1b4aa4f6a08f539a667a55 and 4d8777a04f4d528108f95227f9732c8b82ac3d1b | Native fixture/macro corrections. Source presence does not establish a passing native run. |
| Canonical shared store and migration | 2cdc577108f271963ce355897616b89ef4a47d12, 2721ccd3a62105ec4bcf754dec3a3e1d234b6db7, 4b2ef80b26b784a200cf12844b228af7c3aee008 | Scoped transactional store, host memberships separate from execution namespaces, full original execution attribution. |
| History route integration | 1c465d1cf83b5b6dca5758e0c12b8088c71ac238 | Canonical history UI/coordinator source; authenticated application mounting is a separate obligation. |

The live integration tree was dirty: a process-proof/test dependency change in Packages/HanlinAgentSDK/Package.swift and an untracked HanlinLegacyConversationExport.swift were in progress. They are outside the immutable snapshot and must receive their own owner handoff.

The history worker has a later immutable checkpoint 7641142bed70f85bf5cbfad8ce2fd5b07b496a59, recorded in evidence/hanlin-unified-p1-20261202/history/source-checks.json. It records ten authored route cases with native/device execution NOT_RUN. Compare its residual delta with the already composed 1c465d1c source before intake; the source mapping must prevent duplicate integration.

Historical finding at 4d8777a0: HanlinChatAppearance has its expanded 19-argument initializer, and HostPresentationDescriptor has its expanded nine-argument initializer. Defaults preserve ordinary calls but do not preserve references to the original 12- and seven-argument constructor declarations. The owner subsequently repaired the declarations in 5e4acbc4fcb71998a086e02e4afc9d42c0d490d3 (integrated139ed19cbf1). Its 02:17 UTC Asana handoff reports two actual typed/named constructor-reference tests passing and 44 unique presentation declarations/63 expanded cases across the recorded runs. This specific finding is closed by that owner evidence; it is not a claim that PRO-03 reran the suite.

The older mounting audit below is superseded in part by the 02:17 UTC owner checkpoint7ade787a9547a8074e6b880e3e0199c57d76ee1c, which adds optional HanlinSharedHistoryInstallationFactory mounts, original rich export and scoped restoration. The owner explicitly says this is not final release intake. Its store run compiled but exposed 20 initialization issues in 26 tests, with a source fix underway; typography consumers and app/history qualification remain active. Required actual product integration still includes:

- Install an authenticated, scene-scoped coordinator in the full Hanlin scene and embedded HanlinWorkspaceView; the newer optional installation factory still requires the actual authenticated host renderer/session mapping.
- Map the verified account/workspace into the canonical store. Legacy local-personal-library/swiftdata defaults are not cross-app identity evidence.
- Resolve a canonical conversation UUID into the original transcript renderer and live Session without creating a second writable ChatRecords history.
- Drain and persistently fence every legacy writer before publishing migration completion. migratedConversationIDs is a presentation projection, not the write fence.
- Admit continuation/first-send through original host authority, atomically joining membership with the message and stable operation ID.
- Validate source navigation against a trusted app/account/workspace registration and current access. Historical references cannot restore grants.

### PRO-02: clean Kit candidate; consumer mounting still needs a pinned handoff

Read-only snapshot: Google /mnt/development/projects/worktrees/torah-pro02-delivery-20261202, branch pro02/torah-integration-20261202, clean HEAD 88add2d51614cb444f1a96e0714f4676a07f93c5, tree 649b42380c5f6b8eca50281c8267f09aa911f33a.

Its sequence contains Inspector integration 3bbc604ba3c7247509106ed2479bd590a07acf6e, corpus/providers 82d65d69d27c1c26f6a3a895d73a949aca1ab19d, same-file read locks fd03a69c7287c20d998a008598f42394e0b327fa, and exact citation/same-corpus routing fix 88add2d5. This is a reviewable immutable source candidate.

The owner transfer receipt at /mnt/development/projects/evidence/torah-pro02-20261202/kit-source-transfer.json records a 471,040-byte Package.swift/Sources/Tests archive with SHA-256 b3a01848e778b02188d511303fa80b2c657db32a74719397c3eea759c1776880. That initial receipt is transfer provenance. The 02:13 UTC P2 handoff later reports 40 actual new native methods passed (22 corpus/registry, eight interprocess lease, ten AI lifecycle) on the same source tree, log SHA-25613dbeea0a2a34ffb4e57779dc1d23d51a985575e207da470e728683ab11f8038. Published Kit968893c1eb902b7a78e227cb6df9aa26980f96f2 has the identical649b4238 tree. These owner results are reused without duplicate tests; consumer and device gates remain open.

Relevant public seams:

- TorahInspectorHostActions.ai accepts TorahInspectorAICapability. Use the extensible Binding<TorahStudyToolID> surface; the legacy closed enum cannot represent the AI tool.
- TorahInspectorAICapability takes a String id, an onContextRetired(UUID) callback and a host ViewBuilder receiving TorahInspectorAIContext. Mount the original Hanlin chat in the existing Inspector Sheet.
- TorahInspectorAIContext supplies focus, repository, id, isCurrent and validate(). It conveys source identity, not execution permission. The host also checks its session, document/revision, tool policy and consent before effects and after awaits.
- Retirement on source/tool changes, hide/peek, capability replacement, inactive scene or unmount is one-way for that mount. The callback requests cancellation; the host remains responsible for awaiting drain.
- TorahCorpusAccess and TorahProviderRegistry adapt the original providers/installers. Preserve the original Otzaria/.locks order and same-file writer locking; do not nest an old exclusive-lock query wrapper inside the new shared lease.
- Zayit supplies search over Otzaria. Quotations come from the actual text provider and exact edition/profile/generation/segment, not from search snippets.

The current corpus layout is group.com.davidpovarsky.itorah / Otzaria, including seforim.db, the Zayit index and original installation metadata. There is no private-directory fallback for shared corpus acceptance. Signed entitlement/profile access and one real installed generation across apps remain gates.

This inspection did not establish a new immutable Notebook/Pinkha/Maktabah consumer release or bridge mounting handoff. Git ownership protection blocked metadata inspection of the individual Notebook/Pinkha/corpus worktrees; no exception was added. The readable Maktabah consumer tree was clean at 4e7262920401d3cc8766b116f854404f45bf0f63, an existing Reader/Library integration baseline. Keep PRO-02's active consumer owners responsible for the new adapters, app IDs, palette/typography, authenticated session factories and dependency pins.

## 3. Native composition: use the original authority

Construct one HanlinExternalHostBridge and HanlinExternalBridgeClient per native scene. Inject the SAME original HanlinHostIntegration and HanlinHostDispatcher used by the embedded AI for that host. No second tool registry, permission loop or domain writer is created by this package.

The following factory uses the actual public interfaces at the baseline:

~~~swift
import Foundation
import HanlinHostContracts
import HanlinAgentCore
import HanlinExternalBridge

func makeExternalClient(
    host: any HanlinHostIntegration,
    dispatcher: HanlinHostDispatcher,
    credentials: any HanlinBridgeCredentialProvider,
    gatewayOrigin: URL,
    device: HanlinBridgeDeviceIdentity
) throws -> HanlinExternalBridgeClient {
    let adapter = HanlinExternalHostBridge(
        host: host, dispatcher: dispatcher
    )
    let transport = try HanlinBridgeHTTPTransport(
        gatewayURL: gatewayOrigin, credentials: credentials
    )
    return HanlinExternalBridgeClient(
        bridge: adapter, transport: transport, device: device
    )
}
~~~

gatewayOrigin is the deployment's exact HTTPS origin, with no path, userinfo, query or fragment. The transport resolves credentials for that origin's /mcp resource. device.deviceID must match the issuer's device_id, and the session namespace app must match app_id. deviceName and appName are display labels.

The host supplies the actual SessionProvider:

~~~swift
func startVisibleScene(
    client: HanlinExternalBridgeClient,
    makeFreshActivation: @escaping HanlinExternalBridgeClient.SessionProvider
) async {
    await client.start(sessionProvider: makeFreshActivation)
    await client.setAvailability(.visible)
}
~~~

makeFreshActivation is an application integration requirement. Each invocation must obtain a newly issued, dedicated external HanlinHostSession from the authenticated original host. Use the canonical conversation's existing UUID as conversationID, while session.id is fresh and distinct from the embedded AI session. Validate current context/generation again on reconnect; the original host changes generation when authority changes. Preserve original app/account/workspace/space and receipt namespaces.

Return HanlinExternalActivation(session:access:), with HanlinExternalAccess bound to that exact session, an explicit finite expiry and a narrow allowedAliases set. Selection opt-in and write opt-in default to false. A session with selectionReferences requires explicit selection access; a missing grant cannot be repaired by silently changing context.

External write opt-in only opens the outer bridge boundary. Original native consent, current selection/document scope, revision/CAS, cancellation and durable mutation receipts still decide the effect. An MCP client never constructs a host context or adopts an old grant.

Use the original durable journal for uncertain effects. A lost acknowledgement, timeout or cancellation is not proof of rollback. The bridge and gateway never automatically execute the operation again. An operator must inspect the original app's receipt before initiating a genuinely new operation.

## 4. Scene lifecycle, iPad windows and state

Feed actual scene visibility and protected-data availability into setAvailability:

| Host observation | Bridge action |
|---|---|
| This scene is visible and authorized | .visible |
| This scene remains visibly available but is temporarily inactive | .foregroundInactive, only when visibility/protection is positively known |
| Scene becomes hidden/backgrounded | .background |
| Device locks or protected data is unavailable | .locked |
| Account, workspace, document, selection, grant or catalog changes | Revoke/change original authority first, then await contextChanged(); the provider must issue fresh authority |
| User disconnects | await disconnect() |
| User revokes the linked credential | try await disconnect(revokeCredentials: true) |

Do not map every generic inactive event to foregroundInactive. Source-context retirement in an Inspector must also invalidate the affected original host session. Each visible iPad window owns its own client, scene identity and route; connection status in one window grants nothing to another.

Suspension removes local route authority before asynchronous cleanup. A remote lease can remain visible to the gateway briefly until revoke or expiry, but the native bridge must reject old work. Resume runs the provider again; it does not replay persisted sessions or pending mutations.

Consume client.states() in a scene-owned task and publish its snapshots on the MainActor. Cancel that observation on unmount. A stream's termination is observation cleanup; the host must still drive actual lifecycle invalidation.

The gateway heartbeat is a lease mechanism. It does not confer iPadOS background execution. No indefinite background polling, hidden-screen activity or guaranteed operation after suspension is promised. Apple documents per-scene lifecycle and bounded background execution in [Managing your app's life cycle](https://developer.apple.com/documentation/uikit/managing-your-app-s-life-cycle) and [Extending your app's background execution time](https://developer.apple.com/documentation/uikit/extending-your-app-s-background-execution-time).

## 5. OAuth, Keychain and the remaining identity seam

The native client implements authorization-code PKCE S256, state/issuer/callback validation, bounded token responses, expiry, rotating refresh credentials and revocation. It does not discover or create a trusted issuer.

HanlinBridgeOAuthConfiguration requires the deployment's validated HTTPS issuer, authorizationEndpoint, tokenEndpoint, revocationEndpoint, redirectURI and resource, plus clientID, expectedSubject and scopes. The exact resource must equal the gateway origin plus /mcp. The baseline requires HTTPS redirects; a custom URL scheme is not an accepted shortcut. Endpoint URLs contain no userinfo, query or fragment. requiresAuthorizationResponseIssuer defaults to true.

Create and retain one Keychain store/credential actor per app-account slot and reuse it across that account's scene clients:

~~~swift
func makeCredentials(
    configuration: HanlinBridgeOAuthConfiguration,
    keychainService: String,
    verify: @escaping HanlinBridgeOAuthIdentityVerifier
) throws -> HanlinBridgeOAuthClient {
    let store = try HanlinBridgeKeychainTokenStore(
        service: keychainService,
        account: configuration.expectedSubject
    )
    return try HanlinBridgeOAuthClient(
        configuration: configuration,
        tokenStore: store,
        identityVerifier: verify
    )
}
~~~

The Keychain account here is the issuer subject. It is distinct from the gateway's canonical account_id unless the real identity contract explicitly says otherwise. The service string must isolate the app, issuer/client and resource slot. Retain the actor instead of constructing competing stores for each window. Credentials use WhenUnlockedThisDeviceOnly, are not synchronized and are not stored in App Groups.

Two host-supplied closures are essential:

1. HanlinBridgeOAuthAuthorizationSession receives authorizationURL and exactRedirectURI and returns the received callback URL. Present the system authentication session from the current authorized scene, retain it until completion, handle task cancellation and enforce the registered HTTPS return path. Call oauth.authorize(using:) only after an explicit user connect action. The package does not include the app's browser presentation or associated-domain setup.
2. HanlinBridgeOAuthIdentityVerifier receives an access token and resource, and returns HanlinBridgeOAuthVerifiedIdentity only after the existing trusted authority verifies issuer, subject and resource. Parsing unsigned JWT claims is insufficient. The mobile application must never contain the gateway's confidential introspection secret.

The deployed authority must also bind the native host's authenticated account/workspace to the exact gateway account_id/tenant_id/sub. Email, a display label, a restored UUID and an App Group are not account-linking proof. The gateway requires those identity fields to match between a client and route.

No verified shared RFC 7662 Hanlin issuer/account mapping was established from the inspected GSD/Lorvex sources. Actual issuer provisioning/configuration and a trusted verifier endpoint or existing provider integration remain open. Do not substitute fixture credentials, a local password store or a newly invented issuer.

accessToken(for:) never opens UI. A failed/unknown refresh cannot be replayed as though no rotation happened. Revocation makes local credentials unusable before remote work; if remote revocation fails, report that result and retain the protected retry state. Do not erase that uncertainty or log tokens/provider response bodies.

## 6. Mount the supplied UI and wire real callbacks

The host owns presentation and its scene observation model. Mount HanlinBridgeStatusStrip(snapshot:appearance:openSettings:) in normal layout above content. It reserves a 44-point button row for a three-pixel visual line. It is not a content overlay.

The strip derives visibility from a connected/busy snapshot and a live lease. Its expiry render hides it even if no subsequent state update arrives. Animation respects Reduce Motion. Pass the host's existing semantic colors through HanlinBridgeAppearance; P1 surface tokens can supply those colors after the presentation handoff is integrated.

Keep HanlinBridgeSettingsButton(openSettings:) in an existing toolbar/menu independently of strip visibility. The same openSettings action presents HanlinBridgeSettingsView(snapshot:scope:appearance:actions:) through the host's normal navigation. Display scope uses HanlinBridgeScopeDisplay; its labels are not authorization identifiers.

Wire HanlinBridgeSettingsActions as follows:

| Callback | Host responsibility |
|---|---|
| connect | Explicit system OAuth authorization when needed, then start with the real SessionProvider. |
| disconnect | Await client.disconnect(); observe the resulting state. |
| retry | Retry from current credentials and freshly admitted host authority; authorization failures require explicit login. |
| revoke | Await client.disconnect(revokeCredentials: true) and report remote revocation failure honestly. |
| requestSelectionAccess(Bool) | Ask/change the original local grant, invalidate the old session, and call contextChanged(). |
| requestWriteAccess(Bool) | Ask/change original write eligibility without manufacturing consent; invalidate/reissue authority and retain per-operation native consent. |

The controls do not optimistically set permissions. Only a new authoritative snapshot changes the displayed opt-ins. Inspect settings in each of the four applications with RTL, Dynamic Type, Reduce Motion, keyboard/pointer and narrow multitasking layouts. UI unit predicates are not evidence that product roots mount these views.

Inside TorahInspectorKit, compose the original Hanlin transcript/composer in its existing AI capability slot and keep source navigation in the existing Sheet. Do not create a second conversation store or fetch private source text during view evaluation. Retired source contexts must stop effect admission even if the native scene remains visible.

## 7. Gateway admission and first real-client run

The authoritative launch variables, introspection response schema and endpoint payloads are in the [gateway README](../../Services/HanlinExternalGateway/README.md). Keep deployment configuration in the established secret store. The production entry requires real introspection credentials, binds loopback only, and expects the approved TLS reverse proxy to preserve the public Host. Forwarded headers confer no authority.

The current service uses the official MCP server 2.4.0 SDK, modern MCP 2026-07-28 and the SDK's stateless legacy compatibility path. The native app uses authenticated outbound /v1/devices calls. No inbound iPad listener or native shell endpoint is involved.

Production scopes are hanlin.device for the bound native app/device, hanlin.tools.read for client discovery/read calls, and additional hanlin.tools.write for outer write eligibility. The native token requires device_id and app_id. Match sub, tenant_id and account_id across both sides and validate token activity before pending result delivery.

Wire-v1 bounds now agree: 64 tools per route, 128 KiB arguments and a 512 KiB outer envelope. Native dispatch caps original output at 64 KiB; the serialized bridge result is capped at 192 KiB with at most 16 content entries, below the gateway's 256 KiB result limit. The original host may impose stricter limits. The explicit deliveryUnconfirmed marker carries metadata only when no usable original receipt can be delivered; it never manufactures a receipt or proves rollback.

The smallest authentic client sequence is:

1. Configure the real public origin, issuer/resource mapping, registered redirect, canonical account link and exact signed app/device identity.
2. Connect one actual supported ChatGPT account through its available custom MCP/app setup flow; retain the actual negotiated protocol/discovery receipt.
3. Start one visible native scene, list its actual route, and perform an authorized read through the original dispatcher.
4. Change selection or context and prove the old route/result cannot expose the old content. Reconnect with a fresh session and verify explicit selection opt-in.
5. Perform one explicitly consented revision-checked write. Verify the original native document and receipt, then retry the same request identity and prove no second mutation.
6. Exercise cancellation/uncertain delivery, revoke, hide/background, lock, termination and reconnect. Repeat with two actual iPad windows and then across Hanlin, Notebook, Pinkha and Maktabah.

Custom setup support, plan/workspace policy and mobile invocation are separate observations. Do not infer this user's entitlement or native iPad support from a generic product page. Record what the actual account/client permits. Current official references are [connecting custom MCP servers](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt) and [the ChatGPT plugin guide](https://learn.chatgpt.com/docs/plugins). Neither reference substitutes for this project's real-client run.

## 8. Acceptance snapshot and release admission

These package results were executed on exact source. The full mandatory product matrix is in [PRO-03-ACCEPTANCE.md](PRO-03-ACCEPTANCE.md); component tests do not close real-device/account/application acceptance.

| Gate | Observed evidence/status | Remaining obligation |
|---|---|---|
| Initial native package | EXECUTED_PASS at 5618db92314cd5d21309e83b7153f20a69cd6ac8; native owner reported 41 test methods. Actual Mac receipt: macOS 27 / Xcode 27 / Swift 6.4, resolve and test exit 0. | This is the pre-security-fix source. Preserve its exact method/parameterized-case accounting; apply source-impact rules before reuse. |
| Final native package/security/client gates | PASS: 54 methods, zero failures/errors/skips on a5fdf164. | [Logs, XML and source/pin receipts](evidence/native-run04/NATIVE-VALIDATION.json). Native fixtures do not establish product/device acceptance. |
| iOS compilation | PASS: arm64-apple-ios27.0-simulator, HanlinExternalBridgeUI and original dependency closure; actual Mach-O platform 7/minOS27 verified. | Compilation only; no simulator boot, app, signing or physical-device run. |
| Gateway HTTP/security | PASS: 24 real loopback HTTP tests after wire integration fixes, zero failures/skips; official MCP SDK with controlled authority/device responders. | [Raw logs/source hashes](../../Services/HanlinExternalGateway/evidence/VALIDATION.json). Production issuer/TLS and real clients remain open. |
| P1 shared history/store/presentation | Independently intaken public390234/fa813: original app29, store24 new plus five earlier scoped passes, presentation52 methods/73 cases and native search1/1 with exact input evidence. | Production shared renderer, transcript writer/store selection, fresh authenticated receiving Session and restart-safe original-writer cutover remain open; no final composed app claim. |
| P2 corpus/Inspector | Original89 scoped native methods and standalone Producer3 retain their independently intaken source evidence; source contract/foreground composition progress is recorded in the current checkpoint. | Canonical Kit and original full-root SDK admission, actual paired corpus, ordinary imports, original atomic quote receipts and signed/device evidence remain open. |
| Production OAuth/gateway | BLOCKED on verified shared issuer/account mapping and approved public deployment configuration. | Authentic PKCE/login/refresh/revocation and TLS/resource verification; no fixture-account substitution. |
| Four application integrations | Source contracts published and Pinkha exactly composed; current four-app/native/runtime acceptance remains NOT_RUN. | Close original dependency/admission and shared-history wiring, then test exact installed apps through the original dispatcher/Session/UI/store/receipt mechanisms. |
| Physical iPad/real ChatGPT | NOT_RUN in the bridge evidence reviewed here; initial preflight found no connected physical iPad. | Actual account/device, two-window visibility, lock/suspension/termination, reconnect, selection, consent and receipt evidence. |
| App Groups and signing | OPEN: initial Notebook/Pinkha installed profile inspection did not grant the required common shared group. | Match actual signed entitlements, App IDs and profiles for all participating apps/extensions. Respect the existing cancelled Apple sign-in and the active signing owner. |
| TestFlight | NOT_ADMITTED by this snapshot. | Close mandatory acceptance gates, coordinate existing release owners, archive/sign the exact admitted source, and verify distribution receipts. |

Native final evidence: [native-run04/result.json](evidence/native-run04/result.json). Historical initial evidence remains /mnt/development/projects/evidence/hanlin-external-bridge-20261202/native/run01/result.json. Source SHA and toolchain are recorded there; the guide author did not rerun it. P1 evidence root: /mnt/development/projects/evidence/hanlin-unified-p1-20261202. P2 evidence root: /mnt/development/projects/evidence/torah-pro02-20261202.

Before final pins, reconcile source handoffs by immutable commit/tree and preserve the original components and execution namespaces. Before TestFlight, the existing application release owners need the final source mapping, genuine device/client acceptance, signed App Group evidence and original native mutation/history/corpus receipts. Compilation, source transfer, synthetic boundary tests and real product acceptance remain separately recorded.


## Original main-Hanlin remote consumer candidate

[PR25](https://github.com/davidpovarsky/hanlin-ai/pull/25) adds authenticated HTTPS to the original HanlinApplicationMCP registry/selection/session route. Its host resolver, scene-native OAuth adapter, exact resource identity, lifecycle/catalog fences, complete generated graph and pending native membership are specified in [PRO-03-HANLIN-CONSUMER.md](PRO-03-HANLIN-CONSUMER.md). The source-owner handoff is [1221080217919299](https://app.asana.com/0/0/1221080217919299).

The real trusted resolver and current-account Session integration are required before account linking. The same original host integration/dispatcher remains authoritative for internal and external tools. The existing independently verified bridge package evidence remains scoped to its original input trees; new application source is not covered by those 54 tests.
