# Brotli Location retention correction — 2026-12-13

## Defect and original requirement

The canonical collector deliberately retained a raw `Location` header in a trace labelled `privateOnly: true`, while keeping only length, SHA256 and disposition fields in its public receipt summaries. This was an explicit private retention boundary. The existing Linux archive workflow uploads the complete bound, outer and output directories on success or failure, so the private filename alone does not enforce that boundary. V11's dependency table already records this public-artifact blocker for Brotli, Zstd, XZ and nghttp2.

The concrete producer is `collect()`: for a single Location of at most 8192 UTF-8 bytes, it assigns `hop['privateLocationValue']` before it validates the HTTP status, allowed host/path or redirect budget. Its `finally` then writes `http-hop-trace.private.json`. An unexpected signed or query-bearing Location can therefore be persisted even when the exact-policy gate correctly refuses it. The receipt and stdout contain the trace's identity; the workflow can expose the file itself by uploading the enclosing directory.

This successor changes that retention contract explicitly: it does not persist the raw header value. It records `privateLocationValueOmittedForPrivacy: true` in the same bounded branch. The trace filename, private classification and identity mechanism remain. Existing Location field counts, all length/SHA256 identities, header digest, hop decisions and receipt summaries remain intact. Runtime validation still compares the original in-memory value with the exact fixed allowlist.

No existing collector predicate reads the persisted raw-value field. For the single allowed Location, the known fixed literal and its SHA256 permit the same identity comparison; an unknown refused value does not earn custody. The candidate deliberately gives up the raw string as a forensic retained field. It does not alter any existing historical evidence.

## Exact source and candidate

The source is the published canonical copy at `davidpovarsky/hanlin-ai@9e8c98a4850fd2656d9f98f0f223de15eedf75c1`, prefix `docs/runtime/linux/brotli-gcp-source-20261209`.

| Object | Bytes | SHA256 |
| --- | ---: | --- |
| Baseline collector | 38,785 | `e4461f5b4783842f531d36f5326c1469cb83dcc2032803912e11a3ac7d99a007` |
| Candidate collector | 38,794 | `07f12c2123f23d068b7453d68caf4ef1ed0d66c6a98aa267676bebcbc90d3778` |
| Baseline plan | 9,332 | `1c1f53b16075d582cf4fee3be71c2200e5d418daa4d0b62553c26ddd0c6be356` |
| Candidate plan | 9,332 | `7793d20b4b70201f1d8056a6c66403ace7f56abb1aa184fc2405fe36b6a6796c` |

`candidate.diff` contains one collector assignment change and one plan digest replacement. The plan records the changed collector's real digest; it is not represented as the unchanged original collector. Full inverse byte comparisons succeed for both files. All sixteen other function/class definitions are identical. Every runtime predicate, request/redirect limit, header cap, compressed/expanded/storage/notice cap, source-reference comparison, checksum, tar inspection, timeout and closeout operation remains unchanged.

The exact route remains the original GitHub tag-archive URL, followed only after an observed single HTTP302 to the exact fixed codeload URL. At most two GETs, one redirect, no retry or alternate, and the shared120-second transport budget remain. No workflow or original frozen collector was changed.

The historical source commit `df2005ba510496690bc1541eec7cbb85e3552a44` is provenance, not a newly available runtime checkout. The one allowed original GCP catalogue read returned128; the earlier GitHub read set returned404. Neither was retried. The original full-Git binding and private outer remain unavailable. This isolated successor is **SOURCE PREPARED, NOT ADMITTED**, and has no published runtime or workflow binding.

## Executed synthetic evidence

One local campaign ran at05:50:01 UTC. The retained result records0.2999801830010256 seconds. It invoked the original `main()` and `collect()` definitions for eight synthetic cases on the baseline and the candidate: sixteen `main()` invocations, each using the original JSON writers and finalizer. The raw result's `originalFunctionInvocations` field denotes those sixteen top-level `main()` calls, not a count of helper calls.

The cases cover a disallowed query-bearing Location, one allowed redirect followed by a checksum refusal, a second redirect refusal, unsolicited Location on HTTP200, Location on HTTP418, multiple Location fields, a Location over8192 bytes, and a non-ASCII Location.

The baseline persisted a raw Location in six cases and the synthetic secret marker in five. The candidate persisted neither in all eight. Every pair has the same expected failure, simulated GET sequence, synthetic timer calls and complete hop trace after removing only the old raw-value field and the new omission flag. The original stdout and exception messages are retained for every case. The candidate checks scan all output-file bytes and stdout/stderr for the synthetic marker, and inspect the trace for any raw-value field.

All sixteen collector results are expected `FAILED`/return1: the retained result and case outputs show those original gates refusing exactly as specified. The author observed the privacy test runner's external exit0 in the conversation, but no standalone raw execution receipt was retained for that outer result. This is not archive or custody acceptance. The allowed-redirect control uses a deliberately non-archive body and retains the original recipe SHA512; the unchanged checksum gate rejects it before the archive inspector.

HTTPS connections/responses, Git responses, reference authentication, clock and timer boundaries are synthetic. Main's local frozen-file/plan/reference checks run against isolated fixture copies; each fixture plan changes only its output-directory literal to an owned local path. Source bodies and the original reference map remain exact. No actual network, native Git, real reference authentication, codec or archive inspection occurs. An audit hook rejects unexpected socket connections/address resolution or process launches. The author observed an external `timeout`20-second command with a separate2-second TERM/KILL grace and exit0 in the conversation. No standalone raw receipt of that command or its exit was retained. The independently retained result and sixteen case outputs establish their recorded outputs and harness timestamps; they do not independently prove the external timeout invocation or exit. The reported outer bounds concern this local harness; collector runtime limits are unchanged.

`evidence/synthetic-result.original.json` is78,530 bytes, SHA256 `116063ee80a7adc52a5d6de921b6263d19559bc40f53b336680645f28e0cce31`. Its case entries identify the actual staged source, stdout, stderr and all persisted output files. The full raw synthetic evidence remains under `evidence/cases/`. No successful control was rerun.

## Remaining acceptance boundary

This correction removes the identified raw-Location trace leak. The complete artifact set is not granted public release by this source proof; original response-body and other header retention policies are unchanged and the existing artifact/privacy admission remains with the root. No HTTP, Git import, collector dispatch, private-value export or new hosted profile was performed. There is no BUILD, native-product, physical-device, TestFlight, licensing or distribution acceptance. Custody remains243/266, with G0/G1/G6 open.

Nevo owns this isolated source preparation. Avner owns independent review. Matan remains the sole publisher and dispatcher.
