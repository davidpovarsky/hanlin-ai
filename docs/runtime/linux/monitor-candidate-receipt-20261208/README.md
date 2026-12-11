# Candidate native receipt support in the existing upstream monitor

The existing monitor now recognizes the authenticated candidate-native receipt shape used by the measured 0802 host probe, while preserving the historical R5 receipt branch. This change binds retained observations to their declared inputs. It does not promote a runtime, authorize distribution, or turn host evidence into physical-device acceptance.

## Problem and scope

At base `c435871397755257b0a515d49beb7c726c6208af`, the loader accepted the historical `schema_version: 1` R5 receipt with its canonical result flag. The actual 0802 summary uses `schema: 1`, an explicit producer identity, two asset identities, and twelve check rows. The old loader therefore correctly refused to bind that unrecognized shape.

The immutable measured summary remains at `Scripts/Runtime/linux-poc/evidence/20261208/candidate-0802/candidate-poc-summary.json`, SHA256 `44af05943577496c6f6666ead828df596dc80237eea455bd3c0317d1b82eae2d` (5,997 bytes). Neither it nor the canonical `UpstreamCandidates/swiptermkit.json` registry file was edited. A separate fixture binds those exact bytes for controls; it is explicitly marked as a test fixture.

## Added validation

The new branch requires `schema: 1` without R5 schema/result markers and an `EXECUTED_PASS` receipt. The release tag and revision must equal the monitored release. The producer must equal both the source revision and the binary-tag revision. Consumed identity and unchanged-source declarations must be literal `true`; rewritten output must be literal `false`. Required identity digests, source hashes and consumed-binary metadata must be present and well formed.

The receipt must contain exactly twelve distinct named checks, each passed and without an error field, with a declared count of twelve and zero failures. Both top-level and row-level JIT declarations must be disabled and unprepared. The native boot must identify the original native kernel on a macOS host. The concurrency row must identify one runtime and eight guest processes, confirm the readiness barrier, and retain the eight exact distinct worker outputs in their canonical order.

The summary must contain exactly the runtime and kernel assets. Each URL, SHA256 and byte count must equal the corresponding current manifest archive component. Product, physical-device, distribution, G0/G1, security, full-rebuild and performance-comparison claims must remain false. The loader output retains its existing monitor-only acceptance restrictions.

The historical R5 branch retains its canonical executed-pass and exact-release checks. Mixed schema markers, borrowed candidate/R5 fields and unknown shapes are rejected. Existing bounded-file, path ownership, symlink, streaming SHA256 and unsupported-reuse controls remain in place.

## Executed controls

The pre-fix focused control executed two cases: historical R5 passed, and the unchanged actual0802 receipt failed with the unsupported canonical-schema error. Raw results are in [before.stdout](before.stdout), [before.stderr](before.stderr) and [before-execution.json](before-execution.json).

After implementation, **120 focused monitor controls passed, with zero failures and zero skips**, on Node v22.23.5. They include the unchanged actual0802 summary, explicit verified reuse, original R5 compatibility, actual0801-for-0802 rejection, changed producer/artifacts, false or missing identity declarations, JIT contradictions, missing/duplicate/failed/unknown check rows, altered boot/barrier semantics, unauthorized acceptance claims, changed retained bytes and original path/hash controls. All twelve required rows have an omission control.

[after.stdout](after.stdout), [after.stderr](after.stderr) and [after-execution.json](after-execution.json) bind the final exact source bytes. The initial 120-pass run is also retained under `after-initial.*` and `after-initial-execution.json`; a final run followed removal of one accidental trailing blank line in each authored source so the final receipt matches the committed bytes. This is a finite Node loader/fixture test suite. No runtime, guest, source producer, simulator, or physical-device test was rerun.

## Interpretation and integration

A candidate binding produces `CONTENT_HASH_RELEASE_PRODUCER_AND_ASSETS_VERIFIED`, the declared release/producer revisions, twelve validated check identities and the two matched asset records. This reports content and declared receipt consistency; it does not independently establish an issuer, source/binary equivalence, or new engine execution. Historical R5 output retains `CONTENT_HASH_AND_RELEASE_VERIFIED`.

The coordinator can separately update the canonical monitor gate to reference the unchanged actual0802 summary after reviewing this fix. This lane does not make that registry change. Both acceptance families remain false in monitor output. No parallel monitor, package manager, runtime, queue or promotion mechanism was introduced.

[contract-and-results.json](contract-and-results.json) records the concrete contract and exact source/receipt identities. [manifest.json](manifest.json) hashes every retained evidence payload, excluding itself. Source and fixture hashes in the execution record are also checked against the committed Git blobs at handoff.
