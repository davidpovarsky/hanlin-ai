# Current native schema and request budget fixture

## Status and source

This packet is a source-only successor of the existing Share request-file native fixture. It freezes the complete original inputs at Hanlin commit `e16e1618d059975aafb97f210b173d04c41d9c43`. **No Mac staging, dependency resolution, compiler, simulator or native test was run for this packet. Shipping production code and original tests are unchanged.**

The current candidate is `candidate04`. Its fixture contains 190 payloads. The source manifest contains 173 original source/resource files, including 160 Swift files: 104 fresh production files, 53 original source files retained as provenance for genuine reused targets, and three complete original test files. The separate fixture manifest records every byte hash and file mode.

The intended gate selects **34 authored test methods, with 59 expected expanded cases**. These are source expectations; the actual execution count is still zero. A future run must derive its count from native XML and raw invocation records.

| Original suite | Methods | Expected cases | Current status |
|---|---:|---:|---|
| HanlinPreparedRequestStorageBudgetTests | 14 | 27 | NOT_RUN |
| HanlinNativeSnippetConfirmationTests | 20 | 32 | NOT_RUN |
| HanlinSharedMiniAppRequestTests | 13 | 24 historical cases | Complete file compiled for its original Fixture; suite unselected |
| HanlinMiniAppOutputSchemaValidationTests | 5 | 8 | Separate closure; NOT_RUN |

The “NativeOutputSchema19/40” labels refer to nine new methods with 19 new cases across the native core and UI adapter, and 25 whole-file methods with 40 cases. The current fixture covers the native file's 32 cases (19 legacy plus 13 new). The adapter's eight cases require their own original TranslationUI/ShareUI closure.

## Why the original fixture needed a successor

The existing af437 fixture bound an older 87-file ScriptExtensions source cut and the request-file tests. It did not include the current quota test file, current native output-schema tests, or the new storage-budget source. Its consumer binding could not qualify the current source.

The accepted original native root manifest, SHA `31da6658fd3f0c19dc761ab365baab9d43acc0ec9f8871b4eacc1444a16f16c2`, supplies the dependency graph. Within ScriptExtensions' original dependency closure, ScriptStore is the direct consumer of MiniAppCore. Core's retained source tree differs from the current broker source, so the proposed fresh target closure is:

| Fresh original target | Whole Swift files | Reason |
|---|---:|---|
| HanlinMiniAppCore | 10 | Current broker implementation differs from the retained producer |
| HanlinScriptStore | 6 | Direct Core consumer; rebuilt against the current module |
| HanlinScriptExtensions | 88 | Current native schema, immutable request-file and quota implementation |

All 173 original source/resource payloads are byte- and mode-identical to Git. The private package keeps the original HanlinPlatform identity, original Swift 6/C++ settings, and explicit fresh target edges. The original genuine compiled dependency route remains separate and hash-bound. No placeholder engine, replacement store, extracted production method or alternate test implementation was introduced.

Four original compiled targets remain candidates for reuse: PlatformContracts, ScriptContracts, ScriptCompiler and LegacyWidgetStoreFixture. Their 27 original input files total 16,978,482 bytes. The original producer receipts and source-tree identity are preserved. Their current live bytes and native import/link compatibility still require the ordinary preparation and build gates.

## Retained archive and linkage boundary

The original 113-member archive is preserved at its original path and SHA `e8a48bbd1c54e1f7fb6244da57c16cc211abaa932aacf6e40766b43408f2666e`. **The proposed 112-member archive does not yet exist.**

The preparation successor derives from the existing a309 preparation helper and the existing 8d3 archive projection recipe. During a separately admitted preparation it will:

1. Verify the original 113-member archive and each recorded object.
2. Copy it into the new task namespace.
3. Use the original bounded `ar -d HanlinMiniAppCore.o` and `ranlib` operations.
4. Require the exact remaining 112-member set and unchanged bytes for every retained member.
5. Rehash the original archive and keep it unchanged.

The helper verifies the original cached modules, excludes Core from the new retained-module directory, and rejects any fresh Core, ScriptStore or ScriptExtensions module there. It preserves the existing framework lookup checks for shadowing.

Archive membership alone does not establish which objects the linker uses. `ARCHIVE-AND-LINK-ADMISSION.json` therefore binds ten old Core consumers that must not be pulled into this candidate, using the actual accepted native graph. The actual build link maps must establish one original dynamic host product, fresh Core/Store/Extensions, the exact allowed retained objects, and no duplicate contract metadata. Any unexpected consumer or import requires investigation before runtime admission. The older 8358 dynamic product is not an input to this new candidate.

## Resource binding correction

Peer review found three resource-bundle keys still pointing at the old af437 consumer namespace. Candidate03 relocates those three keys to the new consumer's `ReusedOriginalResources` directory. The bundle file hashes and four original e355 cache paths are unchanged.

`RESOURCE-RELOCATION.json` records every old/new key. `OPERATIONAL-PATH-AUDIT.json` checks the host, private packages and projection for stale operational references. Historical producer receipts retain their original paths. Candidate01 and candidate02 remain available to show the exact correction.

## External lookup identity

The original outer verifier1853, rather than the preparation helper, revalidates all80 recorded lookup-scope files before and after a phase. Candidate04 binds that same input map to e16 while preserving the original af437 receipt, observation time, dependency identities and all file hashes. The binding is explicitly source-only and creates no fresh observation. `EXTERNAL-LOOKUP-CONSUMER-BINDING.json` records this one-field consumer change and its annotations. A future existing-controller binding must retain `verify_external_inputs()` through `verify_cached_inputs()`; native admission remains disabled.

## Reuse of valid evidence

The actual native25 result at source371 remains valid for its own six-module macOS fixture. This packet independently matched **all 175 original source/resource inputs** to the current Git source, and separately verified its generated 2,576-byte Package.swift at SHA `c7b6d0b03eb7586c158ee754faf48959d757b64ffa0827968f5f77a502357336`.

The source manifest has 176 rows: 175 original Git files plus that generated fixture file. An initial comparison mistakenly treated the generated row as the repository root Package.swift. Both diagnostic refusals and the corrected schema-aware proof are retained. There was no product drift or native rerun.

The prior native25 actual XML/raw result is preserved, including 17 authored functions, 25 expanded executions and the original 16.6358556-second lifetime case. Its source-equivalence receipt identifies the original result/XML/raw hashes. Its macOS objects are not reused as iOS objects, and the result supplies no ScriptExtensions, ShareUI or Apple UI acceptance.

The current 32-case native file includes the original 19-case regression cohort because its Native/Rich/Store production implementation changed. Its historical 19 PASS is not carried forward to this source. The whole SharedRequest file supplies its existing fixture, but its 24 historical cases are neither selected nor claimed current-source PASS. Native25, af43711, lower19, unrelated SDK suites and the original root manifest evaluation are not scheduled again here.

## What the proposed 59-case gate can establish

The quota cases cover canonical budgets, count/byte admission, independent store instances, same-process concurrency, exact reuse, installed-package and generation boundaries, bounded existing reads, malformed/missing accounting witnesses and a real filesystem write-denial/reopen path. The production budget is one MiB of newly admitted prepared-request artifacts per installed package across generations. It does not describe whole-store retention or garbage collection.

The real chmod failure assertion must run under an unprivileged app identity and remain unchanged. Partial-initialization cases use actual persisted files; they are not an actual crashed-process test. There is no deterministic writer-race hook, so static bounded-read proof is kept distinct from runtime concurrency results.

The native cases use the original Expo/ScriptWidget runtime and durable state. They test output, identity/revision binding, cancellation, schema-byte fencing, original action authority, optional-schema legacy decoding, and validator cancellation. The shared core's injectable validation callback contract is covered; executing the original schema engine through the UI adapter remains the separate eight-case gate.

A rejected shared-core draft can be corrected in the core tests. RunSnippet's outer error handler still cancels its session, so these cases cannot establish same-session retry within Apple Shortcuts. The adapter's Int64 test deliberately seeds a typed durable value after a real JavaScript result; it makes no claim that JavaScript emitted Int64.max.

## Minimal future native plan

`PLAN.json` freezes the original command lineage, source hashes, selection, resource proposal and required evidence. `RUN_CONFIG.source-only.json` deliberately says `dispatchable: false` and `nativeBuildAuthorized: false`. It creates no new execution runner.

The future route reuses the existing current parent-reviewed Presentation/Share guardian, worker observation and lifecycle controls. Their exact phase binding and any owned-device handoff require a separate admission after the active Share metadata work. The old numerical process/headroom rule from the historical configuration is superseded by the owner's current AGENTS policy; counts remain diagnostic only.

Proposed original phase limits remain preparation90, xcodegen30, build600 and test240 seconds, with jobs1, task-local Swift driver determinism, a four-GiB whole task allocation ceiling, a current peer forecast of at least14GiB, fourGiB OS disk margin, pressure1, paired available-memory checks and zero new swapouts. These are prospective limits, not an active allocation or a claim that a host currently fits. The original cached iOS27.2/Swift6.4.2 toolchain and all input bytes must be verified on the selected host. No macOS or older-toolchain object substitution is allowed.

Preparation and build use no simulator. Test admission follows successful current product/resource/link-map inspection and a distinct owned-device lifecycle review. The two original suite selectors run together once. Every result must retain raw XML/log reconciliation, exact source/input hashes and separate product/control/NOT_RUN classification.

## Remaining acceptance outside this fixture

The adapter's eight cases need whole original TranslationUI and ShareUI plus the original schema leaf closure. Actual Shortcuts action/query metadata, Share extension IPC/file lifetime, mounted interaction and commit acknowledgment, returning the exact invocation result to the next shortcut action, physical iPhone/iPad acceptance and full consumer signing/release remain separate gates.

The historical cold notification association failures remain open. This fixture changes no SDK notification source and supplies no evidence about those failures.

## Review and provenance

Start with `candidate04/PLAN.json`, `COVERAGE.json`, `CURRENT-SOURCE-VERIFICATION.json`, `NATIVE25-CURRENT-SOURCE-EQUIVALENCE.json` and `ARCHIVE-AND-LINK-ADMISSION.json`. The original preparation adaptation is in candidate02 and the resource-only delta in candidate03. Preparation history preserves the first timed-out Git-read attempt, proof that it wrote nothing, the Git batch successor, and the schema comparison failures. The isolated worktree was checked against its base before any evidence publication.

This packet is tracked in the existing Hanlin Git repository. Parent integration and native/release ownership remain unchanged.
