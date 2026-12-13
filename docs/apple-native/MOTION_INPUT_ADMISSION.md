# Motion request transport admission

## Scope and behavior

The original shared `HanlinMotionRequest` now checks its UTF-8 transport byte count before creating `Data` or invoking the original decoder. The input remains the caller's existing Swift `String`; this does not claim that creating or bridging that string allocated no memory.

The additive `HanlinAppleMotionInputBudget` is an immutable, `Sendable`, non-`Codable` Swift value. Its standard maximum is **1,048,576 bytes**, and a trusted Swift caller may supply a different positive maximum, including one larger than the standard. There is no additional hard upper cap. JSON cannot configure this policy.

This is work admission for one serialized request. It adds no capture duration, sensor cadence, sample count, pedometer date-range, result, or paging quota. The original representable nanosecond and exact-JSON-integer validations remain unchanged.

## Original public API and explicit policy

The exact old single-argument function remains available:

```swift
public static func decode(_ json: String) throws -> HanlinMotionRequest
```

It forwards to the additive required-policy overload:

```swift
public static func decode(
    _ json: String,
    budget: HanlinAppleMotionInputBudget
) throws -> HanlinMotionRequest
```

Both old and explicit function references remain valid:

```swift
let original: (String) throws -> HanlinMotionRequest = HanlinMotionRequest.decode
let admitted: (String, HanlinAppleMotionInputBudget) throws -> HanlinMotionRequest =
    HanlinMotionRequest.decode

let policy = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: 2_097_152)
let request = try admitted(#"{"operation":"capabilities"}"#, policy)
```

The policy also exposes `validateWireByteCount(_:) throws` so an existing Host can check a known Motion request at its own earlier boundary. It first rejects a nonpositive policy, then a negative or excessive byte count. The original `HanlinAppleMotionError.invalidRequest` reasons are `invalid_input_budget` and `request_json_byte_limit`; its existing localized prefix yields `motion_invalid_input_budget` and `motion_request_json_byte_limit`.

After byte admission, the exact original sequence is retained: shared wire decoder, operation-specific object/key/null validation, then `request.validate()`. Oversized malformed JSON intentionally fails at the new boundary first. Admitted malformed or semantically invalid requests retain the original diagnostics.

## Preserved implementation and remaining Host boundary

The four operations remain `capabilities`, `authorization_status`, `query_pedometer`, and `capture`. All request properties, enums, operation keys, semantic validation, date handling, result/error/progress DTOs and native service files are unchanged. The typed request has only fixed scalar fields, so this change introduces no typed string or collection ledger.

The original `HanlinAppleMotionService`, its Sensors and Pedometer implementations, manager/channel ownership, hardware availability, permissions, foreground checks, timers, callbacks, cancellation and partial receipts remain byte-identical. No replacement manager, dispatcher, permission model or schema is introduced.

At this leaf's base, the original `HanlinSystemServicesBroker` creates its generic parameters `Data` before reaching the Motion family decoder. This leaf does **not** claim admission before that earlier Host/Tool allocation. The coordinating owner can reuse the same public standard byte validator in the original capability-qualified Host path; that integration is separate. Global composition, App/SDK producer, entitlement and native queues retain their original owners.

## Source authority and isolated scope

The original Motion service/contracts were handed off at `7fe4ebe74197bef82bf2483a2193448080ac76ff`; the original broker/tool binding handoff is `6fec1e87911b484b3ea9b8fe1e3e191980e01064`, Asana master story `1221066153486627`. The current original Contract is byte-identical to that delivered binding source: SHA-256 `00d20c5ad310c7a895f840be5ba8367605a379f47374461fdf9abe5dfb8791d7`.

Only four paths belong to this leaf: the original Contract, new InputBudget, new InputAdmissionTests and this document. Base `f8649a598216b09d0f53419b81eac648ea2ddab0`; branch `hanlin/completion-motion-input-a88b616f`.

The prewrite census, positive delivery and independent design review are recorded under `motion-input-discovery` in the existing completion evidence directory. Missing/unknown worktrees, original PRO02 Motion/Vision native queue, retained Health work and all unrelated teams remain protected. A stale report or absent process was not used to infer an owner stopped.

## New validation obligations

The new `HanlinAppleMotionInputAdmissionTests` contains **16 methods / 35 executions**:

| Obligation | Executions |
| --- | ---: |
| Nonpositive trusted policies | 3 |
| Inclusive known byte counts | 3 |
| Negative and excessive byte counts | 3 |
| Valid exact boundary | 1 |
| One extra whitespace byte | 1 |
| UTF-8 versus character count | 3 |
| Escaped Unicode transport spelling | 1 |
| Admission before malformed JSON parsing | 3 |
| Explicit policy larger than standard | 1 |
| Old exact function reference and standard boundary | 1 |
| All four original operation payloads | 4 |
| JSON cannot change policy | 3 |
| Original shape and semantic errors within admission | 5 |
| Original fractional dates | 1 |
| Caller-controlled capture/sample values | 1 |
| Unchanged direct typed scalar validation | 1 |

These tests use only the real shared request and Foundation decoder. They do not call the Motion service, construct a manager, request permission, query pedometer history, capture a sensor, access the network, or claim hardware behavior. The old Motion contract/native test sources remain unchanged and are not selected again.

At the initial source freeze, the new suite and public plain-import client are **AUTHORED_NOT_RUN**. Portable Swift grammar is a separate source check, not an Apple typecheck or native runtime result. A focused native gate must use the full original four-module dependency closure, exact source/test hashes, a distinct owned profile, and current measured process/capacity/cache admission. Actual results, source-qualified counts, preserved failures and custody are recorded in the leaf's evidence after execution. No whole-App, SDK, physical device or release acceptance follows from these component tests.

## Source-qualified acceptance — 2026-12-04 UTC

The exact tested source is **817148a5a03263a4e9760ad1eab25b0ec702a7b2**, tree **5d92b0684a71effb53dcb7795db399b69fb09c28**. The subsequent handoff changes this document only; the three Swift files remain byte-identical to that tested source.

| Gate | Actual result | Scope |
| --- | --- | --- |
| Independent full four-file source review | CLEAR | Media receipt 55cb9d3f; full original Contract inverse and nine preserved original paths |
| Original four-module macOS SwiftPM gate | PASS, 16 methods / 35 executions, zero failures or skips | Only the new input-admission suite; jobs 1; 23:10:42–23:11:58 UTC |
| Public plain-import client | PASS | Real emitted original module; old exact decode function reference and required-budget overload, with no function invocation |
| Source custody | PASS | All 246 staged files, comprising 245 original Git blobs plus the unchanged 747-byte component package |
| Product and raw custody | PASS | 24 raw/source artifacts rehashed on GCP; 53 original product files retained on Mac2, 96,605,723 regular bytes |

The native job is job_d8eb8ee96bd1; its original log has SHA-256 8becc599cb513f235fc32d3f9c1b7b6f3005c3a43025c356cb8f9a5c3f561949. The result receipt has SHA-256 ea3d8889fc22b77d5ab1d285c9f129751738c938370e9d60926a185b3f27bdb4. The public-client job is job_ab550ce543dc, result SHA-256 96ba3add9a29d61b664e0c2ddf3d08a0afe234688293651a70d54d355866f7a7; its source imports the public module without a test-only import.

Both phases verified zero source drift. Their original PIDs were observed absent during final custody, and the two owned workspace/cache locks were acquired and released after completion. The actual entry observation recorded 50,608,955,392 free disk bytes, 45% reported free memory, pressure level 1 and 402 available UID process slots. This observation qualified one bounded jobs-1 phase; it was not a blanket rule about unrelated jobs or future capacity.

Authoritative evidence is under /mnt/development/projects/evidence/hanlin-completion-a88b616f/motion-input:

- SOURCE-FROZEN-03.json, REVIEW-BUNDLE-03.json, SOURCE-03.diff and GRAMMAR-02.json preserve the source freeze.
- final-custody-07/source817/SOURCE_MANIFEST.json maps every original Git source and the package. Manifest SHA-256: 4720e3b06c70a20e0a747d95b03592ff0099934e801ab297fa5371ddc8f47124.
- final-custody-07/native/NATIVE-RESULT-05.json and its adjacent original log retain the actual method names and expanded case counts.
- final-custody-07/native/PUBLIC-CLIENT-RESULT-06.json retains the exact public typecheck command and module search path.
- final-custody-07/native/REQUIRED-PRODUCTS-07.json records the closed original products. They remain at /Users/m1/caches/managed/derived/a55a61a1e38225f27d12e6a2/swift-motion-input/out/Products/Debug; no products were copied to GCP or deleted.
- GCP-FINAL-CUSTODY-07.json and final-custody-07/{RAW-MANIFEST-07,FINAL-CUSTODY-07,CUSTODY-RELEASE-07}.json retain source/raw hashes, original absolute lock paths and the verified release.

No native test failed in this focused source gate. Earlier unrelated failures and original Motion/Vision queues remain untouched. The old Motion cohorts were not selected. This cross-platform raw-decoder-only change did not require another iOS build; no sensor, pedometer query, permission prompt, device capture, whole-App, SDK-producer or release acceptance is claimed. The earlier Host allocation boundary described above remains the coordinating owner's separate integration.
