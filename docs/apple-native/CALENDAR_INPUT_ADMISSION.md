# Calendar input admission

## Scope and source

This leaf extends the existing EventKit service and its request types. It retains
all 24 operation IDs, the original JSONSerialization/JSONDecoder pair, the existing
native store, authorization behavior, cancellation checks, calendar/list selection,
patch/null semantics, native mutation and committed result. It adds no native
engine, parser, runtime, global registry or parallel callback implementation.

The isolated branch is `hanlin/completion-calendar-input-a88b616f`, based on
`8b21651247889cac48bc59d797ea1b5361354f08`. The only seven changed paths are:

- `HanlinCalendarOperationRequest.swift`
- `HanlinAppleCalendarOperations.swift`
- `HanlinCalendarRequest.swift`
- `HanlinAppleCalendarService.swift`
- new `HanlinAppleCalendarInputBudget.swift`
- new `HanlinAppleCalendarInputAdmissionTests.swift`
- this document

The original APPLE-01 task is 1221037513886596, master 1221037595047730; the prior
EventKit implementation is documented by completed task 1220914427775365. Its
historical 75 tests and the later read-policy/Reminder receipts remain evidence
for their own source. They are not rerun or relabeled as this leaf's new gate.

## Trusted policy and public API

`HanlinAppleCalendarInputBudget` is immutable, Sendable and non-Codable. Its
initializer accepts these trusted Swift parameters; none is a model JSON field:

| Parameter | Standard limit |
| --- | ---: |
| `maximumRequestJSONBytes` | 64 MiB |
| `maximumStringUTF8Bytes` | 1 MiB per input string |
| `maximumTotalStringUTF8Bytes` | 8 MiB of input string values/variable component keys |
| `maximumCollectionElements` | 65,536 across admitted nested collections |

Every limit must be positive. The implementation validates the whole policy,
rejects negative/excess wire counts, and subtracts admitted bytes/elements from
remaining counters. An Int.max policy cannot overflow those counters. Duplicate
calendar IDs, clear-field names, alarms and recurrence entries are counted as
actual entries; they are not deduplicated to fit the budget. Existing narrower
title, notes, date, enum and operation rules remain authoritative.

`public func validateWireByteCount(_ count: Int) throws` is available to the
original Host before its own known-family Data allocation. The shared operation
decoder calls it before forming Data or parsing JSON. The original decoder
continues to allocate within the admitted wire bytes. Raw collection counts are
checked before its original nested loops/typed array decode; fixed-object key
cardinalities are checked before original Set copies. Typed requests use direct
UTF8/count validation without introducing JSONEncoder.

All existing public entrypoint signatures remain as standard-policy forwards.
Explicit `inputBudget: HanlinAppleCalendarInputBudget` overloads are added to:

- `HanlinCalendarOperationRequest.decode(_:)`, `validate()` and
  `queryBounds(timeZone:)`.
- `HanlinAppleCalendarService.execute(_:)` and `executeAutomaticRead(_:)`.
- `HanlinCalendarDateParser.day(_:field:timeZone:)`,
  `timestamp(_:field:)` and `integer(_:field:)`.
- `HanlinCalendarSearchRequest` and `HanlinCalendarWriteRequest` initializers.
- The original service `search(_:)`, `write(_:)`, `saveReminder(...)`,
  `reminder(identifier:)`, `removeReminder(identifier:)` and `reminders(...)`.

The automatic-read wrapper remains sealed by the original unchanged
`HanlinAppleCalendarReadRequest`. The service revalidates the value under the
selected budget at its existing validation position, then retains the original
fresh permission requirement. No headless permission grant or implicit prompt is
introduced.

Public legacy date/integer parser entrypoints admit raw text before trimming or
Foundation parsing. Request-local budgets can impose stricter limits; they do not
widen the original standard admission performed by nested public helpers or by
the sealed automatic-read wrapper. A larger request policy is not a grant to bypass
another entrypoint's policy. Existing successful normalization, time zones,
DateComponents and native parser behavior remain unchanged within admitted input.

The SDK save and legacy write paths each admit their caller's actual fields before
calling the unchanged private single-save helper. Native-generated component keys
and time-zone strings in the legacy write are not misrepresented as additional
caller-supplied bytes. The two original paths still use the same native save.

## Boundaries and retained behavior

This is bounded input admission. It does not bound an already created caller
String/array, EventKit query results, Foundation/native working memory or total
process memory. It does not replace the JSON parser with a streaming parser.
Both original JSON decoding phases still run; the new policy is not a
decode-once claim. Native Calendar search/result paging is unchanged.

The original authorization-request methods, no-argument observation/list methods,
Date-only queries, EventKitUI presentation, output DTOs, callback timeout/cancel
engine and native snapshots are unchanged. There is no post-commit cancellation
check that could mask an acknowledged write. No live access request, query,
save, removal or permission prompt is used by the new admission tests.

The central Host, built-in Tool, legacy outer argument extraction, ScriptingPlatform,
schema/catalog and UI files are outside this leaf. The legacy model string may
already have been extracted from its outer JSON before entering these methods.
The generic apple.invoke outer envelope is likewise outside this leaf. Root owns
any additional pre-Data known-family Host/Tool hook.

## Ownership and validation

Fresh read-only ownership evidence under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/calendar-input`
includes `OWNERSHIP-01.json`, `COMPONENT-STATE-02.json`,
`LOCAL-OBJECT-QUALIFICATION-03.json`, `CALLSITES-04.json`,
`PROPOSAL-05.json`, `OWNERSHIP-DELTA-06.json`,
`REF-DELTA-QUALIFICATION-08.json` and `REF-SOURCE-QUALIFICATION-09.json`.

The original FINAL03 stop is explicit Asana story1221153872768064; its whole
tracked patch still hashes to a258cfdb. Its worktree and untracked originals are
untouched. The 44 UNKNOWN locations and three foreign component checkouts with
staged deletions remain protected; absence is not used as evidence of inactivity.
All 255 observed heads missing from the shared bare object database were also
read from their actual local repositories.

The first new-worktree preparation guard stopped on an empty index created by
`git worktree add --no-checkout`; that failure is retained. After proving only
this new owned index was empty and had no source files, `git read-tree -mu HEAD`
materialized its exact base under the original sparse configuration. No foreign
index, source, cache or process was changed.

## Executed native validation

The six Swift files are frozen at source commit
`014e7c40c8871b8862f2c19ba405ab19e36420fd`, tree
`3dfa77bcb18596198be320b15f6e8b9fd436dbcd`.
The final documentation successor does not change any production or test blob.

ROOT reviewed the complete policy and all four existing-file deltas. The
independent Media peer read all seven files and all 22 new methods, checked the
frozen Git blobs, and independently proved the original native body and parser
equality. `MEDIA-PEER-014E-01.json` has SHA-256
`506a69303e973f8238cd4c5dedb0dad383ca83457b1e40fedce815cb3ae0b2e3`.
Six Linux Swift 6.4.3 grammar checks preceded the Apple gate; grammar alone was
not represented as Apple typechecking.

The actual new suite passed **22 methods / 64 executions**, with zero failures
and zero skips, on arm64 iOS Simulator 27.0 (runtime build 24A434). This includes
17 platform-independent methods / 51 executions and five original EventKit
boundary methods / 13 executions. The Apple xcresult independently reports
22 methods and 64 device executions. Only this new suite ran; the original
Calendar75, read-policy and Reminder cohorts remain separate retained evidence.

The native boundary methods exercise the actual EventKit service, including its
original EKEventStore construction. They prove rejection/cancellation before
authorization or native lookup/write and the admitted no-criteria search's
original empty result. They do not request a permission, query live records,
commit a Calendar/Reminder change or simulate native success.

| Gate | Actual result |
| --- | --- |
| Original complete four-module generic iOS27 Simulator arm64 build-for-testing | PASS, 234 exact files, zero runtime tests; 16:45:31–16:46:15 UTC |
| Original generated xctestrun, CLI-only `HanlinAppleIntegrationTests/HanlinAppleCalendarInputAdmissionTests` selector | PASS, 22 methods / 64 executions; 16:47:01–16:47:13 UTC |
| Plain external `import HanlinScriptDeviceServices` client against actual iOS product | PASS, Swift6 typecheck; 16:48:10–16:48:15 UTC; no functions invoked |

The compiler was Xcode 27.0 / 27A266a, Apple Swift 6.4. The exact original
747-byte component Package.swift has SHA-256
`4054b15ed3072f1b1bc31e60c313659d32432fcaa0f136fe68c89beb5f31deb0`.
It compiles HanlinPlatformContracts, HanlinScriptContracts, HanlinScriptServices
and HanlinScriptDeviceServices. No alternate App/service DTOs or test-only
business implementation were substituted.

| Evidence | SHA-256 or identifier |
| --- | --- |
| Source manifest, 234 files / 233 original Git blobs plus original component manifest | `422ad0670cdacbcfbed6656f1f943c6df2f6a8de02e0e7c60f2dc94e12ce2a91` |
| BFT job | `job_abf98886e514` |
| BFT raw log | `67c485f009933bba3b2a9aac8a406dc74a7bfb199bf1fcdc2b5b2aef7bb357f2` |
| Actual arm64 test binary | `91517b21eb401565b520c7efe44b75d2dabdc3b9d0efc4d1750c3697c6e049ab` |
| Runtime job | `job_aa0ab213abd5` |
| Runtime raw log | `5ec1779d2acc6aafd53e5f5a809292fea64e8a467c0b5c15c51d0948cb9eff43` |
| Native acceptance receipt | `62d2720cb3d953981d9266859f8a77086a496c52fb3787b863d6855f6951aaa1` |
| Public client job | `job_aa809281d6df` |
| Public client source | `a5733dbb893408a6e16f1dcf150a34ecec9b9b17dfd93f78fd425e64809c28e6` |
| Completed public client receipt file | `5b4172f1d48b8ea5b9784b9d5bfc413361a1ae21960a5bcb5f411a88a479c7a2` |
| Phase/simulator release receipt | `afbb473f4644ba29684bbfb2a344f214661b03b74757462bb437d2ac1a13c73a` |

All 234 source files and 37 original product files were rehashed before and after
runtime/client validation with zero drift. Original dependency warnings are
retained in the BFT log: iOS27 ReplayKit/Media deprecations, the separately owned
SoundAnalysis capture warning, and the original component manifest's sysroot
diagnostic. There was no compiler error or Calendar test failure. No unrelated
warning was suppressed or repaired in this leaf.

## Native custody and release

The owned Mac2 workspace is
`/Users/m1/builds/hanlin-completion-calendar-input-014e7c40-a88b616f`,
with evidence under
`/Users/m1/evidence/hanlin-completion-a88b616f/calendar-input`.
The isolated managed derived/source key is `d47fefbc3776fb4fc65d87d2`.
The original dependency-keyed package depot remains shared under mac-storage's
original shared-lock semantics. No foreign workspace, cache, process, simulator
state or configuration was modified.

Fresh actual both-Mac/process checks and own locks preceded dispatch. Mac2 entry
had 114.84 GB available, 53% reported free memory, memory pressure 1 and stable or
decreasing swap. A transient Mac1 direct-read Errno35 was retained; the existing
pinned GCP-to-Mac1 route then returned its actual process state. The previously
released, already Booted 8A49 simulator was claimed only after current process/
lease checks and its original lock. Runtime, plain-import and phase locks are
released; the simulator remains Booted unchanged with no future reservation.

The source/product/evidence archive is
`calendar-input-014e7c40-native-01.tar.gz`, 29,128,236 bytes, SHA-256
`70ba1cb1b95d4440cb77f6153eec6a66a002a905533c40f3e605f203d5da5ebd`.
All 462 members were independently rehashed on Mac2 and again after transfer to
GCP. The custody manifest SHA-256 is
`f119f6c7c1395612dde862c263e2f7cfc8541b992537979d543b26a7c493f3a7`.
GCP additionally rehashed every original source Git blob. The resulting
`NATIVE-CUSTODY-VERIFIED-01.json` has SHA-256
`5c0d7c5ddeff3644e35e32daf167f9309be6cb61a31d12351d09d59b48e920fb`.

The unpacked GCP root is
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/calendar-input/closed-native-01/calendar-input-014e7c40-native-01`,
with `Profile`, `Products` and `Evidence` directories. Actual xcresults,
generated xctestrun, commands, logs, source manifests, public client and release
receipts are retained. A single new-artifact invocation of the original encrypted
archive tool returned `VERIFIED_OFFLOAD_OK` at 16:51:39 UTC for
`dev_archive_crypt:evidence/Hanlin-AI/calendar-input-014e7c40-20261204/calendar-input-014e7c40-native-01.tar.gz`.
`REMOTE-ARCHIVE-VERIFIED-01.json` has SHA-256
`fa4aaabad15b51f14faaf8b201c3881b06bdd68f21137e503510d3d0757c4801`;
the original archive result file has SHA-256
`96dec72ad00a371d8271f1082e9ee575b30197236610922ed4e7f1e0735ba14a`.
Both local copies remain intact. Earlier unrelated quota failures were not
retried, and no credential/configuration or cleanup change was made.

Full-App/Host/UI acceptance, physical-device/live-account access and release
remain outside this focused native result. Root retains central hooks, integration,
public branch publication and original release-owner coordination.
