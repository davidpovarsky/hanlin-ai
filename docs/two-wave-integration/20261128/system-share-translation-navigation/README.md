# Share and Translation navigation correction

Status: source reviewed and sealed; corrected Apple compilation and native navigation have not executed.

Source commit: 5ffca1f9174a13e098cfdaaaf3e7ab807a9ede3b, based on e80fec2df24c7f6b034bd3cb5fe9e4773130aa0f.

## Original observations

Original System run 46163683449, attempt 1, used source 6b5a334522e4229919667ad505edf2f537334fdf. This packet retains the four own Share/Translation failures within that ten-case run. Both original builds passed; these four navigation failures occurred before a working Share/provider action.

| Case | Original result | Retained observation |
| --- | --- | --- |
| Expo Share | FAIL, 88.448 seconds | The final image still shows the unopened Hanlin MiniApps folder after a StaticText tap. |
| NativeScript Share | FAIL, 78.199 seconds | The Files Locations sidebar shows On My iPad; its original label admission fails before a synthesized row tap. |
| Expo Translation | FAIL, 92.622 seconds | Settings search for Default Apps displays No Results. |
| NativeScript Translation | FAIL, 98.983 seconds | Its own final image independently displays the same Settings search failure. |

The final accessibility dumps are SpringBoard scene trees, not direct Files or Settings hierarchies. They do not prove an exact Files cell role or hit-test cause. All eight own media SHA/CRC bindings and four complete native log slices are retained by the original immutable evidence packet; the lossless case slices are copied here.

## Source correction

runShare reuses the existing studioTapFilesControl for three original location/folder labels. The exact app display name, per-run staged folder, failure messages and three original 12-second waits remain. The unchanged helper requires one visible File View and one matching folder cell; its existing location branch tries live exact cells before labels.

runTranslation opens the global Default Apps panel using UIKit's public UIApplication.openDefaultApplicationsSettingsURLString and XCUIApplication.open(_:). The two original 12-second navigation allowances now admit foreground Settings and the existing exact visible Default Apps navigation bar. Two direct Settings AX/PNG captures record those admissions. The real Translation row, capability observation, installed-provider assertion, provider selection, Safari page, Translate action and all subsequent assertions remain exact.

Apple documents the [global Default Apps entry](https://developer.apple.com/documentation/updates/defaultapps?changes=_5) and the [public constant](https://developer.apple.com/documentation/UIKit/UIApplication/openDefaultApplicationsSettingsURLString). The retained installed public header read confirms iOS 18.3 availability for the constant and iOS 16.4 for the existing XCUIApplication URL-opening API. Current target minimum is iOS/iPadOS 27.0. This header read did not compile or execute the candidate.

## Preservation and review

All 52 existing test method bodies and 163 other function sections remain exact. Only runShare, runTranslation and one UIKit import change. The two helper tails and five navigation messages are preserved. Whole-file reconstruction and inversion match the actual base Git object; forward, reverse and whitespace checks pass.

The changed file has no direct intersection with the recorded 396 SDK or 99 Host input paths. This does not create a new SDK, Host, compiled-app or native-acceptance result. Original System10 acceptance remains required.

The independent root review is copied verbatim. The candidate author's semantic review is explicitly not independent. The correction still depends on real future Files/Settings query results; neither observed old failure is rewritten as a pass.
