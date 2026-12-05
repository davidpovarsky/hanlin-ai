# Original AlarmKit request input admission

## Scope and source

This leaf continues the delivered original AlarmKit implementation. It modifies only
HanlinAppleAlarmContracts.swift and HanlinAppleAlarmService.swift, adds the trusted
HanlinAppleAlarmInputBudget.swift, one new admission test suite, and this document.
The immutable base is 48300e3575a6abcfb5ea7b49782a9f468c3f3fa5.

The original eleven operation IDs, request fields, error domain, default arguments,
native AlarmManager calls, per-ID serialization, authorization, updates, receipts,
Widget integration, and existing NativeApp are retained. This leaf does not change
a global catalog, Host, Tool, entitlement, permission store, locale, or renderer.
The generic Host envelope remains a separate boundary.

## Concrete corrected work boundaries

Previously the raw request allocated Data(json.utf8) without an admitted wire
count. Typed requests ran JSONEncoder before bounding caller-owned strings.
A relative schedule built a Set from the caller's complete weekday list before
rejecting duplicates. These are request-work boundaries, not alarm product limits.

HanlinAppleAlarmInputBudget is immutable, Sendable, and deliberately non-Codable.
It is supplied by trusted Swift callers; no JSON field can change it. Its standard
limits are 64 MiB of request JSON, 1 MiB per string, and 8 MiB of total string UTF-8.
Each limit must be positive. Hosts may pass another finite Swift policy explicitly.

The raw decoder checks the policy and UTF-8 byte count before creating Data, then
uses the original decoder and strict key/null/date validation. There is no second
JSON parser. Typed requests count title, locale identifier, sound name, and all five
presentation text values before JSON encoding, trimming, or scalar inspection.
Each occurrence is charged, including identical repeated text. A remaining-byte
ledger uses subtraction, avoiding an overflowing total. The actual encoded Data
size is checked independently before JSONSerialization, including JSON escaping.

A schedule permits at most seven weekday entries because the original contract
already requires unique values of its seven-case weekday enum. The count is now
checked before Set construction and typed request encoding. Nil and empty weekday
arrays keep their original single-occurrence meaning. All seven unique values,
their ordering, civil time, explicit fixed dates, and the supplied now are
preserved. An excessive count uses the original kind-specific error:
valid_civil_alarm_schedule or future_fixed_alarm_schedule.

No maximum duration, future-date horizon, native alarm count, limit, or offset is
introduced. Existing unknown/null field and semantic validation remains in place.

## Compatible Swift surfaces

The original function-reference signatures remain:

- HanlinAlarmOperationRequest.decode(_:now:)
- HanlinAlarmOperationRequest.validate(now:)
- HanlinAppleAlarmService.execute(_:)
- Internal HanlinAppleAlarmService.configuration(_:)

They forward the standard policy to explicit overloads:

- decode(_:now:inputBudget:), retaining the original default now.
- validate(now:inputBudget:), retaining the original default now.
- execute(_:inputBudget:), retaining MainActor isolation.
- Internal configuration(_:inputBudget:).

The explicit policy is forwarded unchanged from execute through configuration and
request validation. The service still checks cancellation before input work and
before the original native side effects. Native successful-write receipts and
late readback/cancellation handling are unchanged. No manager, authorization,
configuration, or system alarm is created by the new cross-platform tests.

New admission errors are original HanlinAppleDeviceServiceError.invalidRequest
values: invalid_alarm_input_budget, alarm_request_json_byte_limit,
alarm_string_utf8_byte_limit, and alarm_total_string_utf8_byte_limit.

## Source-qualified validation ledger

The immutable source checkpoint 0e417368 recorded these gates as NOT_RUN.
The following results were subsequently obtained on that exact source; the final
documentation-only commit does not change its four Swift files.

The new HanlinAppleAlarmInputAdmissionTests suite has **19 methods / 47 actual
passing executions**, with no failed or skipped cases. It covers positive and negative trusted policies;
exact and excess raw UTF-8 bytes; oversize malformed-wire precedence; all eight
variable text sites; repeated aggregate accounting; omitted versus empty text;
actual JSON escaping; rejection before nonfinite encoding; Int.max and negative
counters without large allocations; intrinsic weekday counts, uniqueness and
order; explicit now; original zoned date decoding; unknown/null/policy-injection
rejection; old and new function references; and absence of duration/date/paging
quotas under a small text policy.

The native gate used the original complete four-module dependency closure and
selected only the new suite on macOS. A separate plain-import client successfully
typechecked the old and new public request/budget surfaces without runtime calls.
The separate generic iOS 27 Simulator arm64 build-for-testing passed for the
same entire production closure and uninvoked old/new execute and configuration
function references. This is compilation evidence with zero runtime tests and
no simulator reservation. Original HanlinAppleAlarmTests is unchanged and is not selected.

Portable Swift grammar, exact changed-file manifests, inverse proofs recovering
both complete original production files, independent source review, native test
logs, capacity admission, and cache/phase release receipts are recorded under
/mnt/development/projects/evidence/hanlin-completion-a88b616f/alarm-input.

No live authorization, alarm scheduling/mutation, system UI, Widget/Activity,
device, full App, SDK producer, or release acceptance is claimed by this leaf.

## Closed execution and custody receipts

| Gate | Exact result |
| --- | --- |
| Original four-module macOS gate | PASS, 19 methods / 47 executions; 18:17:51–18:19:13 UTC; job_3a83dfba4b02 |
| Plain public-import client | PASS, source compatibility typecheck only; no runtime |
| Generic iOS 27 Simulator arm64 build-for-testing | PASS, 18:21:09–18:22:02 UTC; job_c3fb9dbf44ca; zero runtime tests |
| Source equality | All 239 staged files matched; 238 Git blobs plus unchanged original Package.swift |
| Source review | Independent full-five Media review CLEAR; full-original inverse proofs retained |
| Phase closure | All five former native/wrapper/supervisor PIDs absent; own workspace and both cache locks reacquired and released |

Source manifest SHA256:
b95f228aeafd0e0f7d0bb36f8033a6ccbb8974a0b064c3a20c4d5c7d226a07c8.

The actual native result is 3814849f878b48fc28d897d9bece5c1ca5d796bbf4f001e8936716218a3c9a83.
The iOS result is 9ceb0a7c105f9e5658528db78791f29efc55343953fd5dd84591b836b6c052f6.
The arm64 iOS test product is 45,126,920 bytes with SHA256
80d9e574755a6af193742979b69c949e0fb7cee3bbd7ed335d403dc726290ed2.
The public-client result is 67f1cb9e21b9045a9dd707b788148232628279d0850d90b2589f291533830493.

Actual macOS resource admission used Swift --jobs 1. The generic iOS
build-for-testing used xcodebuild -jobs 2. Both phases checked inherited/kernel
process limits and current source/cache locks, and retained foreign Lorvex/GSD work.
Native entry had 207 UID process slots; the sampled native minimum was 163.
The later iOS entry had 150 slots. No OS process limit, foreign process, shared
configuration, or simulator state was changed.

Twenty-eight raw source/receipt/log artifacts (1,766,560 bytes) are verified in
alarm-input/raw-custody-07 on GCP. GCP-CUSTODY-07.json has SHA256
4ee7da5a2038a811a0123a35be7dea37ee024810ffc071946cee50004b867a5b.
FINAL-CUSTODY-06.json is b3da7671f3846f73976ddfec94bf8ea996f6ef8c157a45bfc4a44e5d7a8a6ebe;
FINAL-PHASE-RELEASE-06.json is 1aa6ad748ececbd8d509034fdd464a1926d56a7dc76653ead5eaffb8926971ba.
The 97 required product entries (208,850,160 bytes) remain retained on Mac2 with
their exact product manifest. They were not duplicated to the space-constrained
GCP host. Raw logs, existing warnings, source, and products remain available.

These receipts establish the new request-admission behavior and affected native
compilation. App/Widget integration, live permissions, scheduling, physical device
behavior, and distribution remain separate existing acceptance gates.
