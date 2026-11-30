# Original System widget Home-icon correction

## Source and scope

Source commit: d116ecd97e44af96839bc8e7ec00f145c716b09d. Parent: 3e987a59a92a129de24f94b9873966749629d59a.

The one changed source file is AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift. In runPlacedWidget, the global MiniApps icon first match is replaced by the existing strict widgetHomeScreenIcon() helper, using the already-established throwing XCTUnwrap style.

The retained original NativeScript widget screenshot and AX show the Dock window-management menu. The same AX tree has separate Home and Dock icons. The original helper could choose the Dock. The corrected helper requires a real Home page and a unique visible MiniApps icon outside the Dock, rejecting ambiguity.

All 52 existing test method bodies and all 216 other function spans are byte-exact. The original reveal, 1.2-second press, 12-second Edit Home Screen admission, gallery/entity/action checks, 240-second case and 5400-second runner/observer bounds are preserved. The whole-file single-expression inverse recovers the exact parent Git blob.

## Original failures remain failures

The original System10 run 46163683449 on 6b5a3345 had 10 starts, 0 passes and 10 failures. This proof diagnoses only its two Activity cases and NativeScript Widget case.

- Expo Activity reached Start at 232.57 seconds, then exhausted the original 240-second allowance. Its actual UI/private response contains a nonempty ID. The retained own-runner spindump occurs after the deadline in defer/capture; it does not diagnose the earlier import/preview delay.
- NativeScript Activity produced a distinct actual ID, but its own system AX/PNG exposes only the earlier Expo card/action. A hidden NS card, renderer fault or need for a longer wait has not been established.
- NativeScript Widget failed before Home edit/placement because the opened icon menu was the Dock context.

Both Activity response files were produced through the original dedicated phase writer, which already accepts their filenames. No Activity/runtime/fixture change is included.

## Evidence and independent review

independent-root-source-review.json is copied verbatim, SHA256 d24a2aca084e8c958cab41f4f33bfa4ee0f406cd0cf82059d097d67aaaadff42.

The private diagnosis manifest 55862500964372f706bb79be3d18cf3c90da9edc86a95b823e1804b6cd41a486 binds the exact three case log excerpts and source evidence. All 17 W1 normalized payloads and 64 original selected artifact members (29,468,196 raw bytes) were independently rehashed and CRC-checked; all 64 retained compressed ranges were also rehashed and inflated. The original full archive digest was not verified.

The original raw logs, screenshots, AX trees and spindump remain unchanged under the private handoff paths recorded in the copied bindings. They are not duplicated here. Tested source attribution is the actual 6b Git base plus its retained 20-path preparation overlay; no separately retained compiled whole-UI byte hash is claimed.

source.patch.gz is the exact lossless reviewed patch. Its decompressed SHA256 is 258226216a3324a46f7f30f92d7a112fed596c6f368a61fb01a9ad7dba70b22f.

## Validation boundary

This candidate has 0 changed paths in the recorded 396 SDK input inventory and 0 in the 99 Host inventory. This is candidate impact evidence, not a new general reuse qualification.

No compiler, test, native UI run, producer, artifact download or dispatch was performed for this correction. Actual Home menu/gallery/action acceptance remains pending. This source proof gives no ActivityKit, physical-device or complete System10 pass.
