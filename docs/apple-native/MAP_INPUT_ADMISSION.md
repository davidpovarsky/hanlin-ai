# Original Maps request input admission

## Scope and source

This five-file change starts at `0e1473b5f199d76efb9a8e766b10d27985f43985`.
It extends the original `HanlinMapOperationRequest` and `HanlinAppleMapsService`
with caller-controlled work admission, one trusted Swift policy, focused
regression tests, and this document. APPLE-NATIVE-TOOLS-01 is Asana task
`1221037513886596`, under master `1221037595047730`.

The original MapKit delivery is `190b0bafa3dfa512e898c5c12fa5655fd960fcce`,
an ancestor of this base. Its two original blobs are
`1e61edc9f80b225e6449f1c36af3eeb4e01d59f4` and
`7ad051e94b0c803ac447b838b63b03eba39bab27`. The independent historical
delivery copy `b3467f849711cc61d48bfc934c88a0ea3d48802c` has those same two
blobs. No existing MapKit engine, snapshot producer, native renderer, or
presentation implementation is replaced.

## Admission and unchanged behavior

The original decoder allocated `Data(json.utf8)` before a request-work bound.
The typed validator encoded the complete DTO before examining collection and
string work. Native category mapping and the original `Set(resultTypes)`
could therefore process unbounded caller-owned arrays.

`HanlinAppleMapInputBudget` is immutable, Sendable and deliberately not Codable.
Only a trusted native Swift caller supplies it. The standard work ceilings are
64 MiB of request JSON, 1 MiB per UTF-8 string, 8 MiB of aggregate string work, and
65,536 collection elements. Callers can provide another positive finite policy;
request JSON cannot change it. These are transport and processing budgets,
not quotas on returned places, routes, radius, date, duration, region, or paging.

Admission now follows this order:

1. Validate the trusted policy and actual raw UTF-8 count before creating Data.
2. Preserve the original Foundation wire validation and decoder.
3. Before typed encoding, any array walk, trim or Set, count categories,
   excludedCategories and resultTypes against one remaining-element budget.
4. Charge query, regionPriority, transport and name, then each occurrence in all
   three arrays, against per-value and shared UTF-8 work. Repeated values consume
   work on each occurrence; no collection is flattened or deduplicated.
5. Encode with the original JSONEncoder and check its actual encoded count
   before invoking the unchanged shared wire validator and semantic body.

The encoded-byte check concerns that original encoder's actual bytes, including
escaping. It is distinct from the initial raw-JSON count. Raw JSON still uses the
original decoder under the wire bound; this change does not claim a pre-decoder
array-count guard and does not add another parser.

The six operations remain search, nearby, directions, eta, categories and
map_url. Existing accepted keys, nullable behavior, nil versus empty collections,
duplicate entries and order, explicit false, coordinate/region ranges, date
validation, native MapKit maximum radius, transport behavior, category table,
error meanings within admitted work, result mapping and official Maps URLs stay
unchanged. Duplicate resultTypes do not acquire a maximum-three rule.

The shared `HanlinAppleWireRequest`, all result DTOs, the scalar types and enum
request-key table are byte-identical to the base. Native MainActor ownership,
request cancellation, MKLocalSearch, MKDirections, geometry/ETA projection and
URLComponents construction remain the original implementations.

## Public entrypoints and policy forwarding

The existing public signatures remain callable, including function references:

- `HanlinMapOperationRequest.decode(_:)` and `validate()`.
- `HanlinAppleMapsService.execute(_:)`.
- `HanlinAppleMapsService.searchNative(_:)`.
- `HanlinAppleMapsService.mapsURL(_:)`.

Each retains standard-policy behavior and forwards to an overload with a
required `inputBudget: HanlinAppleMapInputBudget` argument. An explicitly
provided policy follows decode into validate, and execute into searchNative or
mapsURL without resetting to standard. Cancellation remains the first operation
in the original asynchronous native bodies.

The public `HanlinAppleMapInputBudget.standard.validateWireByteCount(_:)`
method is available to the original Host for known Maps envelopes. Generic
Host/Tool parsing, capability authority, catalog registration, SDK consumers,
UI and localization remain separately owned; this leaf does not edit them.

## Focused verification

The new `HanlinAppleMapInputAdmissionTests` contains **20 methods / 39 planned
executions**. These cover invalid policy, exact and over-limit UTF-8 wire/text
boundaries, all seven variable string sites, aggregate collection admission
before text or encoding, repeated-value accounting, encoded-byte boundaries,
trusted relaxed-policy forwarding, API references, untrusted JSON policy keys,
nil/empty/null/false preservation, duplicate result types, unchanged numeric
product semantics, and subtraction overflow boundaries without huge allocation.

The suite exercises only original request values and production admission.
No CLLocationManager, MapKit search or directions call, permission prompt,
network request, openMaps action, simulator UI or native Map result is created.
A plain public-import client covers the request and policy APIs. The existing
iOS-only service and its six old/new function references are compiled by the
separate original full four-module generic iOS build-for-testing; that build
does not execute these native methods.

At source freeze, the new runtime cases, public client and iOS build are
**NOT_RUN**. Portable Swift parsing and whole-file inverse checks establish
source and grammar only. Each actual gate must record its own final source,
original full closure, toolchain, command, resource/UID admission, workspace/cache
ownership and result. No job count is inferred from another phase.

The existing `HanlinAppleMapTests.swift` blob
`8cfeab418407cc77346b4c727dc6118353f6fa65` remains unchanged and is not selected
for this focused gate. The historical 190b component receipt is preserved as
historical aggregate evidence, not relabeled as a fresh Maps-specific pass.
Original native presentation, App, SDK producer, physical-device and live-network
acceptance remain separate.

Evidence root:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/map-input`.
Ownership and original delivered-source proof:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/map-input-discovery`.

## Verified source closure — 4 December 2026

The tested source is `9a5f1042a976ae7118b5e9da707d25c6f55387d6`.
This documentation-only successor preserves all four tested Swift files exactly.
The original complete four-module component closure contains **241 files**:
240 Git source/test/resource files plus the unchanged original Package.swift.
Manifest SHA-256:
`68a068214fb3ce8d6fb417c4abaf42f283f85657019109e21266368654ad688c`.

Actual, separately qualified results:

- **macOS SwiftPM: 20 methods / 39 executions PASS**, zero failed or skipped cases.
  `job_c50c06b9070e`, 19:20:20–19:21:37 UTC, actual `--jobs 1`.
  All 241 source hashes remained unchanged.
- **Plain public import: PASS**, original request function references and the
  explicit trusted-budget API, 19:22:39–19:22:44 UTC. No runtime call or manager.
- **Generic iOS Simulator arm64 build-for-testing: PASS**, original full modules
  including the iOS-only MapKit service and six old/new native function
  references, 19:23:04–19:24:27 UTC. `job_68484d410020`, actual `-jobs 1`,
  **zero runtime executions**, no simulator acquisition. The actual SDK/toolchain
  and complete command are retained in BFT-RESULT-01.json.

The first `job_20dbfcd83c48` attempt timed out while collecting process
observations, before Swift was launched: **zero tests**, not a source or native
test failure. Its exception and released-lock proof remain in
RUNNER-QUALIFICATION-02.json and OWN-LOCK-RELEASE-01.json. A fresh actual process
probe completed, the exact source/cache locks were proved free, and a new
qualified runner used a bounded 45-second process query. The agent-added fixed
32-process threshold was removed; admission recorded actual kernel/inherited
limits, current process use, jobs1 demand, memory, swap and disk. No OS limits,
foreign jobs, processes, devices or source assertions were changed.

Independent full source review is recorded in VISION-PEER-9A5F-01.json:
`866ffe35e51df7e5c2da5b61c7bec743285b40199220aba0edbbc8dd8e4d2682`.
It recovered both complete original source files through the inverse diff and
preserved shared wire/result/native tails and the old Maps suite.

Final custody rehashed all 241 source files and all **97 required product
entries (209,138,412 file bytes)**. Own native/build supervisor and child PIDs were
absent; all owned workspace/cache phase locks were reacquired and released.
Original products and xcresult remain on Mac2. Thirty-five raw/source/metadata
artifacts (1,033,083 bytes) were copied to GCP and independently rehashed, with
zero mismatches. No build products were duplicated into the low-space GCP store.

Durable receipts under `map-input/raw-custody-07`:

| Evidence | SHA-256 |
| --- | --- |
| native/NATIVE-RESULT-02.json | f5beb18bd2d1d3c5abd8333edc518a5d633e31bf2538805bf9bf6f10082e0f49 |
| native/native-map-input-9a5f1042-02.log | b21a7ff485cdf4f29a38127c774c1a8794c71622f57f9697a75681bf6b5ad141 |
| native/PUBLIC-CLIENT-RESULT-01.json | 6b5a20c5b93cde198275f2a2fd7c4e9be8d6ab6f9fb9b8b2096705ec55e766b2 |
| ios/BFT-RESULT-01.json | a1ca39daf337487ff39f27e2f3bb4a808c0b3897baf65c69e889adf74e91e81d |
| native/FINAL-CUSTODY-06.json | 76966debb4845b656a98306b6b0fce877827a94ea6db5dbdbc1d52b9844de649 |
| native/FINAL-PHASE-RELEASE-06.json | 1421b40e971e85198fa7ee414454e7060dafc9cdcbca63a079c04c45675b9427 |
| GCP-CUSTODY-07.json | 6e17ef0b595b3fa0d57cd27ab639c8f10890a0d4386c9895c9d5747fb1850eae |

These component results do not establish App, SDK producer, physical-device,
permission, live search/directions, native UI or release acceptance. Original
owners retain those gates. No old Maps cohort was selected or rerun.
