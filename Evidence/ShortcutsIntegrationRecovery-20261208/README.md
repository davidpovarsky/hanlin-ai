# Shortcuts integration: exact input recovery and retained failures

Source under review: `d3a0f11f2ba2a488aeda6e9c4477f9b22d875c51`, branch
`hanlin/miniapp-response-contract-20261208-3be487f3` (PR #47).
This publication preserves actual observations through 2026-12-08 18:02 UTC.
It changes evidence and exact evidence routing entries only.

## Observed results

| Scope | Observed status | Evidence |
| --- | --- | --- |
| Shared original lookup snapshot | Materialized and independently verified: 80 original files, 1,671,605 bytes; the full stage contains 284 payload files | `common80-stage/ROOT-ACCEPTANCE.json`, original stage b7983b21 and closure 5ce2f53f |
| Source59 prepare03 | FAILED at the missing original Release-iphonesimulator/PackageFrameworks lookup; original predicates retained | `source59-prepare03/execution-prepare03/RESULT.json` (eb3c93da), original log and independent closure |
| Source59 partial products | 335 files, 330,420,116 bytes retained; no PREPARED_INPUTS acceptance | `source59-prepare03/owned80-prepare03-readback01/PARTIAL-INVENTORY.json` |
| Darwin known-child qualifier01 | FAILED; historical cause remains unknown | `identity01/execution-owned-identity01/RESULT.json` and original custody/closure |
| Diagnostic qualifier02 | FAILED at SELF_CONTROL / PRIVATE_API_SELF_CONTROL_FAILED after one bounded private read (0.131604 seconds) | `identity02/execution-owned-identity02/IDENTITY-CUSTODY.json`, RESULT fae75a51 and closure eb0eb3db |
| Lower05 staging | FAILED before controller creation, device action or phase invocation: original widget resource Info.plist missing | `lower05-stage/STAGE-EXISTING-DEVICE-READINESS-CONTROLLER05.json` and closure 0cb25062 |
| Eleven original resource donors | Read-only current physical verification: 11 exact files, 5,687,577 bytes, four complete bundles, original hashes/modes | `resource11-donor/MAC-OBSERVATION.json` (ba9db14a) |

The shared lookup adapter preserves the original Source59 17510d6e and Lower19
5b53e692 expectations. It maps their exact original inputs to one owned physical
snapshot; it does not recreate or modify the removed shared cache.

The eleven-resource observation identifies existing bytes in the earlier owned
Share host app. The original Lower936e1a7b and Source59 9e1ce976 resource contracts
are unchanged. At this publication cut, the new shared resource snapshot has not
been materialized or accepted. A source-only adapter and a later identity
diagnostic are being reviewed separately and are not represented as executed here.

## Limits of the evidence

Qualifier02's safe diagnostics narrow the failing stage; they do not identify
which of the seven identity comparisons failed. Its executable return length and
NUL offset are both 125, but no private path or environment value was published.
The CPython framework-launcher interpretation remains a hypothesis. Neither
qualifier failure authorizes the S3 resolver or proves installed-ABI acceptance.

Independent closure records prove the stated known processes/groups were absent
and the recorded controls/history were unchanged at the recorded times. They do
not claim fleet-wide absence. Allocated outputs remain retained; released future
capacity is separate from stored bytes.

Source59 (34 methods / 59 cases), Lower19, Share11 and the full host's current
native test obligations remain NOT_RUN. The historic RC 51 tests and source-fix
15 tests are not assigned to this combined candidate. Physical device,
Shortcuts → interactive Snippet/Share → returned result → next action,
additional-host, localization/accessibility/performance, signing/export,
Apple validation and coordinated TestFlight gates remain open.

## Provenance and validation

`RAW-MANIFEST.json` records every relayed file's exact source locator, byte count
and SHA-256. The raw files are copied byte-for-byte; embedded source identities,
failure statuses and timestamps are not rewritten. The original SentinelX job
receipts are included where already preserved in the source cohort. Large source
custody inventories and the 335 partial product bytes remain in their original
owned locations; their inventory is included, not fabricated replacement bytes.

No product implementation, original assertion, dependency lock or runtime
configuration is changed by this publication. Exact new evidence filenames are
added to the existing affected-validation map; its other fields and previous
entries remain unchanged. The repository's original planner is used to verify
the resulting routing. Four pre-existing unrelated tracked Info.plist deletions
are excluded from the commit.

## Publication CI result

The original affected-validation planner selected only the ci_router group for
the exact evidence-map change. Its two original portable commands ran on GCP
Python 3.12.3 from the unchanged d3 implementation:

- Scripts/CI/Tests: FAILED; unittest reported 815 tests, 10 failures,
  116 errors and 2 skips. Raw failures include absent repository input files and
  mismatched existing workflow/test expectations. Cause triage is in progress;
  the whole group is not accepted.
- Scripts/CI/SimulatorAcceptance: OK; unittest reported 93 tests with 1 skip.
  This is source-level runner testing, not simulator execution.

The original raw logs, result and pre-plan are in publication-validation.
This evidence-only draft publication preserves the failed gate; it is not a
merge, release or native acceptance. No assertion or suite was weakened and no
failed result was reclassified as passing.
