# Integrated original portable CI gate

One original broad invocation ran on commit ed143dd0d90e608058d33e5049e533640048fef4 and routing map 523da8fe8d72159c7190aa970526a0ac145104f384405361e92b8645819f6ff0.

## Actual outcome

- 835 unique test identities: 833 PASS, 2 SKIPPED, 0 FAIL, 0 ERROR.
- Original command: python3 -m unittest discover -s Scripts/CI/Tests -p 'test_*.py' -v.
- Unittest body: 109.454 seconds. Transport: 113.51 seconds.
- Natural exit 0; no timeout, cleanup signals or automatic retry.
- Original limits remain 180 seconds, 5 seconds cleanup and 220 seconds requested transport. The original workflow job has 60 minutes; that is a separate bound.
- Final independent read verified all 9 recorded test/controller/parser/previous-observer PIDs and 4 process groups absent twice.
- Current source and map remained exact and clean. All prior failure and broad-run proof hashes were retained.
- GCP test forecast of 1 GiB was released by msg-9a2b928486d249a8b69c86f313f0f363 after closure. The new full detached checkout retained 852,570,112 allocated bytes.

## Skips retained

1. test_expo_xcframework_preparation.TestExpoXCFrameworkPreparation.test_staged_artifacts_have_valid_plists_only_ios_slices_and_no_broken_links — Artifacts directory is not staged.
2. hanlin_python_packaging_acceptance.PythonPackagingTests.test_real_flit_backend_download_build_install_and_import — explicit real PyPI/backend integration.

Neither skip is converted into PASS or native acceptance.

## Reporting correction, with originals preserved

The first raw parser output, UNIQUE-CASE-LEDGER.json (6404bc27), correctly reported all 835 actual outcomes but had exactCurrentSetReconciled=false. The expected metadata writer used read_text().encode() for source hashes. That normalized 54 CRLF pairs in the unchanged test_diagnostic_stage_comparison.py, producing the wrong expected source hash for its six methods.

PARSER01-METADATA-DIAGNOSTIC.json proves that the real raw-file hash matched both original and actual-run preflight. CURRENT-CASE-DEFINITIONS02.json corrects only the six expected hash fields. reconcile_broad_cases02.py differs only in input/output filenames; its parsing body reverses exactly. UNIQUE-CASE-LEDGER02.json (236b1de9) is the accepted ledger: identical outcomes, exactly six source-match flags corrected, and complete=true. The original definitions, failed reconciliation, raw log and actual RESULT remain unchanged. No tests were rerun.

## Source and ownership

The original RUN-ONCE.py was reused with only three W/E/COMMIT literal replacements; all six functions and the complete process/deadline body remain exact. The original reporting parser uses the same logic, with an expected set comprising all 834 old method ASTs plus the one previously reviewed Expo routing method. Expected definitions are not predicted outcomes.

Worktree: /mnt/development/projects/worktrees/hanlin-ci-router-integrated-3be487f3.
It is a clean full detached checkout with 24,908 tracked entries and no skip-worktree entries. The old dirty 3da0 checkout and root WCI were untouched. The 815/107 failures and previous 834-result cohort are preserved, not added to this run.

This is portable CI evidence only. No Swift/Xcode/device/Simulator gate, Mac allocation, source edit, test assertion change, Git publication or root WCI change occurred in this execution.
