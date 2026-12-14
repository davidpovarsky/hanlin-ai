# SDK installer review follow-up — 2026-12-14

This follows the independent source review of PR 81 at
`1ccc1aaa2f5f22728154349ef143686cf3d8c5a3`. The original candidate and its
13-method evidence remain preserved in the parent commit. No merge, full SDK
installation, Swift build, native UI, device, CI or release acceptance is claimed.

## Findings and fixes

1. Git records the owner's executable bit. A hidden change from mode 0755 to
   0655 must be refused even though group/other executable bits remain set.
   Conversely, 0644 to 0655 is not a Git executable-mode change. The guard now
   uses `stat.S_IXUSR`, retaining `core.filemode=false` behavior.
2. `git status` and attribute-aware `hash-object` can run a consumer's external
   clean/process driver. Before either operation, the original edit guard now
   queries attributes for materialized tracked regular files and refuses a
   declared `filter`. It changes no configuration, attributes, contents or index
   flags. Built-in Git EOL normalization remains available for accepted paths.
   The check deliberately fails closed for every reported filter value,
   including explicit unsets. `check-attr --all` also catches a driver literally
   named `unspecified`; an omitted sparse file remains omitted.
3. Text-mode subprocess output normalized CR/CRLF inside NUL-delimited file
   names. An edited materialized skip-worktree path could then look absent.
   A small binary subprocess helper now preserves the exact filesystem spelling
   for `ls-files`, `check-attr` and porcelain status using `os.fsdecode` and
   `os.fsencode`. The general text command helper is unchanged.

These are local synthetic Git fixtures, not evidence that Hanlin currently has
such filenames or that a consumer's live checkout uses custom filters. The
external-filter refusal applies to the ownership guard; this change does not
redesign cloning or every Git operation in the installer.

## Focused validation and preserved failure

The corrected four new regression methods ran against the exact published
installer from `1ccc1aaa`: **8 failure records and 4 errors**, zero skips.
Subtests produce more records than the four test methods. This baseline uses
installer SHA-256 `fa76aeec5c675be7bca58de205a28ff17c9a8ae7c122e92581ce8f3540c76ad1`.

All 17 methods were then exercised against the corrected guard. Sixteen methods
passed. The filter-specific method failed because its fixture installed the
filter before `update-index` set the flags, so setup itself ran the harmless
marker-writing filter. The raw failed run is preserved. The fixture now sets
flags first and explicitly verifies the marker is absent before invoking the
guard. The focused rerun of that method passed all four cases: unflagged clean,
assume-unchanged clean, skip-worktree process, and a driver named `unspecified`.

The same installer bytes were used in both candidate runs. The remaining 16
passing test methods, common fixture/helpers, native-artifact helper, toolchain
and environment did not change. Their passes are reused; they were not rerun.
`review-filter-fixture-correction.patch` reconstructs the exact test-file delta
and its SHA-256 identities are retained in `review-verification.json`.

**Aggregate evidence covers 17 methods; no single green full-suite run is
claimed.** This is a focused source-development receipt, not native acceptance.

- Environment: Python 3.12.16, Git 2.56.1, Linux x86_64.
- `review-baseline-corrected.log`: exact published installer, four regressions.
- `review-candidate-initial.log`: 16 passes and the fixture-setup failure.
- `review-filter-candidate.log`: corrected filter method, focused pass.
- `review-verification.json`: source identities, counts and reuse basis.

Candidate installer SHA-256:
`2dae74c6debab2e592409995c76355e0692fc82ee2b49492339ece2b9ddfdb39`.
Final tests SHA-256:
`6b7745b03155e8e6a8c26ffd44b76b3f470744d987067d8da4c79c8cb868e6a6`.

Worker: Naama, `agent-37be6e42923847b99600e316c48b287f`, under Matan in
`conv-cbd5a77eded242d49a64f3ff84d37fe9`. Review corrections were requested by
Matan after Elad's independent review. Independent review of the final source
remains an integration handoff requirement.
