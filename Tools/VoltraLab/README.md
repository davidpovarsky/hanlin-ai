# Voltra renderer laboratory — Hanlin (2026-12-14)

Experimental source slice only. NOT wired to the shipped app, SDK tool dispatcher, Apple widget target or APNs provider. No new gateway, token registry, service, permission system or MiniApp engine. The existing Hanlin PR88 and iTorahPush PR2 remain authoritative for native lifecycle and delivery.

## Reproduce
Node 24.22.0 / npm 11.19.1; npm ci --ignore-scripts --no-audit --no-fund; configure ITORAH_PUSH_ROOT as described below, then npm test. Original server package @use-voltra/ios-server 2.8.0 and exact transitive overrides with integrity lock. Upstream source inspection pinned to callstackincubator/voltra c87a56cd47bd493a80b18b22b081e129eade841e (MIT). Original skill at https://github.com/callstackincubator/voltra/tree/c87a56cd47bd493a80b18b22b081e129eade841e/skills/voltra ; staged upstream checkout on GCP, not active in Hanlin.

## Verified on Google Cloud development-server
Actual npm test, 12/12 passing, 0 failed or skipped. Real upstream server renderer, Hebrew, 8 native region keys, all four existing Hanlin state layouts, timer conversion and expired state, bounded custom component tree, unsupported fields/components, limits, complete APNs fixture budget, original widget renderer and Brotli roundtrip. One representative offline Hebrew progress state: original data-only state 160 bytes; Voltra raw UI JSON 1056 bytes; compressed 312 bytes; Voltra content-state 433 bytes. Not a native latency or throughput claim. Richer representation costs more than the fixed data-only state even after compression.

Tested Git blob IDs: package.json b801ac7c76f7f2c7484cd496b3c5570dd4ee173a; package-lock.json e35f1ecd05becab779608061a54e35b7ae86be8d; adapter.cjs def3f5d92b4f946a1423b70a98705c301e0fb1ea; adapter.test.cjs a60db4d368c826128c4bae1fb452a4372fe16715.

## Remaining gates
Candidate consumes plain JSON and constructs allowed Voltra components in trusted code. No agent JSX, arbitrary URLs/actions/raw props or code. The host must enforce authorization and identity. State validation now delegates to the original pinned iTorahPush validator as described below, including its past-deadline, Unicode and wire-size rules. Installation authorization and delivery integration remain separate gates. Never forward raw agent data or Voltra content-state through the current native-only schema. VoltraAttributes/uiJsonData is a separate Apple wire type; existing HanlinAgentLiveActivityAttributes cannot decode it. Any future route requires explicit installed renderer capability and canonical broker integration, no extra service and no silent fallback or duplicate starts. Native renderer/SDK registration, AppIntents/deep links, token observers, consent/registry/delivery wiring, Android, screenshots, device APNs, full build, signing and release NOT_RUN. PRO-03 integration owner to review.

Asana: 1221457176792772, parent 1220918048685221. Bases: Hanlin 6dc4a799731fa95471faaf1d81b3031df3324b75, iTorahPush aaa2e36ce5ce6eff91fb55017ffa26e82cc51881.

## Canonical state admission — V5

The duplicated Hanlin state validator has been removed. The pure renderer now exports `createRenderer({validateState})`; the trusted host supplies its synchronous canonical validator. Missing validation is an error. Agent JSON cannot supply this callback. The Voltra-only presentation-tree bounds remain local to this adapter.

For the offline lab, `lab-renderer.cjs` binds the original iTorahPush `validate_state` from commit `aaa2e36ce5ce6eff91fb55017ffa26e82cc51881`. Set `ITORAH_PUSH_ROOT` to a trusted checkout of that revision before running `npm test` or `node compare-fixtures.cjs`. The two imported source files must match `canonical-validator.lock.json` at binding and again before every invocation. The trusted host keeps this checkout stable during the synchronous call. No iTorahPush implementation is copied into this repository.

The lab bridge runs the original validator with isolated Python, a five-second timeout and bounded input/output. It returns a detached JSON state. Missing source, a changed source hash, a missing interpreter, malformed Unicode and invalid state all fail closed. It imports validation definitions only; it creates no registry/database, starts no service, reads no credentials and calls no APNs provider. This subprocess bridge is lab tooling; the renderer itself remains independent of Python/process APIs.

Focused verification: 20/20 Node tests passed against the actual pinned Python validator and upstream Voltra renderer. This reexecutes the 12 affected adapter cases and adds eight boundary/integration cases. The four common comparison fixtures retain identical parsed output. Exact source hashes and raw results are recorded in `canonical-validation-receipt.json` and `canonical-validation-results.txt`.

Canonical state admission is a prerequisite for rendering, not installation authorization, consent or delivery. The existing native wire and Voltra wire remain distinct. This change does not mount a native renderer, register the skill, activate a provider or claim device delivery.

Review follow-up: a single source-drift case first validates a clean copied checkout, then changes its validator source and requires refusal before the changed module can be imported. Its result is recorded separately from the original 20-case receipt.
