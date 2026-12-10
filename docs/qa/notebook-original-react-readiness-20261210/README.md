# Original React bridge readiness regression — 2026-12-10

Source commit: `7a965a06967da791cf5eec3c71709fad5dd2bb20`, isolated from original Hanlin `4c82825f28eb539fa2ce22885dc9ac5c72aa935d`.
Owner: `[SUBAGENT /root/ui_upstream]`, conversation `conv-010da43911c748439d4d1c5e92a92114`.

## Reproduced behavior and change

The original ResizeObserver callback could publish height without a current renderer. The controlled endpoint reproduces an initial height rejection followed by a late `Presentation closed` error after admission. The correction requires the active original React channel and generation; late height rejections cannot report onto replacement content. A genuine rejection from the current generation remains visible. Native commit and media-policy guards are unchanged.

## Executed evidence

| Execution | Result | Raw evidence |
| --- | --- | --- |
| New lifecycle regression against original source | 0 PASS / 8 FAIL / 0 skipped | `before-regression.tap` |
| Identical regression against corrected source | 8 PASS / 0 FAIL / 0 skipped | `after-regression.tap` |
| Original affected JS fixtures | 51 PASS / 0 FAIL / 0 skipped | `original-affected-tests.tap` |
| Original locked asset generator | exit 0 | `original-generator.log` |

The before/after files preserve Node's default reporter verbatim despite their `.tap` extension. The original affected-fixture file is TAP. Its 51 invocations include the original bridge fixtures and their invocation-amended execution; these are separate inputs, not 51 distinct test methods. See `AFFECTED-TEST-RUN.json` for the exact command.

`PROVENANCE.json` records hashes, exact lock, unchanged generator and amendment, installed package versions, toolchain and evidence members. The generated catalog manifest differs only in its bridge hash. The source worktree was clean after commit and the exact source commit was pushed and read back from GitHub.

## Acceptance boundary

The lifecycle regression controls the WK endpoint, ResizeObserver callback, DOM geometry and React DOM mount. It executes the shipping bridge with the original interpreter and libraries. It proves JavaScript message ordering and generation fencing; it is not real React layout, browser, WKWebView, UIKit, mounted14 or physical-device acceptance. The earlier original59 result remains 38 PASS / 21 FAIL until the combined candidate is accepted by the native owner. No product pin, final merge or release is included.

## Retention

These closed raw records are retained in this Git commit and on the existing GCP evidence path. No encrypted Development Archive upload/readback succeeded in this handoff, so none is claimed. The native owner may archive them through an existing authenticated host when available; preserve the exact member hashes.
