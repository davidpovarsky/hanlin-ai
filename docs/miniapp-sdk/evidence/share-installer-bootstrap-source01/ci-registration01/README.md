# Original SDK installer CI registration

The local donor 47406eef24ddd939c6b2c276c5ab125080c6ca55 has one parent,
e959c3d227f2e078b1d9618e76f80221d9eac81f, and changes only
.github/workflows/build-ios26-unsigned-ipa.yml.

The change adds the original test_install unittest module to the existing
validate-hanlin-platform-phase1 job. The step uses the existing ci_router or
full-validation condition, existing LOG_DIR and upload, a 10-minute step timeout
inside the unchanged 60-minute job, and pipefail. The original ci_router mapping
sets run_phase1, so the unchanged job-level condition admits this step while
retaining the existing manual-diagnostic exclusions. No job, map, planner,
permissions, events, caches, installer source or test body changes are included.

## Actual validation

Exactly two existing validators were executed once each on the eleven inputs in
run/INPUTS.json. Both completed naturally with one PASS and no failures, errors,
skips, timeouts or signals:

- CICacheAndOptimizationTests.test_scenario_v_workflow_yaml_syntax_and_structure_intact
- ComprehensiveValidationInfrastructureTests.test_n_workflow_safety_and_permissions

PyYAML 6.0.1 was actually available. The syntax validator used its original
yaml.safe_load branch; its fallback was not used. The raw stdout/stderr, original
command records, summary, provider terminal, case ledger and separate paired
process/input custody are copied byte-for-byte in this packet.

The original process controls remained 60 seconds per child, TERM 5 / KILL 2,
180 seconds for the provider, 256 MiB child address space, and 8 MiB per output
file. Both recorded child PID/PGID pairs were absent in two observations. The
eleven source inputs, forty-five historical protected rows and two tools were
checked after validation. The normal commit then changed only its own expected
Git metadata. publication/READBACK.json joins every validated source byte to
the donor's Git blobs and confirms the clean one-path donor.

## Scope of acceptance

These are workflow source validators, not a GitHub Actions execution. This packet
does not replay or reclassify the separate full fourteen-method installer suite,
and does not claim native, generator, simulator or device acceptance. Root may
reuse these results after joining all eleven exact input identities on integration.
A later proof-only commit is not an additional test run.

## Retained diagnostics

The first postrun bookkeeping parser assumed an unittest docstring and PASS token
shared the method-header line. The original raw output instead put the docstring
on a second line. The diagnostic is retained, and the corrected ledger parser
authenticated the original complete output without rerunning either test.

The first commit preparation assumed an optional own branch reflog existed.
It stopped before git add or git commit. That diagnostic is retained; the narrow
metadata observer correction records absence of that exact optional path.
The subsequent ordinary one-file commit ran once and its known PID/PGID was
independently observed absent twice. No product or test change followed validation.

## Provenance

COPY-MAP.json records exact original artifact paths, hashes, lengths and modes.
SOURCE-INPUT-JOIN.json binds the actual precommit execution inputs to the donor
and references the original source/authority/driver receipts. Large source cohorts
are referenced by their exact digest rather than duplicated. run/INPUTS.json
retains its historical precommit own-index/reference values; it is not a claim
that these values survived the ordinary commit unchanged.

The proposed publication prefix is
docs/miniapp-sdk/evidence/share-installer-bootstrap-source01/ci-registration01.
The existing docs/** no-impact rule covers this proof prefix; product paths keep
their original ci_router routing. This packet has been prepared outside Git.
Root owns later proof integration and publication.
