# Preserve bounded API diagnosis on the original snapshot failure

## Scope and evidence

The original V11 native59 recovery02 produced one complete valid sample, then its existing 3-second snapshot child timed out during simulator startup. The subsequent insufficient-retry-budget error retained no API-stage diagnosis in the final abort receipt. A later idle trace completed all1493 process observations in about93 milliseconds of bracketed API time. That does not establish which call blocked during the failed cold boot.

This contribution records only API operation/stage, PID/flavor where applicable, and monotonic time. The child keeps and emits metadata records; the failure receipt retains at most32 allowlisted records. Arbitrary stderr, argv, environment and API return values are never copied into the diagnostic field. Parsing is bounded to the final256KiB and512-byte lines; malformed/extra fields, nonfinite times and unknown operations are rejected.

The original PublicLibproc adapter is byte-identical. A tracing subclass forwards its exact return values and exceptions. The owned-detail operation includes the original taskallinfo and rusage sequence; nested proc_pidinfo stages distinguish that call from the remaining detail work. This is diagnostic granularity, not a claim about the API that caused the historical timeout.

The existing exception context chain carries the trace through the unchanged insufficient-retry-budget branch. Completed child errors carry the same sanitized tail. Only abort receipts gain the diagnostic field; the trace cannot produce a good LIVE sample or substitute zero/missing memory.

## Unchanged acceptance semantics

The original process census, known/unknown exit handling, old-zombie rule, birth checks, exact launchd UUID/path qualification, owned graph/group selection, resource metrics and caps, native59 source/tests, command3s, metadata4 attempts, LIVE8s and original cleanup ownership remain unchanged. No new process group, retry, timeout, signal, simulator or runtime is introduced.

The original65 guard tests and fixtures remain byte-identical and were not rerun. TRACE-IMPACT.json records the unchanged original definitions and source fingerprints. Their prior accepted results remain the evidence for those unchanged behaviors; they do not provide native qualification of this tracing contribution.

## New executed check

One GCP unittest performed a real original3-second child timeout. Its inert API-stage records tested bounded retention and sanitization through the original insufficient-budget exception; it verified exactly one subprocess, the original timeout value, direct-child reaping, no scope mutation or LIVE publication, completed-error propagation, and exact callback return/exception forwarding. The real timeout used an inert process; no Apple API or native test was executed.

TRACE-QUALIFICATION.json binds the helper, test and raw log. The next useful check is the coordinating parent's next original59 attempt after actual resource/GUI handback, with this exact helper hash. No separate cold-boot campaign or native acceptance is claimed.
