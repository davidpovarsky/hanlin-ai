# Original Bridge/Picker iOS consumer compilation

The existing AppleCompilation Xcode project was built once, unchanged, against the current corrected Bridge package. Its original compile-only framework imports both HanlinMiniAppsBridge and HanlinMiniAppsPicker and exercises the public SwiftUI chooser/preferences surface without creating an app or embedding an engine.

Actual Mac2 build: 4 December 2026,07:02:32-07:03:07UTC, xcodebuild exit0,34.26seconds. Xcode27.0(27A266a), Swift6.4 and iPhoneSimulator27.0 were measured. The generic iOS Simulator destination produced both arm64 and x86_64 Bridge, Picker and probe modules; lipo confirmed the universal static framework. Full stdout has no warnings/errors. Peak childRSS was511,508,480bytes.

All17 original source files, Package.swift, project, scheme, probe and English/Hebrew resources were copied from0c2e8be5. Package tree45ebc2b37f6687c4af6c502c9f7394ab1596f11c was independently identical in root4465771 and the worker branch. Every input remained exact before/after. The historical verification files travel only as original source-tree members; their old receipts do not supply this gate.

The first routing attempt on Mac1 was NOT_DISPATCHED due to memory pressure2 before xcodebuild. Its exact admission receipt is included. Mac2 admitted the first actual build with pressure1 and an isolated workspace/cache. No prior macOS test was repeated.

RAW.json.gz.base64 contains22 exact members, including the full296,717-byte build log and all7 files of the original xcresult. SOURCE-GIT-JOIN.json binds the17 inputs to their Git blobs. The native framework/module hashes and retained artifact paths are recorded in VERIFICATION and the raw ARTIFACTS receipt.

This closes an iOS client target compilation gate only. It executes zero tests and does not establish cross-app launch, pending recovery on a live consumer, picker interactions, native document mutation, WidgetKit/extension behavior, AppGroup signing, physical device or TestFlight. No simulator boot, SDK producer, signing action or upload occurred.
