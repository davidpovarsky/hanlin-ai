# Original Expo signed-resource recovery — 2026-12-04

Prepared source: `0d17f4c2a3b11bc0338e28a2a1bae96fe128418a`, tree `c91f820a65a6cc507e33f3084cfc0fbe2b4baf2b`. This is the original exporter preservation fix; the coordinated SDK successor is a separate source decision.

## Actual execution

- Phase A, `job_3c7cc0c4bf43`: exit0, 30.579989s. Official Node24.5.0 arm64 archive and executable verified; original tooling reused/verified642 packages and19589 files.
- Phase B, `job_a0c60771c2eb`: exit1 after216.752112s. The unchanged original Expo preparer built the original UI/Asset/JSI products and staged the locked upstream distributions. All10 XCFrameworks reached the original signed-and-verified milestone. Its later WidgetRuntime call failed because the owned sparse checkout lacked `docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json`. The failure remains recorded as FAILED.
- Phase C, `job_834666ba7201`: the exact missing subtree was materialized from the same immutable source. The original standalone WidgetRuntime CLI passed in3.229108s, followed by the original ExpoNativeAPI CLI in1.298214s. Both stderr files are empty. No framework preparation or signature operation was replayed. All12018 framework entries, including bytes/modes/links, remained identical across this continuation.

The original optional Config.xcconfig stage was inapplicable because the file does not exist. The sole tracked producer postimage is the generated ExpoWidgets original-runtime-receipt.json. All16 declared native recipe inputs stayed unchanged. A bounded additional Git-object join confirms all27 actual Widget native source files and two additional original input files match SDK73ff exactly; no future source is presumed equivalent.

## Signature and custody evidence

All10 authentic .artifact-manifest.json files match the SHA256 hash2 sealed by their original CodeResources. Three original source-build receipts preserve actual Xcode27.2/27B52 and locked package identities. A separate genuine warm-Hermes roundtrip through the fixed original exporter preserved20 entries and passed strict codesign verification without resigning. That regression is not permission to reuse the warm framework as a replacement catalog asset.

The complete original proof ZIP is2361805 bytes, SHA256 `9dfa26a0c8af2fec7bef1a53645525cc87a8f8e1dddcca5479607df98fcd46e1`. Its80 members contain raw stdout/stderr, original command drivers, complete before/after framework inventories, manifests, CodeResources, source-build receipts and terminal files. Every indexed member was verified after transfer to Google. The prepared custody JSON is20445 bytes, SHA256 `c9498198784f1149a21f363e27b138fed71df3a10906096780564f9202e3d21d`.

## Remaining original gates

No new catalog, release asset, consumer install, unified-package import, whole-App or TestFlight acceptance is asserted. Prepared outputs remain in the owned Mac2 source root recorded in the receipts. The final source composition, current NodeHost production and original same-source publisher admission must be joined before a new content-addressed catalog can be published. Existing published assets and the installed73 source/markers were not changed. No manual signature stripping, signing or manifest reconstruction occurred.
