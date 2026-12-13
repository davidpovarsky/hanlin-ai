# Local notification schedule input admission

## Scope and source

This leaf extends the original `HanlinAppleNotificationScheduleRequest` and
`HanlinAppleNotificationService` scheduling path. It uses the original
Foundation JSON decoder/serializer and UserNotifications request construction.
It adds no notification manager, JSON parser, storage, delivery engine, or
permission mechanism.

- Branch: `hanlin/completion-notification-input-a88b616f`.
- Base: `607b089364e6283c414792010657661037735430`.
- Scope: the two original notification contract/service files, one new trusted
  input policy, one new admission test file, and this document.
- Allocation: `notification-input/ALLOCATION-01.json`.
- Immediate prewrite census:
  `personal-admission-next-gap/NOTIFICATIONS-PREWRITE-13.json`, SHA-256
  `9b0c6951a9c34079a8c82c36fb682c9a67cac9cb822ed25182465df07743900b`.
- The stopped FINAL03 personal worktree remains untouched. Its whole binary
  patch exactly matches the saved checkpoint
  `a258cfdbd0cc37bfe125f24b4fd4ff77a3e669de3ac86a6aa7570ba9ea8d04a4`.
  The 44 inaccessible roots remain recorded as unknown.

The seven original notification operation descriptors, shared
`HanlinScriptLocalNotification` DTO, catalog, Host/Tool, Composer, and UI are
unchanged by this leaf.

## Trusted policy

`HanlinAppleNotificationInputBudget` is an immutable, Sendable Swift value. It
does not conform to Codable and adds no request field granting a larger budget.

| Bound | Standard value | Measurement |
| --- | ---: | --- |
| Whole schedule JSON | 64 MiB | Actual `json.utf8.count`, before `Data` or JSON parsing |
| One structured string | 1 MiB | Actual UTF-8 bytes |
| All structured strings | 8 MiB | Overflow-checked sum within one logical request |
| Opaque `userInfoJSON` | 8 MiB | Actual supplied or originally serialized `Data.count` |
| Calendar components | Original allowed-name count (14) | Count before the original key-set validation |

Every configured byte bound must be positive. The public
`validateWireByteCount(_ count: Int) throws` also rejects negative counts. A
trusted Swift host can explicitly supply a different policy; request JSON
cannot do so.

Structured strings include the identifier, title, subtitle, body, interruption
level, thread identifier, category identifier, sound name, calendar component
keys, time-zone identifier, and location region identifier. Optional trigger
fields are checked before TimeZone construction, the original component Set,
or region identifier trimming. Trigger strings count toward the same request
total as content strings. Counters are local values with no shared session state.

Opaque userInfo is intentionally measured separately. Nested strings, arrays,
numbers, booleans, and nulls retain the original Foundation object semantics
instead of acquiring the structural string cap. Direct Swift Data is measured
before the original object parser. For JSON input, the entire wire is measured
first; the original sorted-key serialization creates canonical userInfo Data,
whose actual byte count is then checked before its subsequent validation and
native use. This is a post-serialization userInfo bound, not a claim of sizing
the object before Foundation serializes it.

## Existing API and native behavior

All original signatures remain available and forward to the same implementation
with `.standard`:

- `HanlinAppleNotificationRegion.validate()`.
- `HanlinAppleNotificationTrigger.validate()`.
- `HanlinAppleNotificationScheduleRequest.init(notification:)`,
  `validate(_:)`, and `decode(_:)`.
- `HanlinAppleNotificationService.schedule(_:)` and
  `scheduleWithReceipt(_:)`.

Each has an explicit `inputBudget:` overload. The original internal native
request factory also accepts that policy so the actual scheduling path and
focused tests use the same production validation. Direct typed validation
does not create JSONEncoder data.

Original semantic validation remains in place: unknown fields and top-level
nulls are rejected, optional absent values keep their defaults, calendar values
and dates are validated by the original Foundation path, and location regions
keep their original geometry and entry/exit rules. Category registration,
public location authorization, named-sound resource checks, notification
authorization, and the original single system submission are unchanged.

Cancellation is still checked before admission/native center access and before
submission. No new cancellation check follows a committed native submission.
The original receipt still means `acceptedBySystem`, not delivered.

## Source-qualified validation

The original implementation is frozen at
`c644aaca965e9b89b6fd9cd26c7d1f7c824650f4`. Its complete original
four-module dependency closure contains 230 source/resource/package/test files.
Xcode 27.0 (27A266a), iOS Simulator SDK 27.0, and an arm64 product were used;
the simulator runtime was iOS 27.0 (24A434).

The first original iOS build-for-testing passed. The first runtime retained
17 passing methods and 43 executions, and failed the four-case native factory
method on its calendar-zone identifier assertion. The actual native result
kept hour 9; the new test incorrectly required the alias string `UTC`.
An actual Apple Foundation/UserNotifications diagnostic confirmed that
`TimeZone(identifier: "UTC")` normalizes its identifier to `GMT` while the
native trigger retains the same zone value, hour, and repeat setting.

Successor `2324111755cd3a32e4cfc5cbda5825824c49bc87` changes only that new
test: it requires the expected Foundation TimeZone, then checks the actual
zone value and hour separately. All production files and the other assertions
are unchanged. An incremental original iOS build passed, and only
`nativeConstructionUsesTheAdmittedOriginalRequest(kind:)` ran again:
one method/four executions passed. The previous 43 passing executions were
reused without replay. Thus the 18 methods/47 unique planned cases are covered
across these qualified cohorts; this is not a claim that the original failed
47-case run passed.

The cases cover exact UTF-8 and aggregate boundaries, invalid policies,
overflow without counter mutation, structured content and trigger fields,
region admission, oversized malformed wire before parsing, original canonical
and typed opaque userInfo, attempted serialized policy authority, forwarding
symbols, actual UserNotifications request/content/trigger values, and
cancellation/admission before lazy notification-center access.

A plain-import external Swift client also passed iOS native typechecking.
It uses neither `@testable` nor invoked functions and exercises the old and
new public signatures. Client SHA-256:
`504544376aaed1881e3e9192d32bba8813ee03f1ce0ddcbdb379519f5bf3458f`.

| Evidence | Result |
| --- | --- |
| Portable Swift 6.4.3 grammar | PASS; grammar only |
| Original iOS build at c644 | PASS; zero runtime executions |
| First new runtime at c644 | Original failure retained; 17 methods/43 passing executions reused |
| Test-only successor original iOS build | PASS; zero runtime executions |
| Affected native factory method at 2324 | PASS; one method/four executions |
| Plain-import iOS public API client | PASS; typecheck only |
| Complete original native closure | 230 exact files; 229 unchanged across the test-only correction |
| Full App / Host / SDK consumer integration | NOT_RUN by this leaf |
| Notification submission, permission prompt, location access, physical delivery | NOT_RUN |

The source manifest for the qualified successor has SHA-256
`b517130b4ffc1c06247c043a3e9ecc3f33e984c017aa197898713cb2c58e03d7`.
The first failed runtime log has SHA-256
`eae2e733f293bbbb1a5550de9a92b6773f6697bf21974c7118c10dff2cdb5089`;
the focused passing runtime log has SHA-256
`d678cfab94e14e9524b1f7b4271bf4473322753abacc43d2459be51077b068e7`.
The successor arm64 test binary has SHA-256
`fd07f0c7dfc12de668d0a11a11b54a8746ef76bf90e4d94b18c8d62843337d6f`.

Canonical records live under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/notification-input`
and the matching Mac2 evidence directory:

- `SOURCE-FROZEN-02.json` and `SOURCE-FROZEN-03.json`.
- `BFT-RESULT-01.json`, `RUNTIME-RESULT-01.json`,
  `BFT-RESULT-02.json`, and `RUNTIME-RESULT-02.json`.
- `FOUNDATION-TIMEZONE-PROBE-01.json`,
  `FAILED-C644-PRESERVATION-01.json`, and the original xcresults.
- `PUBLIC-CLIENT-03.json` and `NATIVE-ACCEPTANCE-03.json`.
- `PHASE-AND-SIMULATOR-RELEASE-03.json` and
  `NATIVE-CUSTODY-METADATA-03.json`.

An initial successor supervisor had a Python quoting error before any native
execution. Its exact script and zero-test failure remain in
`RUNTIME-SUPERVISOR-PARSE-FAILURE-02.*`. A reused-profile start observer also
sampled the previous terminal lease; the actual new manager lease identifies
native PID 2250 / wrapper 2248. Raw records remain unchanged and
`BFT-PID-PROVENANCE-CORRECTION-02.json` records that correction. Compiler
warnings remain in the original logs and acceptance record.

The simulator was reused only after explicit earlier release and current
process/lease/lock checks. This leaf's native phases have ended; release
records preserve the existing device state. Original notification, Calendar,
Contacts, ResourceAccess, and other family suites were not replayed.
Existing FINAL03 and later receipts retain their original source provenance.

## Limits

This policy covers scheduling input. Pending/delivered reads and removal APIs,
including legacy nonthrowing methods, are unchanged. Root owns any later
known-schedule Tool/Broker pre-Data integration; this leaf does not bound an
unrelated outer `apple.invoke` envelope or claim all notification operations
are bounded.

The limits do not bound Foundation or operating-system total memory, JSON
nesting independently of the native parser, eventual delivery, the system's
notification queue, or another producer. Native request construction tests do
not submit a notification or prove system permission/delivery behavior.
