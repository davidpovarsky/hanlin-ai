# Shared Health service: H1 reads, discovery and authorization

This unit extends the existing `HanlinAppleHealthService` actor and its injected
`HKHealthStore`. It adds thirteen typed operations to the original Apple catalog,
system broker and `apple_health` native tool. It introduces no second Health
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
also checks Swift callers. All H1 operations reject resource inputs and output
URLs. Existing metric, statistics, workout, activity-summary and authorization
signatures retain their previous behavior, including ad740 validation and its
zero-versus-absence distinction. Their consumer consolidation is a separate unit.

| Catalog ID | Required payload after the broker adds `operation` | Native implementation |
| --- | --- | --- |
| `health.capabilities` | None | Current `HKHealthStore.isHealthDataAvailable`, application context and usage-description observation; no record query |
| `health.types` | None; optional exact `typeIdentifiers` and `kind` filter | Known public SDK type constants, native aggregation style, compatible units, category values and implemented operations |
| `health.authorization_status` | `typeIdentifiers` | `statusForAuthorizationRequest` and sharing status where applicable; read grants remain undisclosed |
| `health.request_authorization` | `typeIdentifiers` | Explicit `requestAuthorization(toShare: [], read:)` in an allowed foreground application context |
| `health.sources` | `typeIdentifier`, range `query` | `HKSourceQueryDescriptor` with the actual type/date/source predicate |
| `health.units` | Quantity `typeIdentifier` | Compatible typed native factories and the actual preferred-or-default unit from `preferredUnits` |
| `health.query_samples` | `typeIdentifier`, sample `query`; optional `unitID` | `HKSampleQueryDescriptor`, exact native identities and explicit caller limit |
| `health.query_changes` | `typeIdentifier`, change `query`; optional `unitID`, `anchor` | `HKAnchoredObjectQueryDescriptor`, additions/deletions and secure native continuation |
| `health.query_statistics` | Quantity `typeIdentifier`, range `query`, `statistics`; optional `unitID`, `separateBySource` | Native statistics query with aggregation-compatible options |
| `health.query_statistics_collection` | Statistics fields plus `collection` | Native calendar statistics collection and an explicit maximum returned bucket count |
| `health.read_characteristics` | Characteristic `typeIdentifiers` | Native getters for date of birth, biological sex, blood type, skin type, wheelchair use and activity move mode |
| `health.activity_summaries` | Activity `query`, explicit `calendar` | Actual summaries for inclusive calendar days; actual optional modern goal fields |
| `health.workouts` | Sample `query` | Actual workout records, native statistics, events and activity count |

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

`request_authorization` requests only the explicitly supplied read types. Its
sharing request set is always empty in H1. The broker requires the original
`canPresentUI` context, and the service checks application/usage-description and
foreground state. Existing extension consumers remain no-prompt. No permission
request is synthesized for discovery or data reads.

The original broker checks schema revision, Apple API authority and the exact
operation scope before dispatch, and retains the existing Health capability
check. The existing personal-host capability policy is unchanged; this unit
does not claim to create per-capability denial in a context that already grants
`all`. H2 must review existing write/effect semantics before exposing mutations.

If cancellation arrives after the native authorization call has completed, the
typed result preserves `requestCompleted` and returns
`cancelledAfterAuthorizationCompleted`. The observed review status is explicitly
labelled `beforeRequest`; it is never relabelled as a read grant. The original
native tool marks this result incomplete while preserving the response. Actual
prompt completion/cancellation acceptance remains a separate native gate.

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
App target membership, manifests, Health entitlements, usage strings and native
queue admission remain PRO-03 work. H2 writes/own deletions, H3 WorkoutKit plans,
and H4 original consumer consolidation are separate reviewed units and are not
exposed by H1.
