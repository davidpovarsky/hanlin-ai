# PRO-03 execution and acceptance ledger

## Outcome

The shared external bridge, native OAuth/lifecycle/UI package and authenticated MCP gateway are implemented and published for review. Their focused package gates passed. **The full four-application and release acceptance is BLOCKED.** No production gateway endpoint, real ChatGPT connection, installed four-app candidate or TestFlight delivery is claimed.

Review: [coherent PR26](https://github.com/davidpovarsky/hanlin-ai/pull/26), [original bridge PR24](https://github.com/davidpovarsky/hanlin-ai/pull/24), [HTTPS consumer PR25](https://github.com/davidpovarsky/hanlin-ai/pull/25)

Task: [PRO-03](https://app.asana.com/0/0/1221075810967698)  
Program: [MASTER](https://app.asana.com/0/0/1221075880840442)

## Original bridge source and custody

| Item | Immutable identity |
|---|---|
| Tested Google source | a5fdf16430697e5e8394bc29c3395797f492fea0 |
| Published source | 961f888fee8d309da8020b077cc46ea396dd3d99 |
| Identical complete Git tree | 321bd2bd63971a00d39b056f6977602604b6f2d7 |
| Native bridge package tree | d730f90e3b260303287fbb16999b2b10028d8368 |
| Original AgentSDK package tree | edc841df0824a315596532302c3b7f62e632d8b6 |
| Original Platform package tree | 646605449ced5f9261769d809477c7d339dffd47 |
| Original six-pin dependency lock SHA-256 | 543da4b8e9fe589c8d071fa3599d30034cb39bd57e839ba6130f754cdad701ca |
| Native manifest SHA-256, 708 Git blobs checked before/after | da168829e62f1a292906beedab79cc9670a1c1d569960883a574b2a168273ad6 |

GitHub publication used the connected Git object API because neither Google nor Mac had an authorized HTTPS push credential. Its commit metadata differs; the complete tree equality above proves source identity. The first published parent was the then-remote 947706c8104e1f396af5c3d860f411c59d39e96d. It preserves the already selected original predecessor changes fff10162 and f2e6b256. The existing integration branch subsequently advertised f2e6b256; final publication joins that already selected base as a parent without changing the tested production files. No force update is used.

Later documentation/evidence commits preserve the three tested package trees. Do not infer additional application qualification from that source equality.

## Original bridge executed gates

| Check | Actual result and denominator | Evidence |
|---|---|---|
| macOS Swift package | PASS, **54 test methods**, zero failures/errors/skips; parameterized methods are counted once | [Swift Testing XML](evidence/native-run04/macos-tests-swift-testing.xml), [log](evidence/native-run04/macos-tests.log) |
| Native method breakdown | 11 UI + 14 OAuth + 16 original dispatcher/host boundary + eight security race + five client lifecycle methods | [Native validation summary](evidence/native-run04/NATIVE-VALIDATION.json) |
| iOS target compilation | PASS, arm64-apple-ios27.0-simulator, HanlinExternalBridgeUI and original dependency closure; exit 0 | [Build log](evidence/native-run04/ios-simulator-build.log), [Mach-O/module platform proof](evidence/native-run04/ios-artifact-platform.json) |
| Compiler/dependencies | Xcode 27.0 (27A266a), Swift 6.4; all 708 source blobs and six original pins unchanged | [Runner result](evidence/native-run04/result.json) |
| Gateway HTTP/security | PASS, **24 tests**, zero failures/cancellations/skips; official server SDK 2.4.0 over actual loopback HTTP with controlled identity/device fixtures | [Gateway validation](../../Services/HanlinExternalGateway/evidence/VALIDATION.json), [raw log](../../Services/HanlinExternalGateway/evidence/integration-test-04.txt), [tested source hashes](../../Services/HanlinExternalGateway/evidence/integration-test-04-sources.json) |
| Production dependency audit | Zero vulnerabilities reported by the recorded npm audit; this is a dated dependency report | [Audit receipt](../../Services/HanlinExternalGateway/evidence/dependency-audit.json) |
| Unconfigured production startup | PASS: missing required configuration exits before a listener starts | [Startup receipt](../../Services/HanlinExternalGateway/evidence/production-startup-check.json) |
| Encrypted evidence archive | PASS: 41,091 bytes offloaded and restored; all nine bundle member hashes verified; no local retirement | [Custody summary](evidence/native-run04/ARCHIVE-SUMMARY.json) |
| Source/evidence transfer | Final Mac logs/XML/result/platform proof copied to Google with matching SHA-256 | [Transfer receipt](evidence/native-run04/transfer-receipt.json) |

The iOS operation was a compilation. No simulator was booted, and no application, device, signing, archive-for-distribution or upload test is included in that result.

Earlier evidence is retained: the initial native source passed 41 methods, the first security revision passed 49, and the first expanded client suite exposed a Swift Testing assertion-macro compilation error. The test-only correction precomputes throwing expressions without weakening assertions; final source passed 54. Gateway attempts preserve the initial oversized-upload response failure and its correction. These historical attempts are not added to the final denominator.

## Implemented safety and behavior

The original host and its existing dispatcher remain the single tool execution authority. The bridge adds a dedicated external session per scene/reconnection, preserves the canonical conversation ID and original namespace, and requires finite local access, current context/catalog, selection/write opt-in, original consent and revision enforcement.

Independent review found and corrected stale cached-result access, catalog revocation during delivery, concurrent request reservation, cleanup affecting a successor session, old lease publication, negative acknowledgements and overlapping credential revocation. Deterministic continuation barriers exercise those interleavings. Request/route/session/epoch fences prevent stale continuations from restoring a live-looking connection or removing a successor operation.

OAuth uses PKCE S256, state/issuer/resource/subject validation, a trusted identity-verifier callback and Keychain storage. Refresh consumption is fenced before the network request; unknown rotation is not replayed. The application must provide the actual system-browser presentation and trusted account link.

The gateway authenticates and revalidates resource/account/device scope, requires explicit route choice, bounds inputs/outputs, rejects malformed schemas/duplicate JSON keys, and reserves delivery durably. It stores keyed receipt/effect metadata without business payloads or bearer tokens. An unconfirmed delivery is metadata only; it never invents a native receipt or proves rollback. A later actual receipt can reconcile status without replaying the operation or redelivering private content.

Shared UI consists of a lease-driven three-pixel gradient within a 44-point accessible row, actual client/tool metadata, native settings and English/Hebrew strings. Offline/expired state hides the active strip; settings remain discoverable. Reduce Motion disables busy motion. Product visual/accessibility acceptance is still required.

## Mandatory P3-A01–A12 product matrix

Statuses below describe each **whole acceptance criterion**, not its component-test subset.

| Criterion | Status | Available evidence | Exact remaining admission |
|---|---|---|---|
| A01 Real remote ChatGPT discovery/read | BLOCKED | Authenticated MCP SDK HTTP boundary passes | Verified production issuer/account link, approved HTTPS endpoint and actual supported account/client connection |
| A02 Real Hanlin main, same host tool/receipt | NOT_RUN | Actual MAIN mount and original HTTPS MCP29/66 simulator gate are implemented/passed; real host authority remains unconfigured | Qualify the new MAIN mount and demonstrate the actual configured host result/receipt |
| A03 Embedded/external identical registry | NOT_RUN | Original dispatcher is injected; focused internal/external fixture test passes | Verify embedded and external paths in the actual participating hosts |
| A04 Consented adjacent-UI write/CAS refusal | NOT_RUN | Consent, opt-in, revision and single-execution component tests pass | Actual native editor/UI effect, consent presentation and durable receipt |
| A05 Denial/cancel/revoke/account/device/space isolation | NOT_RUN | Native and HTTP security regressions pass | Repeat on signed installed apps and real identity/account boundaries |
| A06 Replay/timeout/reconnect uncertainty | NOT_RUN | Durable gateway replay/restart and native race/client tests pass | Real host journal, lost connection and observed native effect reconciliation |
| A07 Real iPad side-by-side/multiwindow | BLOCKED | Source has per-scene routes | Physical authorized iPad; real visible windows/context changes |
| A08 Hidden/lock/termination/network/reconnect | BLOCKED | Client/background/late-response and lease tests pass | Physical iPad lifecycle/network tests; honest offline and fresh authority on resume |
| A09 Strip/settings/accessibility/layout | NOT_RUN | 11 original UI tests/iOS compile pass; same host scene/chrome has actual four-root source mounts, with new MAIN7/9 pending | Mount in all hosts; visual safe-area/RTL/narrow/light/dark/VoiceOver/Reduce Motion checks |
| A10 P1/P2 conversation/corpus matrix | BLOCKED | Immutable source intake and API gaps documented | Completed owner handoffs; canonical history/migration and one actual shared corpus installation |
| A11 Complete security acceptance | BLOCKED | 24 HTTP tests, OAuth/native checks, source review, limits and audit evidence | Production TLS/issuer/account linking, actual injection/scope and operational security review |
| A12 Four signed apps/App Groups/QA/TestFlight | BLOCKED | Mac toolchain/distribution identity inspected | Common signed groups/profiles, four exact candidates, migration/rollback/device QA and release-owner admission |

No P3 child is marked complete merely because source code or package tests exist.

## Blocking dependencies and ownership

1. **Identity and deployed gateway.** The inspected existing GSD/Lorvex authorization is bound to those services. No verified shared Hanlin RFC 7662 issuer/account mapping was found. Required protected configuration is documented in the gateway README. Use the existing secret store and authenticated identity source; do not put confidential introspection credentials in apps or chat.
2. **Actual device and ChatGPT.** Mac device inventory showed no physical iPad attached. The user's actual ChatGPT entitlement/client support has not been exercised. Web setup guidance alone does not prove or disprove installed mobile support. Record the actual client result.
3. **Shared signing groups.** Installed Notebook/Pinkha profiles did not grant the required common shared group. Resolve App IDs, profiles and signed entitlements through the existing signing owner. A previously cancelled Apple sign-in has not been reopened.
4. **PRO-01 product cutover.** Final390234db/fa813 source and actual original-app22+7/search1/1 receipts have been independently intaken. Store24 distinct new and presentation52methods/73cases remain scoped to their actual runs. Actual verified principal/container, canonical SQLite renderer/fresh receiving-scene Session and durable old-writer cutover are still required. The current original conversation view reads local SwiftData rows and is not a shared-store renderer.
5. **PRO-02 consumers.** Actual71 distinct new component methods are intaken: Kit40, Hanlin13, Notebook12 and original reader/absence6. The real original-iOS binary/corpus case is explicitly skipped. Original host-scene glue, three consumer root mounts and checked native retirement are source-integrated; P2 owns its eight-method focused gate. Original facade/materializer closure, actual account/session factories, coherent final SDK pins and installed paired corpus remain open.
6. **Release authority.** Unified Documents PRO-03 retains Notebook/Pinkha/Maktabah publication; OTZ-PRO-03 retains the combined Debug candidate; the existing Hanlin release lane retains its product queue. New unified PRO-03 coordinates the final composition. No competing candidate or TestFlight upload was started.

See [the integration/operator guide](PRO-03-INTEGRATION.md) for actual public API usage, callbacks, source inventory and the smallest real-client acceptance sequence.


## Original main HTTPS MCP and current program successor

The original application's remote HTTPS consumer is in [PR25](https://github.com/davidpovarsky/hanlin-ai/pull/25). Its actual original-app gate is now **PASS:29 methods/66 expanded cases, zero failures or skips**, at exact1eeee5528a1107b862daa79a899ca2faf826066b. Original Xcode app/test compilation and execution completed successfully on iOS27.2 Simulator; root independently verified all expected IDs,710source/test inputs,261packet members and ten unchanged locks. Full logs/xcresults and both earlier zero-test failures are retained. Encrypted offload plus fresh restore verified all262archive members.

See [the public original evidence index](evidence/pro03-mcp-native-20261202/README.md), [source composition and corrections](PRO-03-PROGRAM-COMPOSITION.md) and [verified P1/P2 intake](PRO-03-VERIFIED-INTAKE-20261202.md).

[PR26](https://github.com/davidpovarsky/hanlin-ai/pull/26) publishes the coherent W2/P1/P2/P3/H6 source. The prior full generator/check131targets/706inputs is independently verified. Later H6, actual MAIN mount and original shared-executor closure need final regeneration and affected native gates. The bounded H6 component plan selects82methods/95declared cases; app catalog5/5 and MAIN7/9 are separate. Earlier unchanged executed paths are reused, not recounted as new runs.

A concrete remote-consent gap is under correction in the original shared executor/controller: consent must be tied to the admitted verified principal, exact remote configuration and session generation, then rechecked before dispatch. The earlier MCP29 PASS does not qualify this later change.

No whole-product criterion is closed by these component successes. Real identity/Session activation, deployed HTTPS, common signed groups/profiles, physical iPad, installed corpus, four-app/ChatGPT E2E and TestFlight remain open.
