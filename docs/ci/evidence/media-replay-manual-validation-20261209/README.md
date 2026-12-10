# MediaReplay manual validation reporting

This local change adds reporting for the four dedicated MediaReplay fixture app, test, producer and runner paths. The report names the existing a2ui-media-replay-ui manual job and a2ui_media_replay_ui selector, records executionStatus: NOT_RUN, and lists only affected dedicated files. Automatic execution groups, workflow gates and GITHUB_OUTPUT are unchanged.

## Exact portable evidence

- Baseline: the frozen nine new methods against the original map/planner produced 3 passing methods and 6 failed methods containing 9 assertion failures.
- Original full-module candidate: the unchanged 60-second limit interrupted the 125-method invocation after 60 explicit ok outcomes. This run remains FAILED/TIMED_OUT.
- Two authorized remaining cohorts: 43 planner methods and then 22 infrastructure/ledger methods passed naturally under the same per-command limits.
- The raw logs establish a disjoint union of 125 explicit passing method outcomes across 60 + 43 + 22, with no completed method replay. They do not establish a single full-module PASS.
- The same frozen test bytes, six inputs and five protected Git metadata records were verified after execution. Separate later observations found both remainder PID/PGID pairs absent twice.

The independent source review is peer/REVIEW.json (b69ffefb). It did not rerun tests. The separate Root reconciliation is root/REVIEW.json (8dd8ccf5). All Apple/native and actual GitHub workflow execution remain NOT_RUN.

## Evidence selection

COPY-MAP.json identifies every selected original byte copy. This compact package preserves raw failures, timeout, remainder outcomes, driver/input/selection provenance, setup diagnostics and source review without duplicating every historical source/readset body. Copied historical manifests retain their original external cohort meaning; they are not manifests of the compact package. MANIFEST.json describes this package. Original physical source mode 0664 and Git mode 100644 are retained; copied proof files are 0644.
