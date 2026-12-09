# Optional system Share fixture

`HanlinSystemShareLab.swift` is optional source for the existing **HanlinShareSystemLab** integration fixture. It belongs to Hanlin's Share test area. The existing SwiftPM test target excludes `SystemFixtures`, because this file declares an iOS app-host view, controller and AppIntents package; it is not a normal library unit-test source.

## Source and precise correction

The restored file is the original 20,538-byte fixture from Hanlin Git `79033c4ff9715d5f3a87acd93fe598d46668a525`, archive `Evidence/ShareTerminalSystem-20261207/proof-compact.tar.gz` (SHA256 `d75cdb7518e1b193e606d9d79241e7d912ce102d5a10797666b545df59389549`), member `system-share-current-95dfb600-attempt01/itorah-source/Examples/ActionsLab/Sources/HanlinSystemShareLab.swift` (SHA256 `8768ff469b0652ebe7ae416e45e026647d74eec1330e76aad3ec59d4682855ed`).

Its sole behavior correction is a guard in the existing cancellation verification catch:

```swift
guard error is CancellationError else { throw error }
```

A different error reaches the existing outer verification-error handler and `RESULT ERROR` label. The exact invocation ID, cancelled receipt requirement, rejection of a successful cancelled read, successful result validation, ordinary sharing, persistence-failure branch and original status recording remain unchanged.

## Existing consumer and dependencies

The historical integration uses the original SDK `ActionsLab` application, its `--share-system-lab` launch switch, the `HanlinMiniAppsQA` extension and the eleven `HanlinShareSystemTests` methods in the `HanlinShareSystemLab` scheme. The normal `ActionsSecondHost` excludes the optional Hanlin host file. Both apps and the existing extension use the original fixture App Group.

This host imports Apple frameworks plus the existing `HanlinExtensionContracts`, `HanlinPlatformContracts`, `HanlinScriptContracts`, `HanlinScriptExtensions` and `HanlinTranslationUI` modules. It calls the original request, queue/store, Share extension and background Get intent. No runtime, store or renderer is introduced.

The archived app switch, extension override and generated project are provenance for that existing fixture. The original operation that authored the Hanlin-only host/project augmentation has not been recovered. The SDK's `Examples/ActionsLab/generate.py` installs its original templates and invokes XcodeGen; it does not author this augmentation. Its ordinary project and package remain independent of Hanlin. Restoring this source does not activate or modify that SDK fixture.

## Acceptance boundary

A current optional host binding must explicitly select this file and retain the existing app, extension, entitlements, UI-test sources and scheme. The archived reduced package contains historical cache/module paths and is not a current dependency or toolchain qualification. Rebinding and execution require their own reviewed current input closure; no automatic materializer or execution command is asserted here.

The historical host-completion receipt `deb11ffecc9dc1c58fdc38def70fb46963789571ab5626cce63b3bb4756a48d5` recorded `CancellationError()` and remains valid only for that historical run. The restored correction has not been compiled or executed. The existing success fixture calls Get in process; its `next=20` arithmetic does not prove that a following Apple Shortcuts action consumed the result. Actual Shortcuts continuation and physical-device acceptance remain open.
