# Release-bound native POC observations

This change fixes an actual metadata admission bug in the original upstream monitor.
A valid SHA-256 previously proved which receipt was read, but the loader did not
compare the receipt's upstream revision with the candidate release. A new candidate
could therefore report the old release's native pass without executing that release.

## Actual validation

On 2026-12-08 at 12:18 UTC, two new cross-release controls were run against the
unchanged loader on base `d46f03c37d839caa37f93183f702d457ea774a0e`.
Both failed with “Missing expected rejection”: synthetic 0802 release identity
plus the authentic, hash-valid 0801 R5 receipt was accepted as either
`EXECUTED_PASS` or `REUSED_VERIFIED_PASS`. The exact command, times, code hashes,
exit status and raw output are in `before.json`, `before.stdout` and
`before.stderr`.

After the fix, the single focused monitor suite passed **48/48 controls** under
Node v24.22.1. `after.json`, `after.stdout` and `after.stderr` retain the exact
execution receipt and raw output. There was no native runtime execution, source
producer build, performance rerun or product acceptance in this validation.

The retained original R5 receipt remains unchanged at
`Scripts/Runtime/linux-poc/evidence/20261208/native/native-poc-summary.json`,
SHA-256 `134a3ceda312a99cc3f2f9853ff19c89c9193deb0d70d71e287f9e595b12f65e`.
The historical candidate fixture is a byte-preserved copy of the 0801 candidate
used for this regression, independent of the current official latest candidate.

## Loader behavior

The existing bounded, safe-path and SHA-256 checks remain. Native POC receipt bytes
are retained within that same 1 MiB limit and parsed only after their content hash
matches. Both native pass statuses now require:

- `schema_version === 1`;
- original receipt `status === "EXECUTED_PASS"`;
- `canonical_full_native_probe_passed === true`;
- `upstream_revision === candidate.release.revision`.

The subject is the consumed release revision, not the monitor's moving main
revision. A genuine old observation can remain valid for that same release even
when main moves. It cannot qualify another release simply because its receipt
bytes remain authentic.

Successful native checks report `CONTENT_HASH_AND_RELEASE_VERIFIED` and the
explicit `releaseRevision`. Other reused gate types are refused until a supported
release-bound receipt schema exists. Existing non-native executed observations
retain their content-hash-only semantics; this change does not define acceptance
schemas for their independent gates.

The tests keep a genuine 0801 positive fixture, cross-release rejection for both
pass labels, an explicitly same-release reused positive, hash-valid invalid-status
and invalid-schema cases, and a new NOT_RUN candidate without any historical
evidence file. The synthetic later revision is deliberately not a claim about the
official moving 0802 ref.

## Scope and limits

This is declared receipt identity binding, not an independent issuer signature,
a binary-content equivalence proof or a license decision. The historical summary
does not itself contain all consumed framework archive digests. Product dependency,
automatic promotion, native acceptance and distribution remain false. Canonical
registry/candidate updates and archival of historical production metadata are
owned by the integration coordinator, outside this patch.
