# Voltra renderer laboratory — Hanlin (2026-12-14)

Experimental source slice only. NOT wired to the shipped app, SDK tool dispatcher, Apple widget target or APNs provider. No new gateway, token registry, service, permission system or MiniApp engine. The existing Hanlin PR88 and iTorahPush PR2 remain authoritative for native lifecycle and delivery.

## Reproduce
Node 24.22.0 / npm 11.19.1; npm ci --ignore-scripts --no-audit --no-fund; npm test. Original server package @use-voltra/ios-server 2.8.0 and exact transitive overrides with integrity lock. Upstream source inspection pinned to callstackincubator/voltra c87a56cd47bd493a80b18b22b081e129eade841e (MIT). Original skill at https://github.com/callstackincubator/voltra/tree/c87a56cd47bd493a80b18b22b081e129eade841e/skills/voltra ; staged upstream checkout on GCP, not active in Hanlin.

## Verified on Google Cloud development-server
Actual npm test, 12/12 passing, 0 failed or skipped. Real upstream server renderer, Hebrew, 8 native region keys, all four existing Hanlin state layouts, timer conversion and expired state, bounded custom component tree, unsupported fields/components, limits, complete APNs fixture budget, original widget renderer and Brotli roundtrip. One representative offline Hebrew progress state: original data-only state 160 bytes; Voltra raw UI JSON 1056 bytes; compressed 312 bytes; Voltra content-state 433 bytes. Not a native latency or throughput claim. Richer representation costs more than the fixed data-only state even after compression.

Tested Git blob IDs: package.json b801ac7c76f7f2c7484cd496b3c5570dd4ee173a; package-lock.json e35f1ecd05becab779608061a54e35b7ae86be8d; adapter.cjs def3f5d92b4f946a1423b70a98705c301e0fb1ea; adapter.test.cjs a60db4d368c826128c4bae1fb452a4372fe16715.

## Remaining gates
Candidate consumes plain JSON and constructs allowed Voltra components in trusted code. No agent JSX, arbitrary URLs/actions/raw props or code. The host must enforce authorization and identity. Candidate validation is not identical to iTorahPush's production validation: reuse its canonical validator before any provider invocation, including its past-deadline, Unicode and wire-size rules. A follow-up hardening/test attempt was blocked before execution; these edge cases remain open. Never forward raw agent data or Voltra content-state through the current native-only schema. VoltraAttributes/uiJsonData is a separate Apple wire type; existing HanlinAgentLiveActivityAttributes cannot decode it. Any future route requires explicit installed renderer capability and canonical broker integration, no extra service and no silent fallback or duplicate starts. Native renderer/SDK registration, AppIntents/deep links, token observers, consent/registry/delivery wiring, Android, screenshots, device APNs, full build, signing and release NOT_RUN. PRO-03 integration owner to review.

Asana: 1221457176792772, parent 1220918048685221. Bases: Hanlin 6dc4a799731fa95471faaf1d81b3031df3324b75, iTorahPush aaa2e36ce5ce6eff91fb55017ffa26e82cc51881.
