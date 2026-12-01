# Shared HealthKit query semantics

## Scope and callers

This unit corrects `HanlinAppleHealthService` in `HanlinScriptDeviceServices`, the
original shared native service used by `HanlinScriptingPlatform` and its runtime
health loaders. It preserves every public service signature and the existing
`HanlinScriptHealthMetric`, quantity, statistics, workout, and activity-summary
contracts. It does not add a dispatcher, store, catalog, or authorization model.

The separate application `HealthTool` in `AI_HLY/Services/ChatServices/HealthServices.swift`
is not migrated by this unit. Full HealthKit type discovery, arbitrary samples,
sources, preferred-unit queries, owned-data write/delete workflows, WorkoutKit,
and the remaining Apple Native wave 4 capabilities still require their own work.

## Result and validation rules

| Operation | Contract |
| --- | --- |
| `sum` | Cumulative metrics only. A real native zero remains zero. Missing statistics or a missing sum throws the existing `HanlinAppleDeviceServiceError.noData(.health)`. |
| `statistics` | Validates each requested option against the native quantity type's `aggregationStyle`. The existing optional result remains `nil` when no requested quantity is present. |
| Quantity conversion | Checks both the native quantity type and each actual quantity for unit compatibility before converting. Incompatible units return a typed error before HealthKit can raise an Objective-C exception. |
| Sample dates | Both dates must be finite and ordered. Equal endpoints retain their existing validity. |
| `activitySummaries` | Requires real year/month/day values, validates calendar days before authorization, converts them to Gregorian components, and includes the exact start and end days. It no longer adds an extra day to the native inclusive end predicate. |
| `workouts` | Preserves the caller's positive `Int` limit exactly, including values above 500. Zero and negative limits remain invalid. The service does not add an unlimited-query convention. |

For the existing metrics, steps, walking/running distance, and active energy
accept cumulative sums. Heart rate accepts discrete averages. Empty, mixed, or
incompatible option sets fail before an authorization request or query starts.
The decision follows the actual native type; it is not a hard-coded assumption
that every future metric supports the same operations.

The native Swift `HKSampleQueryDescriptor.limit` uses `nil` for no limit. The
Objective-C `HKObjectQueryNoLimit` constant is zero; that constant is not passed
through this service's positive-limit API. Caller defaults and sorting are
unchanged. The caller is responsible for choosing the date range and desired
positive result limit; this service does not impose an arbitrary product quota.

No result implies that read access was granted or denied. HealthKit intentionally
does not expose that distinction through an empty query result. Completion of
`requestReadAuthorization` means the system flow completed; it is not a receipt
of granted read access. The unit introduces no application approval prompt.

## Cancellation

All five async service entry points check cancellation before native work. Query
parameters are validated before authorization. Calls check again immediately
before starting a query, after an awaited authorization/query, and while mapping
multi-record results. Cancellation therefore cannot turn a late result into an
ordinary success after those checks.

Queries continue to use Apple's original Swift concurrency descriptors. There
is no custom query worker or duplicate continuation. This source change does
not claim that a task can dismiss an already visible system authorization sheet,
nor that an observed task cancellation is an acknowledgment that an in-flight
native query has drained. Those behaviors require native store/lifetime testing.

## Verification and remaining gates

`HanlinAppleHealthQueryValidationTests` uses real native `HKQuantityType`,
`HKQuantity`, `HKUnit`, and `HKSampleQueryDescriptor` values. It checks incompatible
aggregation modes, conversion, actual zero versus absent quantities, date and
calendar validation, exact caller limits, rejected original-service paths, and
deterministically cancelled calls to all five original async entry points.

The suite never requests authorization, queries a HealthKit store, or writes
health records. Constructing a native quantity in a test is not evidence of a
measured physical quantity or of reading someone's HealthKit records.

At source handoff, compilation and this iOS suite are **NOT_RUN** pending PRO-03
native admission. The source is conditional on `os(iOS)`; a macOS package test
cannot prove that these bodies compile or run. Select
`HanlinAppleHealthQueryValidationTests` in the original iOS package test target.
The new source and test files use the existing package folder membership; no
new product, dependency, public API, entitlement, usage description, or app
project membership is requested by this unit.

Separate required device gates remain: actual permitted and withheld HealthKit
data, native no-data versus measured-zero results, actual workout/date boundaries,
authorization cancellation, in-flight query cancellation, concurrent calls, and
the original Swift/Expo/NativeScript runtime end-to-end routes. No existing
HealthKit record is seeded, modified, or deleted by the validation suite.

## Primary API evidence

Reviewed the installed iPhoneOS 27.0 SDK's `HKStatistics.h`,
`HKQuantityAggregationStyle.h`, `HKQuantity.h`, `HKObjectType.h`, `HKQuery.h`,
`HKHealthStore.h`, `HKSampleQuery.h`, and the public HealthKit Swift interface.
These establish native aggregation compatibility, conversion exception behavior,
Gregorian activity-day components, authorization semantics, the modern
`HKQuantityType(_:)` initializer, and the descriptor's optional limit.

Apple's primary documentation also specifies:

- [Quantity aggregation styles](https://developer.apple.com/documentation/healthkit/hkquantityaggregationstyle): cumulative sums and discrete averages.
- [Sample descriptor limit](https://developer.apple.com/documentation/healthkit/hksamplequerydescriptor/limit): `nil` means no limit.
- [Activity-summary date predicate](https://developer.apple.com/documentation/healthkit/hkquery/predicate(foractivitysummariesbetweenstart:end:).md): both day boundaries are inclusive.
- [Queries with Swift concurrency](https://developer.apple.com/documentation/healthkit/running-queries-with-swift-concurrency): native one-shot descriptors and separate long-running query lifetimes.

API evidence was reviewed on 2026-12-01. It establishes supported APIs, not a
successful build, authorization grant, data query, or physical-device acceptance.
