# Existing upstream pipeline: explicit pure POC controls

This change extends `.github/workflows/check-runtime-dependency-updates.yml` from the reviewed base `3249fce8570743688401efe39b93789e90bd996c`. It does not introduce another workflow or change an engine, producer, signing step, release owner, or runtime acceptance decision.

## Configured operation

The explicit `linux-poc-controls` operation selects one Ubuntu 24.04 job, with `contents: read`, an exact `${{ github.sha }}` checkout, and its own concurrency group. The original main dispatcher and broad updater exclude this operation. The original schedule, upstream operations, source profile selection, native producer, and SwiftPM paths retain their previous routing. The controls job does not invoke npm, a producer, Swift/Go compilation, a guest, a simulator, or a physical device.

The required suites are explicit. Missing source files, a skipped unittest result, a nonzero exit, an insufficient reported count, a changed tracked checkout, or a source SHA mismatch produce a failed receipt. No optional file-existence branch can silently omit a suite.

| Suite | Command and working directory | Minimum tests |
| --- | --- | ---: |
| Existing dispatcher and new operation/receipt controls | `python3 Scripts/Runtime/Tests/test_updater_dispatcher.py`, repository root | 24 |
| Existing VMM, benchmark and pairing controls | `python3 -m unittest -v test_vmm test_vmm_benchmark test_pairing`, `Scripts/Runtime/linux-poc` | 91 |
| Existing framework section comparator controls | `python3 Scripts/Runtime/Tests/test_framework_artifact_sections.py`, repository root | 24 |
| Compatibility controls | `python3 -m unittest -v test_compatibility`, `Scripts/Runtime/linux-poc` | 31 |

The dedicated job requires at least 170 tests across these four suites, with an unqualified unittest `OK` for each. Each suite has a 120-second process timeout; the job has a 10-minute ceiling to accommodate all four bounded suites and artifact retention. It stops at the first failing suite and retains the failure. It does not repeat, replace, or replay a suite.

The original updater test step and the guest entry of the original source matrix also include the 91 POC controls, the comparator controls, and compatibility controls. The kernel matrix entry does not duplicate those tests. The source checkout adds `Scripts/CI` because the existing benchmark evidence parser imports the existing statistics module at import time. The checkout already includes `Scripts/Runtime` and the workflow needed by dispatcher/source-profile tests.

## Evidence from a future actual hosted run

The inline step writes `build/upstream-updates/linux-poc-controls/receipt.json` before qualification. It records the actual run ID, attempt, source commit, workflow reference, Python executable/version, platform, complete Runtime/CI tree identities, selected file SHA-256 values, planned suite commands, and executed outcomes. Each executed suite retains separate stdout/stderr with byte counts, SHA-256 values, exit status, elapsed time, and the unittest-reported count. The same file hashes and pristine tracked checkout are checked after success. A failed qualification or suite retains the error and raw traceback. An `always()` artifact step retains the output on success or failure; missing output is itself an error.

`runtimeAcceptance`, `physicalDeviceAcceptance`, and `distributionAllowed` remain false. Passing these pure controls would validate these control contracts on that hosted source only. It would not transfer prior native measurements, establish product integration, or satisfy physical-device, licensing, or distribution gates.

## What was actually executed during this change

Only the narrowly affected dispatcher/receipt tests were run locally on Mac1. The tests evaluate the actual workflow predicates and embedded Python with synthetic GitHub, Git, platform, and child-suite endpoints. Their child output is explicitly synthetic; it is not evidence that the 91 POC, 24 comparator, or 31 compatibility tests ran in this lane.

The first retained run executed 24 dispatcher tests: 19 passed and five new receipt-controller tests failed. The failure came from `platform.platform()` using a subprocess for processor identity while the test had mocked all `subprocess.check_output` calls as Git-only. The fixture now explicitly supplies synthetic platform identity. A focused second run executed those five tests and passed. The original 19 passing tests were not repeated for that fixture correction. The original raw failure and exact tested source snapshots are retained.

The final source/controls receipt documents the subsequent mandatory compatibility wiring and its focused validation. The comparator prerequisite is the frozen `e963164ec459722731803cf19ca8a85765fee0c2` source, integrated by root at `4c5c77755ea187208a2b211407c9c6a2324a5fbe`. The compatibility prerequisite is frozen `181dd383930693f38ac7d0f995324f30c1f72f63`, with 31 controls and the unchanged total count of the existing pairing suite. The workflow names all 15 compatibility data/fixture files explicitly, alongside the modules and other selected inputs: 38 required file hashes in total, plus the complete Runtime/CI Git tree identities. These prerequisite modules were read from their exact Git objects for the final inventory, without executing their tests.

The final five-control run passed with all four required suites configured. A subsequent exact source-body comparison detected one extra final newline in the workflow's existing native job. The extra newline was removed, and whitespace-only blank lines in the new job were normalized. The commit formatting guard then caught one extra final newline in the dispatcher test file; that newline was also removed. The extracted tested inline controller, every test AST, and every command remain unchanged. The original source-comparison and formatting-guard failures are retained; the control suite was not repeated for these text-only corrections.

The source comparison is separately reproducible with `python3 docs/runtime/linux/upstream-poc-controls-ci-20261208/inspect_workflow_scope.py`. It compares against the immutable base and confirms all 15 original test method ASTs, the original dispatcher Python, three unaffected job bodies, all ten source-producer helper calls and their profile flags, and the original `original-0801` default.

## Separate bounded toolchain observation

While the compatibility fixture list was pending, the owner requested a read-only check of existing Xcode installations. `toolchain/` retains the exact requested inspection script and raw outputs from both Macs at 17:39 UTC. Only `/Applications/Xcode*.app`, their bundle metadata, named toolchains, and platform SDK directories were inspected; the only tool invocation was each installed `clang --version`.

Both Macs expose Xcode 27.0 (27A266a) with clang 2100.3.34.2 and the macOS 27.0 SDK (26A425), plus Xcode 27.2 (27B52) with clang 2100.4.1.1 and the macOS 27.2 SDK (26B118). The published-artifact toolchain reported by the separate DWARF investigation (Xcode 26.6, macOS 26.5 SDK, clang 2100.1.1.101) was not found in these inspected paths. This is scoped absence, not a search of other installation locations or a hosted-runner finding. No toolchain was installed or selected, and no build was run.

No hosted CI run was dispatched by this lane, and no green GitHub status is claimed here. Root must integrate the frozen comparator and compatibility sources before dispatching the explicit operation at one final source SHA. The new job deliberately fails if that integrated head lacks a required module or fixture.
