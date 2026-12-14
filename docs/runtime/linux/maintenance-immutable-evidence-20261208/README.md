# Preserve immutable Linux evidence in the original updater

The original pinned Renovate 44.239.1 file matcher selected **four frozen Swift manifests** from the new Linux evidence directories. A future update proposal could therefore rewrite historical input files whose bytes are bound to execution receipts.

Two narrow ignore paths were added to the existing .renovaterc.json:

- Scripts/Runtime/linux-poc/evidence/**
- docs/runtime/linux/**

The active POC, production consumers and Scripts/Runtime/upstream-sources.json remain eligible. The original complete dependency inventory still records evidence manifests; this change controls update proposals, not source inventory or evidence retention. No second updater or automatic promotion was introduced.

## Actual verification

The retained verifier loaded the installed original Renovate getMatchingFiles implementation and its own Swift/npm manager defaults, using the already pinned Node24.22.1. It compared the original and candidate configurations over **197 tracked paths** selected by exact Package.swift/package.json names plus the original source registry.

Before the change, Swift selected51 paths including4 historical manifests. After it, Swift selected47 with zero historical manifests. The88 queried npm package manifests were unchanged. All queried paths outside the two evidence prefixes retained the same selection; the active POC, original Node Host and source registry remained selected.

This is a bounded test of the real updater's file-selection code, not a full networked Renovate extraction or live update PR. npm workspace YAML and other non-selected filename forms were outside this query. The reported zero network/native/update operations describes the verifier's requested operations, not independent network telemetry. Product admission remains false.

The first verifier attempt found that the sparse worktree had not materialized .renovaterc.json and exited before matching. Its output is preserved. The exact existing Git blob was then materialized in this owned worktree and the unchanged verifier completed. No engine or build tests were repeated.

## Reproduction and retention

matching-proof.json and stdout preserve the executed result; execution.json records the exact command and timestamp. original-renovate.json and candidate-renovate.json preserve both configurations. The original matcher and verifier SHA256 values are recorded.

To reproduce the red/green comparison, use a new isolated checkout of the recorded source801bebd709ca87d8f0cc6bf3dafb7cb266ba4502 with its original configuration, the pinned original tooling, and a new empty output directory. Pass those paths to the retained validate-renovate-evidence-paths.mjs. Do not overwrite the retained proof files or revert the live configuration. Running this historical red control against the already protected configuration intentionally fails its before-change precondition.
