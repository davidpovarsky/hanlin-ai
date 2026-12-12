# Original TaskWorkspace UI run: dependency access failure

The one original hosted run [48948741841](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48948741841), job `150550670334`, attempt 1, executed source `3657b16492ab3309b52c689d56a984369c449c11`. It failed at package resolution with exit 74. This directory preserves that failure; it does not qualify the six UI selectors.

## What actually ran

The original media replay preparation generated the native project. Xcode 27.2 / 27B52, Swift 6.4.2 and XcodeGen 2.48.0 were recorded. Resolution could not clone the private original `davidpovarsky/task-visualization-kit` dependency at `c26ea9b07345e0950d2849830bb6e8883016d626`: `could not read Username for 'https://github.com': terminal prompts disabled`. Compilation and XCTest were not reached. The actual process record reports `INFRA_ERROR`, zero executed cases and no xcresult archive. All 28 unrelated workflow jobs were skipped.

The generated project contains A2UI, SwiftSoup, TaskVisualizationKit and the staged original HanlinPresentationSDK. It has no iTorahShortcutsKit dependency. The separate SDK580/PR61 access request does not establish permission for this repository.

## Evidence and limits

`ROOT_ACCEPTANCE.json` joins the exact provider, head, artifact and complete retained bodies. `SOURCE_AND_ACTUAL_REVIEW.json` documents the reader and full source inverse. `EXACT_INPUT_JOIN.json` binds the original 21 selected inputs. `raw/resolve.log`, `raw/process-status.json`, the generated project, actual toolchain and selector files retain the complete relevant diagnostics.

The exact 156,556-byte artifact has SHA-256 `2a7542973b66c50ec8d3833d48f152113b815cc0b38bab5b51aa0a6afd3463ea`. One read completed naturally in 0.79 seconds. All 23 members / 781,727 expanded bytes were read and checked. Eighteen complete path bodies / 10,826 bytes are retained; five large environment/proof bodies have hash, size and CRC records only. The ZIP itself was not durably published. No full prepared-source inventory custody or independent simulator/process closure is claimed.

The six selectors remain **NOT_RUN**, rather than framework failures or skips. The performance report's `COMPLETE` flag describes report construction; estimated savings are not accepted measurements. Earlier package acceptance is not promoted to mounted UI, domain persistence, actual Shortcuts/Share/Snippet, physical devices or release.

## Next step

Use the original owner's existing authorized cross-repository read route for the pinned dependency before another selected run. No source defect or new credential requirement has yet been established. The unchanged failing job was not retried.
