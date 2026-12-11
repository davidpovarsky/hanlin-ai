# Independent npm failed-result review

The immutable result at commit 0ceeea28bce848b9b5b488a17b3523a1e63ed5e3 is consistent with the saved first failure. The original collector stopped with aggregate notice retention cap exceeded; both outer and terminal records report exit 1. This review adds zero accepted source-custody rows.

All 45 frozen result files, 44 manifest payloads, 132 projection mappings and 33 exact retained text copies were reconciled. The partial inventory has 35 rows and 32 notices totaling 90,266 bytes. The 9,742-byte package/LICENSE is retained, while the later required-root-license guard is recorded as not reached.

The notice count equals its 32-file limit. Retained bytes remain below the separate 4 MiB limit; the generic failure message does not establish byte-limit exhaustion. No next archive member was inspected.

This peer reads saved text and identities only. The archive was not opened, rehashed or reparsed, and no collector, request, test, job or process observation was repeated. Cleanup is limited to recorded leader reap, one later numeric-PID absence and owned temporary-directory emptiness.

The frozen operation remains at 222 accepted rows with 44 unresolved. Separate GNU12 acceptance is outside this review. G0, G1 and G6 remain open. The original failure, historical labels and partial evidence remain unchanged.

Only safe projections are published here. Raw readers, tracebacks, host values, runtime identifiers, arguments, environment and terminal output remain private. Reader corrections are described using logical fields and digests.
