# CI affected-validation pattern-major candidate

The existing planner exceeded its original 60-second bound at public b9a1eab8. That failed standalone run, its empty raw logs and separate known-process custody are retained unchanged under baseline-current-head. It remains a failure.

The two product changes introduce pattern-major membership evaluation and reconstruct the original file-major results. The original matcher, map, manual-validation requirements, precedence, ordering, duplicate behavior, unknown-path failure, all reuse logic and 125 existing test bodies remain unchanged. Five public-plan regression methods cover 13 authored scenarios. The source rationale is improved reuse locality for existing pattern compilation; the cache cause and end-to-end planner speedup have not been established.

## Actual validation

The same candidate planner7976ee30 and testa5669b47 passed all130 distinct methods across four disjoint original unittest commands, in two original-controller invocations:

| Cohort | Actual methods | Natural exit | Child elapsed |
|---|---:|---:|---:|
| A30 | 30 PASS | 0 | 19.130295 s |
| B30 | 30 PASS | 0 | 27.622222 s |
| C48 | 48 PASS | 0 | 30.793336 s |
| D22 | 22 PASS | 0 | 2.924352 s |

There were no failures, errors, skips, timeouts or signals in these four commands. This is not a single130-method suite run. The five new regressions passed in C48. Root independently reconciled all raw IDs with the frozen130 AST method inventory in FINAL-130-REVIEW.json.

Original bounds remained60s per child, TERM5/KILL2,180s outer per two-command invocation,256MiB address space,8MiB per output file,64MiB accounted scope, and host5GiB free/1GiB available memory. Separate postrun observations found only the authenticated child PID/PGID pairs absent twice. Six source inputs, six protected metadata files and two tools stayed exact; private TMPDIRs were empty. No arbitrary-descendant/global-idle claim is made.

## Evidence layout

source contains selected immutable source and reversal proofs, plus complete original two-file bytes. The actual product files live at their normal repository paths. driver retains the original bounded-controller lineage and exact selections. peers retains independent verdicts, checks and diagnostics. actual retains the complete AB/CD raw manifest payloads, including original outputs, bound drivers, admissions, separate custody, failed transport-display diagnostic, releases and readbacks. root contains exact Root acceptance/grant receipts.

references contains authentic original cohort manifests. Those preserve their original GCP paths and full membership; they are provenance references, not claims that every historical source/readset copy was duplicated here. COPY-ORIGINS.json names every selected copy. This package's MANIFEST.json defines its own actual membership. All omitted original cohorts remain unchanged at their recorded durable origins.

No standalone candidate planner run, native test, new routing rule, commit or public integration is implied by this packet. The existing docs/** rule already covers the proposed evidence prefix; the map is unchanged. Root owns the later publication and current-head planner admission.
