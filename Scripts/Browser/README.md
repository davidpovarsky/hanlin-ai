# Hanlin Browser page adapter candidate

This directory adds a small Node adapter for a **page already owned by the original Hanlin Host**. It consumes the original Browser03 request bytes and emits its result envelope. It starts no browser, service, agent, dispatcher, persistent session store, or permission store.

The companion pilot is restricted to the committed synthetic fixture. This is a development candidate: the JavaScript callback boundary is **not yet connected to the Swift Host**, and no production Browser or Native UI acceptance is claimed.

## Source and dependencies

- Original adapter parent: `3ef963d26b718128738a3d13817b4ca29a5dcf74`; the V5 product adoption preserves this adapter history.
- Original Core contract: [acd21025](https://github.com/davidpovarsky/hanlin-ai/commit/acd21025e56c6404302dbb18df561605a6c97e06), `Packages/HanlinAgentSDK/Sources/HanlinHostContracts/HanlinBrowserContracts.swift`, blob `9c649a557729a6e724ae34321ff1747672f378fc`.
- V5 adopts that original contract, byte for byte, into `HanlinHostContracts`. It also adopts the unchanged original contract fixtures from `0abf247fceaa912123e13f018536ed7ee1fefabe`, blob `d0b43927b5cce0ba9dbeeaf0887fd2795097c207`. The original adapter parent did not contain these two files.
- Pilot: `playwright-core@1.66.0-alpha-2026-12-10`, the exact dependency from the earlier MCP 0.0.87 review. Chromium revision 1259 / version 160.0.8195.19. See `upstream-manifest.json`.
- Unit tests use Node's built-in test runner and require no Playwright installation. They were run with Node 24.24.0.

The contract adoption adds value types to the existing Swift module. It does not register an available Browser tool or bind the JavaScript callbacks to the Host. Runtime, renderer, Safari routing, package pins, build workflows and signing configuration remain unchanged.

## Boundary offered to the original Host

Construct `HanlinPlaywrightPageAdapter` with an existing Playwright `Page`, the trusted Browser scope, exact allowed origins, and a trusted binding with three callbacks:

| Callback | Required responsibility |
| --- | --- |
| `withInvocation(request, originalBytes, environment, perform)` | Atomically reserve the original invocation and validate one-use, exact-action consent before calling `perform` at most once. Await it and retain the original owner's reservation through cancellation and drain. Returning without admission is denial. The callback is closed when the invocation returns. |
| `isCurrent(environment)` | Return synchronous `true` only while the exact session, run, account, workspace, scene, generation, and agent-control authority are current. A Promise does not confer authority. |
| `cancel(request, environment)` | Cancel the original owned operation, stop only its owned resources as required, and resolve after cancellation has drained. Do not release an uncertain invocation early. |

These callback names are a **new JavaScript integration seam**, not existing Swift SDK methods. The production binding still needs implementation by the original Host/Runtime path. The fixture's in-memory authority is private test scaffolding and must not be used as a production authorization service.

Call `execute(originalUTF8Bytes, { signal })`; it returns `{ result, wire, effectState }`. `wire` is the existing Browser03 result shape. `effectState` is a local sidecar for the original Host's reconciliation; it is not an added Browser03 wire field. A completed click/fill/navigation/scroll remains `uncertain`, because Playwright completion cannot prove a downstream write committed exactly once.

### Original cancellation envelope

The trusted Host can call `await adapter.cancel(originalCancellationUTF8Bytes)` using exactly Core03's `HanlinBrowserCancellationRequest`: `schemaVersion`, `id`, `scope`, and `actionRequestID`. This adds no endpoint, transport, registry, permission grant, or cancellation acknowledgement wire. The envelope is intent and correlation; only the original Host may expose or call this boundary under its existing authority.

The method binds the full original scope and action ID to the adapter's one currently active operation, after initial scope admission. UUID spelling follows Swift UUID identity; other identity strings remain byte exact. Foreign, idle, initially refused and late requests fail with `resultMismatch` before Host cancellation. A cancellation cannot follow a later operation on the same adapter. Repeated matching intents admitted before final input closure and the existing AbortSignal path share one original `host.cancel` call and wait for that same operation and its cancellation to finish. Original-scope cancellation remains usable after live authority has been revoked; it grants no new page authority.

Retired handles are released while cancellation is still accepted. The adapter then synchronously detaches the typed cancellation target, timeout and AbortSignal listener, waits for the final original Host cancellation promise, and only then releases the active operation and its admitted cancellation callers. New intents after this input closure are rejected even if the existing drain is still pending.

If original Host cancellation throws or rejects, `cancel()` rejects with `unresolvedWrite`, and `execute()` also returns an `unresolvedWrite` failure. A dispatched effect stays `uncertain`. The instance is fenced against further execution and must be retired/reconciled by the original Host. The adapter does not close, replace, or claim clean physical closure of Host-owned resources. Its `dispose()` still detaches only adapter resources.

The caller must handle a thrown `BrowserAdapterError` for undecodable/oversized input, conflicting execution, or an envelope that cannot fit the output bound. Once a valid admitted envelope exists, operation failures use the original typed failure shape. Raw exception text is not returned.

## Admission and data boundaries

The parser accepts only schema 1 and the original `read`, `navigate`, `select`, `scroll`, and `fill` shapes. Unknown keys, arbitrary code, caller-provided selectors, duplicate JSON keys, excessive nesting, unsafe integer deadlines, and non-HTTP(S)/credential-bearing URLs are refused. UUID spelling is normalized only for identity comparisons; namespace and object strings remain byte exact.

All non-read actions need original consent correlation and Host admission. Origin admission defaults to deny. Reads revalidate authority after asynchronous operations and again immediately before result serialization. Navigations invalidate observed element references, even when the URL is unchanged. Actions retain concrete element handles, compare target metadata after actionability checks, and refuse changed or detached nodes.

The fixed observation program omits form values, contenteditable areas, marked sensitive regions, known password/credential/OTP/payment hints, and labels containing sensitive descendants or sensitive associated-label text. It imposes explicit input, output, text, label, node, element, and step bounds.

**This is not a general secret classifier or a network sandbox.** Unmarked text can contain sensitive information; labels and URLs can contain private information. The original Host must admit only an appropriate nonsensitive page context. Login, MFA, passwords, tokens, and other secrets stay in trusted host UI/native storage. No credentials, cookies, stored profiles, downloads, uploads, or file APIs are exposed by this adapter.

An origin list does not isolate subresources, redirects, popups, workers, or all browser networking. The Host must supply the original network boundary and prevent external effects before handing in the page. The fixture runner fulfills only its own fixed pages in memory and aborts other page requests.

There is also a **remaining target-stability requirement**: Playwright's action can auto-wait after the adapter's final target inspection. A page script could mutate that same node inside this interval. The original Host must ensure the consent target/DOM remains stable for the entire dispatch, or reject that context. This candidate must not be enabled for arbitrary dynamic third-party pages on the strength of the metadata checks alone.

`dispose()` releases adapter handles/listeners only. Browser/context/page ownership remains with the original Host. Cancellation never means rollback. In-flight work and original cancellation are joined before the adapter reports completion; a broken Host cancellation implementation can therefore block completion rather than falsely release ownership.

## Focused checks

From the repository root:

```sh
node --test Scripts/Browser/Tests/page-adapter.test.mjs
```

The 25 baseline tests cover wire compatibility in the supported subset, default denial, scope identity, consent correlation, hostile/ambiguous envelopes, sensitive labels, stale references, changing targets, asynchronous revocation, late/duplicate admission callbacks, cancellation/drain, effect uncertainty, bounds, and handle ownership. Their recorded PASS belongs to commit `9cbdc19068afc087171bce94bba8b75fe533e5f2`. They use Page/Element doubles; they do **not** prove a real Chromium session or Swift integration.

The cancellation successor has a separate focused command:

```sh
node --test Scripts/Browser/Tests/cancellation-adapter.test.mjs
```

All 10 new tests passed. They exercise the original envelope, complete scope binding, duplicate/late cancellation, initial refusal, revocation, drain joining and failed-drain fencing, including cancellation during delayed handle disposal, using controlled Host/Page doubles. See `Evidence/2026-12-14-cancellation.json` and `Evidence/cancellation-tests.txt`. The baseline 25 tests and 9 accepted Chromium fixtures were not replayed: their exact original receipts, source/test/runner/fixture hashes and limitations remain preserved. This successor adds no browser operation or launch change and does not promote the prior runtime result to proof of the new cancellation entry point.

### Unicode wire repair (V5)

The observation prefix now counts each Unicode scalar once and replaces only lone UTF-16 surrogates with U+FFFD in display text and labels. Each replacement counts as three UTF-8 bytes; astral scalars are never split. Valid composed and decomposed spelling remains byte exact. Request identities, URLs, consent, Host admission, cancellation and browser launch behavior are unchanged.

The original prefix repeatedly encoded shorter strings and could emit escaped lone surrogates that the original Swift decoder rejects. The repair is linear in the inspected prefix. The focused regression command is:

```sh
node --test --test-name-pattern='^unicode|^observation collection' Scripts/Browser/Tests/page-adapter.test.mjs
```

On Node 24.22.0, the four new cases first produced **2 FAIL / 2 PASS** on unchanged `38afe571`. The repaired source passed **5/5** selected tests: the four new cases plus the existing observation bounds test. The 25 original baseline tests, 10 cancellation tests and accepted Chromium pilot were not replayed or reattributed.

A separate finite codec probe compiled the **unmodified original** Core03 `acd21025` Browser and HostContext sources with their original HanlinPlatformContracts closure on the new Mac1 (M4, Swift 6.4 / Xcode 27.0). All **8/8 assertions passed**: two malformed baseline outputs were rejected by the actual `HanlinBrowserActionResult` decoder, two valid baseline controls and all four repaired outputs decoded with exact text/label UTF-8 bytes, request/scope correlation and the original canonical output limit. This is native codec evidence, not a connected Host transport, Chromium run or application acceptance. The raw Node/native results, exact original closure hashes, synthetic wire cases and finite probe sources are retained in `Evidence/2026-12-14-unicode.json`.

### Original Core03 contract adoption (V5)

The original contract and its original fixtures now live in the canonical `Packages/HanlinAgentSDK` source/test directories. Both files retain their upstream Git blob identities. No new dispatcher, registration, permission store, browser producer, transport or launch policy is added.

The original fixtures passed **11/11 test methods, covering 37 invocations**, on Mac2 with Swift 6.4 / Xcode 27.0. The isolated SwiftPM source closure included all 19 current `HanlinHostContracts` source files, all 34 `HanlinPlatformContracts` source files and its schema resource from product `aeba9183`, plus the two original Browser files. All 56 source/resource blobs were verified on both staging and execution hosts. The subsequent product changes through `6e631518` leave this complete closure byte-identical, so the same evidence applies without replay.

This checks versioned envelopes, original session/context correlation, exact encoded bytes, URL shape, unique element identities, cancellation intent and encoded-size bounds against the current canonical module. It does not exercise the full application package graph, a running browser, consent enforcement or physical cancellation. The test process exited 0 in 17.35 seconds; the isolated workspace occupied about 140 MiB. The source closure, actual command, harness manifest, complete test output and post-run verification are retained in `Evidence/2026-12-14-contract-adoption.json`.

The optional runner requires an existing exact core package and existing executable; it has no download/install fallback:

```sh
node Scripts/Browser/run-fixture-pilot.mjs \
  --playwright-module=/absolute/path/to/playwright-core-package \
  --chromium=/absolute/path/to/original/chromium-executable \
  --evidence=/absolute/path/to/new-evidence-directory
```

It always requests `chromiumSandbox: true`, a fresh nonpersistent context, denied downloads, blocked service workers, no permissions, and the fixed synthetic fixture origin. It accepts no arbitrary website URL. There are no custom sandbox-disabling launch flags or changes to an installed user profile. Playwright's documented [launch option](https://playwright.dev/docs/api/class-browsertype#browser-type-launch-option-chromium-sandbox) is explicit because its default is false.

The nine real-browser checks cover opening/reading the fixture, a denied click, consented input/click/status/result, navigation invalidation, denied origin, manual-control denial, foreign-account denial, and cancellation of held local navigation. All nine passed on the unchanged pinned Mac arm64 browser. This demonstrates the owned fixture only, with a test Host binding.

## Observed validation and remaining gates

`Evidence/2026-12-14-validation.json` records source hashes, exact upstream inputs, and the distinction below. `Evidence/unit-tests.txt` is the observed final source-test output.

- **Source: 25/25 PASS**, no skipped tests.
- **Linux real-browser pilot: BLOCKED_BROWSER_LAUNCH**, zero fixture tests. Exact pinned core integrity passed; original cached Chromium reports 160.0.8195.19. Sandbox-enabled launch failed with `No usable sandbox!`. The failed process exited and was absent at a later read. No OS/sandbox setting was changed.
- The Linux attempt used the earlier source hashes recorded in its receipt. The later review fixes are unit-tested successors; the blocked launch is not relabeled a runtime test of those successors.
- **Mac fixture pilot: 9/9 PASS**, `PASS_OWNED_FIXTURE_ONLY`, on commit `9cbdc190` before the cancellation successor. Runner duration 1,855 ms; observed wrapper duration 2,318 ms. Peak sampled aggregate RSS was 817,760 KiB (about 0.78 GiB); this is a short observation, not a performance acceptance or reservation. The browser closed and all nine observed owned PIDs were absent afterward. Launch options explicitly enabled the Chromium sandbox and the actual upstream launch line contained no `--no-sandbox` flag.
- The first Mac runtime attempt passed four checks and then failed: a settled stale-target refusal incorrectly called the fixture Host's cancellation and closed its page. The successor distinguishes settled pre-dispatch refusals from unfinished work or dispatched effects, with a regression test. `Evidence/mac-pilot01-failed.json` preserves that failure; `Evidence/mac-pilot02-passed.json` records the successful successor. No failed receipt is overwritten.
- **Mac distribution signing remains unaccepted.** The original pinned arm64 ZIP matched the official byte count and MD5; its SHA-256 is recorded. The unchanged app failed `codesign --verify --deep --strict`; the original archive itself has no CodeResources entries and the executable displays an ad-hoc linker signature. This is an upstream packaging observation, not evidence of extraction damage. The original pilot criteria did not require a release signature. Gatekeeper remained enabled, quarantine attributes were absent without modification, and the unchanged executable's `--version` and development fixture launch succeeded. No signing, quarantine, Gatekeeper, or OS setting was changed. GPU/sandbox-extension warnings were retained in the raw logs despite the fixture passing.
- Production Host binding, Browser04 authority, stable-target enforcement, end-to-end Browser/Native UI, physical devices, performance acceptance, and release acceptance remain open. The original Core03 value types and fixtures are now adopted; this does not establish live Host integration.

The original Playwright LICENSE/NOTICE and Chromium third-party notices must accompany any later redistribution. This source change redistributes neither package nor binary. A version/MD5 match alone is not full Chromium provenance or distribution-license acceptance.
