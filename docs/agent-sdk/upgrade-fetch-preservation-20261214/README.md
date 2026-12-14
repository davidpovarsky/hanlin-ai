# Preserve the installed SDK when a revision fetch fails

The existing installer reset the generated profile and narrowed the sparse checkout before fetching a requested revision. If that fetch failed, the previous HEAD remained selected but its generated manifest and selected source materialization had already changed.

The update now resolves the requested commit before resetting the installed profile or sparse source selection. A failed revision fetch preserves the prior generated files, receipt, selected source bytes, sparse patterns, index flags and HEAD. This is a bounded revision-fetch correction; it is not a claim of a transactional rollback for every later installation phase.

## Source composition

- Current product base: `5f11585ded1d283ba953f196a969fc7ddfe3d2d1`, `integration/hanlin-ui-next-wave-79ca-f0c3921f`.
- PR81 original commits `1ccc1aaa2f5f22728154349ef143686cf3d8c5a3` and `d33229113fff0f5c0d8e35865a0232fadb0d70ca` were cherry-picked with their attribution and source-commit trailers as `d8698f0` and `4d122239df7900552632dd34d8aa2c5fa0a364bd`.
- Before composition, current `install.py`, its existing tests, `native_artifacts.py` and `generate_manifest.py` were byte-identical to the PR81 base.
- PR86 consent source and tests were already byte-identical in the current product base. They were neither reapplied nor rerun.

## Focused validation

The two new cases use real local Git repositories and the original installer. They do not use a network service, a live host SDK, Swift or native artifacts.

- Baseline: unavailable revision failed the preservation assertion; a successful local fetch passed. The failure observed removal of the selected source from the materialized index before the fetch error.
- Candidate: all six test methods that invoke `prepare_checkout` in the index-flags test module passed. This includes the two new failure/success cases and four existing preparation protections.
- Helper-only PR81 tests were not repeated; their original receipts remain in `consumer-index-flags-20261214`. No fresh whole-suite, native consumer or app acceptance is claimed.

Exact commands, source fingerprints, executed methods and platform are in `verification.json`; actual output is in `baseline.log` and `candidate.log`. The user-facing SDK adoption and release tasks remain open until their own consumer/native gates are satisfied.
