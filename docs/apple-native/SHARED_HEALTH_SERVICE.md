# Shared Health service: reads, explicit authorization and supported sample mutations

This unit extends the existing `HanlinAppleHealthService` actor and its injected
`HKHealthStore`. H1 adds thirteen typed read/discovery/authorization operations;
H2 adds supported sample writes and exact app-owned deletion for fifteen total
operations in the original Apple catalog, system broker and `apple_health`
native tool. H1 remains an independently frozen source commit; H2 is a separate
reviewed source unit. This implementation introduces no second Health
store, dispatcher, capability authority, permission UI or result registry.

The source implementation targets iOS 27, matching the original Platform target.
Portable request/result types and static catalog schemas remain available to
other Platform consumers; live catalog discovery explicitly reports the Health
implementation as unsupported on other operating systems. A supported type is
not proof that a device, account or store can return its data.

## Public entry points

```swift
public actor HanlinAppleHealthService {
    public static let shared: HanlinAppleHealthService
    public init(store: HKHealthStore = .init())
    public nonisolated static func capabilities() -> HanlinHealthCapabilities
    public typealias ProgressHandler = @Sendable (HanlinHealthProgress) async -> Void
    public func execute(
        _ request: HanlinHealthRequest,
        input: HanlinAppleResourceInput? = nil,
        outputURL: URL? = nil,
        progress: ProgressHandler? = nil
    ) async throws -> HanlinHealthResult
}
```

`HanlinHealthRequest(operation:)` supports typed Swift construction and
`HanlinHealthRequest.decode(_:)` implements the strict JSON wire form. `validate()`
also checks Swift callers. All shared Health operations reject resource inputs and output
URLs. Existing metric, statistics, workout, activity-summary and authorization
signatures retain their previous behavior, including ad740 validation and its
zero-versus-absence distinction. Their consumer consolidation is a separate unit.

| Catalog ID | Required payload after the broker adds `operation` | Native implementation |
| --- | --- | --- |
| `health.capabilities` | None | Current `HKHealthStore.isHealthDataAvailable`, application context and usage-description observation; no record query |
| `health.types` | None; optional exact `typeIdentifiers` and `kind` filter | Known public SDK type constants, native aggregation style, compatible units, category values and implemented operations |
| `health.authorization_status` | At least one nonempty `typeIdentifiers` read set or `writeTypeIdentifiers` sharing set | `statusForAuthorizationRequest` with exactly those sets, and actual current sharing status where applicable; read grants remain undisclosed |
| `health.request_authorization` | The same explicit read/sharing type sets | Explicit `requestAuthorization(toShare:read:)` in an allowed foreground application context |
| `health.sources` | `typeIdentifier`, range `query` | `HKSourceQueryDescriptor` with the actual type/date/source predicate |
| `health.units` | Quantity `typeIdentifier` | Compatible typed native factories and the actual preferred-or-default unit from `preferredUnits` |
| `health.query_samples` | `typeIdentifier`, sample `query`; optional `unitID` | `HKSampleQueryDescriptor`, exact native identities and explicit caller limit |
| `health.query_changes` | `typeIdentifier`, change `query`; optional `unitID`, `anchor` | `HKAnchoredObjectQueryDescriptor`, additions/deletions and secure native continuation |
| `health.query_statistics` | Quantity `typeIdentifier`, range `query`, `statistics`; optional `unitID`, `separateBySource` | Native statistics query with aggregation-compatible options |
| `health.query_statistics_collection` | Statistics fields plus `collection` | Native calendar statistics collection and an explicit maximum returned bucket count |
| `health.read_characteristics` | Characteristic `typeIdentifiers` | Native getters for date of birth, biological sex, blood type, skin type, wheelchair use and activity move mode |
| `health.activity_summaries` | Activity `query`, explicit `calendar` | Actual summaries for inclusive calendar days; actual optional modern goal fields |
| `health.workouts` | Sample `query` | Actual workout records, native statistics, events and activity count |
| `health.write_samples` | Nonempty `samples`; optional correlation-only `requestID` | Validated native quantity/category constructors followed by original store `save(_:withCompletion:)`; actual completion receipt |
| `health.delete_own_samples` | Exact supported `typeIdentifier`, nonempty distinct `sampleIDs`; optional correlation-only `requestID` | Resolve exact UUIDs AND the current app's actual source, verify every record, then delete with the same native type/UUID/source predicate |

The known type table contains 121 quantity identifiers, 71 category identifiers,
6 characteristic identifiers, workout and activity-summary types, taken from the
installed iPhoneOS 27 headers. Unknown caller strings are rejected before any
nonfailable native type constructor. Category codes retain native values and
names. Clinical records, correlations, ECG, medications, detailed series, state
of mind, routes and live workout sessions are not represented as scalar samples.
Workouts return their actual available statistics and events; they do not claim
to return detailed workout activities, routes or a WorkoutKit plan.

## Authorization and caller authority

New typed reads do not request authorization implicitly. Authorization review
status, sharing status, availability and record visibility are different facts.
Every result reports `readAuthorization: "notDisclosed"`. An empty query, a source
miss, a preferred unit, `unnecessary` review status or a completed native prompt
does not establish read permission.

In H1, `request_authorization` requests only explicit read types. H2 preserves
that input and adds optional `writeTypeIdentifiers`; callers may request reads,
supported writes, or both. The two request sets and result fields remain
distinct. `requestedSharingTypeIdentifiers` records a request, not a grant.
The broker requires the original
`canPresentUI` context, and the service checks application/usage-description and
foreground state. Read requests require `NSHealthShareUsageDescription`; sharing
requests require `NSHealthUpdateUsageDescription`. Existing extension consumers
remain no-prompt. No permission request is synthesized for discovery, reads,
saving or deletion. Every supported mutation independently checks the native
current `.sharingAuthorized` status for each involved type.

The original broker checks schema revision, Apple API authority and the exact
operation scope before dispatch, and retains the existing Health capability
check. The existing personal-host capability policy is unchanged; this unit
does not claim to create per-capability denial in a context that already grants
`all`. H2 retains that authority and uses the existing operation metadata
`sideEffect: "write"` and `"delete"`; it does not invent a `healthRead`/
`healthWrite` registry or treat the original `health` metadata as a native grant.
An explicit original Apple operation-ID scope continues to exclude mutation IDs
from a caller restricted to reads. Sharing status is reported as Apple's actual
`notDetermined`, `sharingDenied` or `sharingAuthorized`, separately from read
visibility. Mutation discovery remains `unknown` until request-specific native
authorization and, for deletion, ownership are observed.

If cancellation arrives after the native authorization call has completed, the
typed result preserves `requestCompleted` and returns
`cancelledAfterAuthorizationCompleted`. The observed review status is explicitly
labelled `beforeRequest`; it is never relabelled as a read grant. The original
native tool marks this result incomplete while preserving the response. Actual
prompt completion/cancellation acceptance remains a separate native gate.

## H2 supported writes and exact own-record deletion

The explicit mutation support table contains 49 quantity types: step count,
walking/running distance, active energy, basal energy, heart rate, height, body
mass, body-fat percentage, lean body mass, body-mass index and the 39 nutrition
types declared in the installed HealthKit SDK. Sleep analysis and mindful
session are the two supported category types. `health.types` advertises
`writesImplemented`, `deletionsImplemented` and the two mutation IDs only for
these types. These flags describe source support; they do not report a grant or
real-store acceptance. Apple-derived activity rings/events, workouts, clinical
objects, correlations, medications and series workflows are not exposed as
ordinary writable samples.

The additive public DTO is:

```swift
public struct HanlinHealthWriteSample: Codable, Sendable {
    public var typeIdentifier: String
    public var startDate: Date
    public var endDate: Date
    public var value: Double?
    public var unitID: HanlinHealthUnitID?
    public var categoryValue: Int?
    public var metadata: HanlinHealthWriteMetadata?
    public init(typeIdentifier: String, startDate: Date, endDate: Date,
                value: Double? = nil, unitID: HanlinHealthUnitID? = nil,
                categoryValue: Int? = nil, metadata: HanlinHealthWriteMetadata? = nil)
}
```

Quantity samples require a finite explicit `value` and compatible concrete
`unitID`; `.preferred` is not a write unit. Category samples require a known
native `categoryValue` and reject quantity fields. Dates must be finite and
ordered, native type-specific duration restrictions are checked only when the
corresponding SDK restriction flag applies, and samples before the store's
actual earliest permitted date are rejected before submission. No product
record ceiling or invented physiological value range is imposed. Further
HealthKit validation is reported through its actual native completion.

`HanlinHealthWriteMetadata` accepts only optional `wasUserEntered: Bool`,
`foodType: String` for nutrition types, and a valid `timeZoneIdentifier: String`.
It uses the corresponding native metadata constants. Caller-provided source,
device, UUID, synchronization identifier/version and arbitrary metadata keys
are rejected. In particular, the native synchronization replacement mechanism
is not exposed as supposed idempotency. A newly constructed object's UUID is a
submission identity; it becomes a confirmed saved identity only after native
save success. Unsaved samples are never used to invent a source revision.

`HanlinHealthRequest` adds optional `samples`, `sampleIDs`, `requestID` and
`writeTypeIdentifiers`; strict operation-specific decoding rejects them on
unrelated operations. The original catalog contains closed nested schemas and
the existing TypeScript generator emits the quantity/category union. Example
code uses the existing Swift service and Expo/NativeScript/agent adapters and
remains marked `sourceExample_NOT_RUN`.

Deletion accepts no date predicate, broad source selector, caller query string
or implicit “all records” option. UUID strings are validated and deduplicated
after canonicalization. The service queries the actual store using the exact
sample type, UUID set and `HKSource.default()` together. Every requested record
must resolve and retain that native source/type before the delete entry point
is called. Missing, unreadable or foreign records produce
`ownedSamplesNotResolved`; the service neither broadens the query nor infers
why an ID was unavailable. Native sharing is checked again after the awaited
preflight. The deletion call rebuilds the same exact predicate. Concurrent
external deletion can reduce the final count, so the receipt returns Apple's
aggregate count, never fabricated per-ID deletion confirmations.

Mutation catalog context metadata preserves the original shared Health
availability contract (`mainApplication` and `appIntent`). A generic
`.appExtension` Host origin cannot distinguish an App Intent extension from a
WidgetScript runtime and is not treated as a blanket native write prohibition.
The installed `HKHealthStore.h` explicitly describes read/save authorization
for apps and their extensions; only the parent's extension-authorization
handler is marked `NS_EXTENSION_UNAVAILABLE`, not the save/delete methods.
Accordingly, a caller's inability to present authorization UI does not cancel
an existing native sharing grant. Current native status and HealthKit's actual
completion govern the mutation. The original WidgetScript Health JS exports
remain read-only and unchanged in H2. The code adds no permission UI,
entitlement or application lifecycle workaround. Non-iOS runtime discovery
remains explicitly unsupported.

### Submission, cancellation and completion receipts

`HanlinHealthResult.mutationReceipt` is an additive optional
`HanlinHealthMutationReceipt`. It records the operation, fresh native-attempt
correlation ID, optional caller `requestID`, native submission/completion
timestamps, submitted save UUIDs or requested deletion UUIDs, involved type
identifiers, actual completion Boolean, native error domain/code/message,
native reported count and independently labelled confirmed outcome.

| Outcome | Meaning |
| --- | --- |
| `committed` | Native completion succeeded without an error; saving confirms the actual constructed UUIDs, deletion confirms only a consistent native aggregate count |
| `notCommitted` | Native saving reported failure; the installed `HKHealthStore.h` contract specifies an all-or-none save batch |
| `unconfirmed` | Deletion failed, or native acknowledgment was contradictory/inconsistent; the receipt preserves the observation without inventing a commit or rollback |

Pre-cancelled calls are rejected before native entry. Once submitted, the service
awaits the actual completion callback and retains it even if the task is
cancelled. It never abandons a possible effect using a cancellation timeout or
silently replays the mutation. `cancellationRequestedAfterSubmission` records
late cancellation; the enclosing status becomes `cancelledAfterSubmission`
without erasing the actual outcome. Progress-callback cancellation also retains
the receipt. `automaticRetryAllowed` is always false, and `requestID` is
correlation only: it provides no persistent idempotency or replay protection.

Deletion counts use decimal strings to preserve native integer precision across
JavaScript. Impossible negative, excessive or absent success counts are kept as
native observations but are not promoted to a confirmed deletion. The original
tool carries the complete JSON through its existing result route, marks late,
failed or unconfirmed results incomplete, and shows the native outcome using
the existing result blocks. No alternate result registry is introduced.

## Dates, sources, units and precision

Every query has explicit finite start and end instants. Wire timestamps use ISO
8601 years 0001–9999, an explicit zone, and up to native nanosecond input precision;
Foundation's ISO parser supplies the actual `Date` precision. End before start is
rejected. `strictStartDate` and `strictEndDate` retain native overlap semantics.
Each result instant carries both a display ISO string and the native epoch
`Double`, so the original host's seconds-only `Date` encoder cannot discard the
record's fractional time. The epoch is the precision-bearing value.

Sample and workout queries require a positive caller `limit`; changes also
require a limit and reject sorting. Counts must be exactly representable JSON
integers. There is no inherited 500-record ceiling. The service reads one extra
sample only for snapshot truncation detection and returns `moreAvailable` or
`exhausted`. This is not an offset pagination promise.

Sources are selected by exact native bundle identifiers or by the actual current
app source. The two selectors are mutually exclusive. Explicit identifiers are
resolved against real readable `HKSource` objects for that type; a miss throws
`sourceNotReadable` and never removes the filter or proves denied authorization.

`unitID` selects a typed native factory or an actual store preferred unit. Caller
strings are never passed to `HKUnit(from:)`. Type and quantity compatibility are
checked before conversion. Statistics use the native quantity aggregation style:
cumulative types accept sum, discrete types accept average/minimum/maximum.
Optional native values stay absent; measured zero stays zero. Metadata integer
values and native series/workout counts use decimal strings where JavaScript
numbers could lose precision. Unsupported metadata is listed in
`omittedMetadataKeys`, not stringified into invented values.

Collections require `anchorDate`, explicit calendar/time zone, positive native
interval/count and `maximumBucketCount`. Calendar intervals must advance within
the finite date domain. Native enumeration retains actual bucket boundaries,
including calendar/DST effects, and stops at the caller's output bound. Buckets
with no quantities keep absent values and `hasSamples: false`; they are not
zero-filled. Activity-summary dates use inclusive calendar days and reject
source/sample-sort/strict-bound filters which the native summary API cannot honor.

## Native change anchors

The version-1 opaque envelope contains a native `HKQueryAnchor` archive and a
deterministic exact-scope digest. Decode uses `NSSecureCoding`, permits only the
native anchor class, and rejects malformed base64, unknown envelope keys,
wrong schema, changed scope and an oversized envelope before any store query.
The envelope is bounded to 64 KiB for defensive decoding. This is a wire bound,
not a product data quota.

The scope includes the hosting application identifier, type, exact date instants,
strict bounds, sorted source identifiers/current-app-source selection, requested
unit selection and caller page limit. Changing these fields requires a fresh
query. The digest is consistency information, not a secret signature, permission
grant or new authority. Every invocation rechecks current Host scope and builds
its native predicate independently. No ephemeral key, persistent key store,
registry or arbitrary expiry is introduced.

Changes return the actual new native anchor without dropping lookahead records.
A nonempty page reports continuation `unknown`; an empty page reports `exhausted`
for that observation. Neither guarantees that future changes will not arrive.
Native changes are not a sorted snapshot cursor.

## Original callers and result route

Swift invokes the shared actor directly or the original Swift adapter. Expo and
NativeScript retain `hostServices.apple.invoke`; agent free code retains
`apple.invoke`. The existing broker now binds the Health family and advertises
the existing consumer routes. The native tool registers via the original
`AppleNativeTool.Kind.allCases` path, uses the original progress/result blocks and
stores the complete JSON through the existing result route. It has no composer.

The generic tool merges operation properties. Its Health-only query forwarding
uses the four exact catalog query shapes (`SampleQuery`, `ChangeQuery`,
`RangeQuery`, `ActivityQuery`), so a sample limit is not accidentally required for
statistics or sources. Operation-specific strict decoding remains authoritative.
Source examples are labelled `sourceExample_NOT_RUN`; calling Swift adapters in
a host test does not establish that Expo or NativeScript JavaScript code ran.

## Validation and remaining gates

The following suites are authored in their original targets. Execution must use
the immutable source commit admitted by PRO-03; no result is inferred from source
review or from the older Platform87 packet.

| Suite | Scope | Auth/store effects |
| --- | --- | --- |
| `HanlinAppleHealthContractTests` | Strict operation/nested requests, explicit limits, calendar/DST, fractional timestamps, original schemas and TypeScript generation | None |
| `HanlinAppleHealthNativeValueTests` | Actual native type/unit/category/sample values, zero/absence, metadata precision, secure anchor classes/scope, validation and pre-cancellation | No store query, prompt or writes |
| `HanlinAppleHealthMutationContractTests` | Separate read/sharing sets, quantity/category wire union, forbidden identity/metadata fields, finite dates, canonical deletion UUIDs and original effect/schema metadata | None |
| `HanlinAppleHealthMutationNativeValueTests` | Actual supported native constructors, category codes, denied sharing observations, unresolved ownership, pre-cancellation and the production completion-lifetime helper | No store query/prompt/write/delete; completion callbacks are explicitly controlled fixtures |
| `HanlinAppleHealthHostBridgeTests` | Original Swift/Expo/NativeScript/agent adapters, native tool registration, exact operation/revision/resource gates, no-UI auth denial, cancellation and receipt presentation | Availability discovery only; no permission prompt/record read |
| `HanlinAppleHealthStoreIntegrationTests` | Actual pre-existing authorized record identity, source/units/dates and native anchor continuation | Read-only, opt-in real-store fixture; no seeding or prompting |

The real-store suite requires `HANLIN_HEALTH_REAL_STORE=1`, a strict sample query
in `HANLIN_HEALTH_FIXTURE_QUERY_JSON` and independently recorded comma-separated
native UUIDs in `HANLIN_HEALTH_FIXTURE_SAMPLE_IDS`. It runs only in the admitted,
entitled original app host with that fixture already present. Its ordinary
disabled state is **NOT_RUN**, not a real-store pass. It does not establish full
statistics/source/characteristic coverage, denied/revoked permission behavior,
concurrent live-store cancellation, real authorization UI, watch delivery or JS
engine execution. Those are separate acceptance gates.

H2 adds no automatic real-store mutation fixture. Its negative Host tests carry
a second invalid-payload/type guard so a regressed Host scope/UI check cannot
accidentally reach a native mutation or prompt. A no-UI extension-origin test
expects shared unsupported-type validation rather than an invented mutation
denial. Actual saving, persisted source
identity, own-versus-foreign deletion, revocation and concurrent deletion races,
native late-cancellation acknowledgments and original JavaScript engine calls
require a separately admitted original app host with exact disposable fixtures
and explicit operation scope. No H2 native or real-data execution is inferred
from constructor or controlled callback tests. H1's frozen 51-case inventory and
H2's separate expanded inventory must not be conflated.

Source declarations were checked against the installed Xcode 27
`HealthKit.framework/Headers` and `HealthKit.swiftinterface`, plus Foundation's
installed ISO-format declarations. Their exact source/header hashes, scoped
commit, test inventory and build request belong in the PRO-02 handoff evidence.
Apple's [sourceRevision documentation](https://developer.apple.com/documentation/healthkit/hkobject/sourcerevision)
also establishes why unsaved native sample tests cannot prove a stored source:
the revision is available only after retrieval from the store. Full source
projection is therefore part of the real-store suite rather than a fabricated
native object. Apple's [activity-summary documentation](https://developer.apple.com/documentation/healthkit/hkactivitysummary)
allows local mutable summaries, so actual optional goal conversion can be tested
without saving data.
The mutation implementation additionally follows the installed
`HKHealthStore.h` save/delete ownership and completion contracts and
`HKMetadata.h` declared metadata value types. Apple's
[Health authorization status documentation](https://developer.apple.com/documentation/healthkit/hkauthorizationstatus)
describes saving authorization, which is why it never substitutes for a read
visibility claim. The SDK declares read-only types separately; only the
explicit mutation subset above is advertised.

App target membership, manifests, Health entitlements, usage strings and native
queue admission remain PRO-03 work. H2 extends the separate H1 source commit;
H3 WorkoutKit plans and H4 original consumer consolidation remain later reviewed
units and are not exposed here.


## FINAL-03 authorization availability correction

The H2 implementation from 775a2b917abd7adbd2546a830434fbff34184b17 is
retained on the P0 8d2a4ea1 baseline with its later native unit-validation
compiler correction. Discovery for `health.request_authorization` observes
both usage descriptions but treats them as alternatives: an application
with only a read purpose or only a write purpose may request its explicit
type set. The native operation still validates every actually requested
read/write purpose and type. Missing hardware, unsupported platforms and
non-application contexts never become available through this exception.
The common usage-description footer preserves these semantics without
exempting any other Health operation or unrelated requirement.

`HanlinAppleHealthAvailabilityTests` covers all four purpose combinations,
extension/headless contexts, unsupported platforms, absent hardware and
unrelated usage-description requirements. These are discovery/contract
checks; they do not establish native Health authorization or store access.
