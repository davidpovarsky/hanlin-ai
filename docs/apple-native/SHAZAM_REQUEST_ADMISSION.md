# Original Shazam raw reference admission

## Scope

This three-file leaf starts at b577fb1d98bdd45ae16f43a096a8715ce584bae8.
It changes only HanlinAppleShazamContracts.swift and adds
HanlinAppleShazamRequestAdmissionTests.swift and this document.

The existing seven Shazam operations, public signatures, trusted shared
HanlinAppleMediaInputBudget, native service, catalog, Host, Tool, and resource
coordinator remain unchanged. Original MusicUnderstanding, SoundAnalysis and
Media catalog owners retain their scopes.

## Corrected boundary

The original raw decoder already validated the UTF-8 wire ceiling before Data
and Foundation JSON parsing. It then cast the references value directly to
[[String: Any]], validated every row, decoded the typed request, and only later
checked its reference count against the shared policy.

The decoder now checks the Foundation NSArray count before that element-wise
typed bridge or row validation. The unchanged trusted policy has already passed
its positive-value and arithmetic validation. Its original external-audio slot
is subtracted from maximumInputCount, so no count addition can overflow.

The failure is the original media_input_count_limit_exceeded. The raw and typed
entry points keep the same count and trusted external-input accounting. This
deliberately changes error precedence for an excessive array whose rows are
malformed: the count error now wins before row shape, row-key checks, or Codable.

The original top-level operation/key/null checks still run first. Within the
admitted count, array/row shape, unknown/null keys, empty references, duplicate
identifiers, Base64, metadata, and operation-specific errors remain unchanged.
Only create_catalog allows references. Supplying external audio still ultimately
fails its original audio_not_used_by_operation check when count admission passes.

This guard follows Foundation's initial JSON parsing; it does not claim to avoid
that existing allocation, bound a generic Host envelope, or create a new parser.
The shared wire and actual-byte budgets remain the authoritative original policy.
No request JSON field can override that policy.

## Verification scope

The new suite authors 10 methods / 31 planned executions:

- Exact custom counts preserve reference order, UTF-8 metadata and operation.
- Excess scalar/null/array rows stop before the typed array bridge.
- Excess dictionary rows stop before per-row keys, null checks and Codable.
- Within-budget wrong shapes and original empty/null/key/identity/Base64 errors
  retain their original family error.
- Raw and typed excessive counts and external-audio slot precedence agree.
- The standard 64-reference boundary accepts exactly 64 and rejects 65.
- Invalid or arithmetic-overflowing trusted policies stop before subtraction.
- Irrelevant references still fail the original operation-specific key check.

The Base64 value AQ== in these tests is a nonempty request fixture, not a valid
native SHSignature or a claimed custom-catalog match. The suite never invokes a
native Shazam service, network request, catalog construction, microphone, audio
session, player, or permission prompt.

The initial source-freeze receipt records AUTHORED_NOT_RUN. Its portable Swift
grammar, whole-file inverse preservation and independent review remain source
checks, separate from the later actual native result below. The sole gate compiled
the original complete four-module Apple closure and executed only this new
request-admission suite after fresh measured capacity and private source/cache
admission. It did not rerun the original 8-method/25-case Shazam native cohort or
the accepted 13-method/27-case input/native cohort.

The existing seven native service bodies, catalog, shared budgets and original
tests are byte-preserved. Their prior native evidence remains attributable to its
original sources; this leaf adds no fresh matching or live-catalog acceptance.
Full App, SDK producer, UI, physical-device and release gates remain separate.

Evidence is stored under
/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/shazam-request-admission.

## Actual native acceptance

The tested source is 9bcb57b86cbc5fad44268e607eba25ffb7dcba3b. On 4 December 2026,
the original macOS four-module gate job_c39ed82fa64f started at 18:37:14.539998 UTC
and finished at 18:38:29.640395 UTC with exit 0: all 10 new methods / 31 case
executions passed, with no failure or skip. The focused filter was
HanlinAppleShazamRequestAdmissionTests and SwiftPM used one build worker.

All 237 staged files (236 original production/resource files and this one new
test file) matched the exact source manifest before and after execution. The
original focused Package.swift retained its four modules, flags, resources and
platforms; only the fixture and test-target names changed. The existing absent
README exclusion warning and unchanged SoundAnalysis weak-capture warning are
preserved in the raw log. Neither warning is represented as fixed by this leaf.

The native raw log SHA-256 is
78c83456e3953565a9535ea232e9ccc89c089ec81cb266bb5589e39897ed51a9.
The native result SHA-256 is
c9bbf4217540f2c622dcfdb5da37019ccac2c54a3177ffb0e474824c199fe94f.
The 237-file source-manifest SHA-256 is
5858918fb87565c66a97db8def87f9ecc2a79e164f074a6c7d9f2000b019d986.

At 18:41:40 UTC both owned process IDs were absent, the original workspace lock
was successfully acquired and released, and the managed lease was terminal.
The executable product was rehashed, without rerunning it. Sixteen bounded
source, package, runner, admission, result, log and release artifacts were copied
to the project evidence directory with identical hashes; all 237 manifest rows
were also checked against the tested Git source. NATIVE-CUSTODY-01.json records
those checks. The final commit changes documentation only after the tested
source and preserves both Swift files byte for byte.

This result proves request admission and the original macOS module compilation.
It adds no iOS, full-App, producer, UI, native matching, valid-signature,
live-catalog, physical-device or release acceptance. Those existing evidence
cohorts and original owners remain separate.
