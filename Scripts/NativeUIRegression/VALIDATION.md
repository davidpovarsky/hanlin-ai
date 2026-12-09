# Shared rich interaction validation — 2026-12-09

## Source and scope

Prepared on public composition base 07be0a4de0fa82c2b0e2ed3b734661fc91bcbc8a
(after original base 39a9680da5e8c8ee42154d4c8c0f2f547770d8bc).
The source recovery uses the existing shared HanlinRichUI implementation from
the original Build 59 consumer snapshot, then corrects defects in those shared
components. It adds no renderer, state engine, private catalog or private sample
dependency. Existing rendered-copy callbacks and public initializer signatures
remain intact.

- Chart inspection uses the original ChartProxy coordinates. The native pan
  recognizer refuses vertical gestures before beginning, so the transcript owns
  its vertical scrolling. Tap and horizontal inspection remain interactive.
- Depth-photo selection leaves own stable accessibility identifiers and a
  44-point target. Selection, original zoomable photo inspection and dismissal
  are verified. The image inspector uses the original sheet presentation.
- Original inspection values persist in the existing per-message state store.
- Original Motion v1 remains 73 names. The explicit Motion v2 profile contains
  76 names, adding MotionParallaxPhotos, MotionProgressRing and MotionStudyCard.
  Hosts opt in with motionV2: true. This does not certify all 251 inventory IDs.
- Original MotionLibrary source is pinned to
  541f258939b7e0b69c4225174c98b42931150317. TommyMotion MIT attribution is bundled
  from revision 66f36378724c093793b7534e2c01aea272f5dc22. Private SwiftPieces
  experiments are excluded.

## Executed gates

The original installed Lab 1.4.45 (59) was preserved and its two failed selectors
were rerun without rebuilding. Both failed. Runtime evidence localized the
failures to vertical chart interception and inherited photo selector identifiers;
the original study-card flip passed in this reproduction. Three previously valid
continuity cases were not repeated.

A focused native host then compiled the actual shared production components
using Xcode 27 on iOS 27, iPad Air 11-inch (M3). It is an isolated component
acceptance fixture, not the complete Hanlin AI product or a TestFlight build.

| Gate | Result |
| --- | --- |
| LTR chart tap, horizontal inspection, vertical transcript scroll | PASS, 19.544 s |
| RTL/dark chart tap, horizontal inspection, vertical transcript scroll | PASS, 18.317 s |
| Photo leaf identifiers, 44-point targets, selection, inspection/zoom/dismiss | PASS, 13.603 s |
| Original inference control, RTL/dark, explicit green accent, real host binding | PASS, 11.332 s in unchanged run03 |
| Public OpenUI bridge/native runtime selected JS suites | 88 passed case instances; 80 distinct case titles |
| Original rich-document authoring suite | NOT RUN: exact Swift authoring fixture output required |
| Standalone native regression generator | Generated seven targets; all source paths exist |
| Full Hanlin AI, physical device, signing, TestFlight | Not established by these scoped gates |

Native run05 executed three selected cases, all passed with zero skips/failures.
The inference result is reused from run03 because its exact original source was
unchanged. Run03 had two other fixture-boundary failures; those are retained and
superseded only for their specific assertions by run05. Failed compile/setup
attempts and original baseline evidence are retained too.

The chart fixture has real preceding scroll space and keeps the assertion that
a drag starting within the plot moves its transcript by more than 80 points.
Photos use the original Earth/Mars/Jupiter assets with matching labels.
Screenshots were inspected for chart order, selected values, scroll position,
photo labels, controls and image presentation.

## Evidence location and integrity

On the allocated Mac2 lane:
`/Users/m1/builds/hanlin-rich-interactions-f0c3921f`

- `NativeInteraction05.xcresult`, `native-interaction05.log`,
  `native05-attachments/manifest.json`.
- `native-interaction05-result.json` SHA256
  `c801669a97d94c926dd434e0dcd95a9fdc6399bdf61b9795b406af002fadbd0e`.
- `native-interaction05-summary.json` SHA256
  `4520ad18c612369ad48a65d0b8f70fe0f5cdee9d20d5c78a69bf484c3f2e7ffe`.
- `NativeInteraction03.xcresult`, `native03-attachments/manifest.json`.
- `native-interaction03-result.json` SHA256
  `dedcbf21c32bc9968215dc854791e39f8b4b4f2c1c8e71178ed5c6777152d4cb`.
- `public-v2-js-tests.log` and focused fixture retest logs.
- `native-inputs05.json` records the scoped source inputs checked for run05.
- `focused-validation.json` records accurate case-instance/title counts.

The two native suites do not establish the complete product's acceptance.
The release owner must compose this patch, opt in any intended host profile,
and complete the full app gates against the exact release candidate.

## Original Quick Look follow-up

A separate incremental run06 executed
`testOriginalQuickLookOpensDocumentAndRetainsFileAfterDismissal`: one case
passed in 21.171 seconds, with zero skipped/failed cases and no runtime warnings.
It performed two open/close cycles against the exact original shared
`HanlinFileQuickLook` source from 07be0a4d, SHA256
`f00c2c00ab13083381d2a985291a5dd7c49db8829989f311105c29ffa5e88be3`.

The assertions required the native filename, full-width top navigation,
actual English/Hebrew document text, the localized original close action,
and unchanged file contents after both dismissals. The native screenshot
was visually inspected. This does not cover attachment picker permissions,
security-scoped imports, or the complete product.

- `NativeQuickLook06.xcresult`, `native-quicklook06.log`,
  `native06-attachments/manifest.json`.
- `native-quicklook06-result.json` SHA256
  `f6d138c294b43d38ece2cf72fa1f2287527e781d89ed8c6f53a3bd754ad60472`.
- `native-quicklook06-summary.json` SHA256
  `2bb18e747a1e87b778a80733dd161c073cc4f25ead5cc45241489214748965ee`.
- `native-quicklook06-inputs.json` captured the exact native source/resource
  inputs before launch.
- PID/process group 4436 finished normally and its absence was verified in
  `native-quicklook06-closure.json`.
- All 66 recorded shared source inputs from run05 also match the corresponding
  Git blobs in published commit 178b8eeaefd1a81ff47bcceed19d26d2732b03f6;
  see `published-native05-source-validation.json`.

The three run05 cases and unchanged earlier inference case were not rerun.
