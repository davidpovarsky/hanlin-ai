# OpenSSL private Location evidence: source-only revision

This successor adds one bounded private evidence block to the original one-request OpenSSL collector. It preserves the declared release-asset URL, recipe SHA512, archive identity, authentication, original status/body checks, parser, caps and timers. It does not follow or interpret Location.

The closed original request returned HTTP302 and retained the Location header name without its value. That failure and its zero custody addition remain immutable. A distinct future root-authorized request may produce the same HTTP302 failure while retaining the evidence that was missing.

## Private retention

The new block runs only after the unchanged original header admission. It records response status, Location count, ordered UTF-8 byte counts/digests and an explicit outcome. A complete value is stored only when exactly one Location field exists and its returned string encodes to at most8192 UTF-8bytes. An empty single value remains an observed empty value. Multiple fields retain identities only; an oversize value retains its identity only. Neither case is silently truncated or selected. These identities describe unmodified HTTPResponse.getheaders() values, not original wire bytes.

The raw value exists only in location-evidence.private.json inside the new owned output. The ordinary receipt receives compact outcome/count/identity metadata, never the value. The original safe-header allowlist is unchanged. The existing write_json metadata limit, restrictive output/umask behavior, request alarm, owned-storage guard and exception closeout remain.

## Exact source delta and limits

Four identity literals change, one fixed LOCATION_CAP constant is added, and one block is inserted into collect. Removing that block/constant and reversing those four literals restores every original byte. All14 helper/class definitions plus authenticate_references, imports and existing numeric caps are unchanged. main differs only by its unit string.

New evidence I/O consumes the existing deadline and storage allowance. An I/O failure or cancellation can stop before body handling through the original exception path; no fallback or successful-run equivalence is claimed for that case. The original status302 error-prefix read/refusal and status200 body/SHA512/archive logic otherwise remain exact.

## State and next review

No target import, test, request, archive read, actual-path probe, capacity/process/job/device operation or root mutation occurs in this preparation. The separate coverage-assessment lists unexecuted focused cases for independent review and a later root decision. No generic runner or redirect policy is introduced.

Historical original source234/32 and original failure235/+0 remain distinct from the root-supplied237/29 preparation checkpoint. This source adds0 custody rows and grants no G0/G1/G6, product, security, licensing or distribution acceptance. Root alone may review, bind the original outer, authorize and dispatch a distinct operation.
