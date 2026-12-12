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


## Current opt-in preparation

The tracked `prepare_actions_lab.py` now supplies the explicit binding for this optional fixture. The three QA files beside it are restored byte-for-byte: controller SHA256 `6d586d003330e0fb3101596765e0c52011916126f33e679038d31add0813106b`, extension plist `93c710f586418b1ac0b08fa53a9efa4b7fa71b7e340231b1642b2ae6f209625c`, and eleven-method UI source `0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633`. Their authenticated archive/Git origins are retained in the accepted source-restoration evidence; this adapter is newly authored and is not a recovered historical producer.

Use a separate, owned SDK fixture checkout at immutable SDK `1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8` and an explicitly accepted Hanlin checkout containing these files. Both revision arguments must be full Git commits matching each checkout's HEAD. The adapter verifies all selected tracked SDK bytes, its original entrypoint/app/spec compatibility, and the canonical fixture/installer inputs before writing. It rejects an occupied output, source overlap, symlinked output path, unsupported source, or cache outside its new owned output.

With explicit absolute paths, prepare data only:

```sh
python3 -B "$HANLIN_SOURCE/Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/prepare_actions_lab.py" \
  --sdk-root "$OPTIONAL_SDK_SOURCE" \
  --sdk-revision 1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8 \
  --hanlin-root "$HANLIN_SOURCE" \
  --hanlin-revision "$ACCEPTED_HANLIN_REVISION" \
  --output "$OPTIONAL_SDK_SOURCE/Examples/ActionsLab/Generated/HanlinShareSystemLab" \
  --native-cache "$OPTIONAL_SDK_SOURCE/Examples/ActionsLab/Generated/HanlinShareSystemLab/NativeArtifacts"
```

This creates five data files: the original-format `HanlinSDK.lock.json`, derived app source, extended host plist, XcodeGen include spec, and `PREPARATION.json`. No installer, XcodeGen, Swift or native test runs in this default mode. The receipt gives the exact later original commands. An already prepared output is deliberately not overwritten.

After separate dependency/resource/tool approval, use a fresh optional output and add `--generate` to the same invocation. It calls, in order:

1. The unchanged Hanlin `Scripts/SDK/install.py`, with the standard revision/products lock, its own `Vendor/HanlinSDK` destination, the explicit owned cache and the original source-cache option.
2. That installer's original `--check` contract.
3. The unchanged SDK `Examples/ActionsLab/generate.py`. This calls its original `HostIntegration/install.py`, prepares the ordinary templates/localization, and invokes default XcodeGen.
4. Original `xcodegen generate --spec …/project.json --project …/Examples/ActionsLab` for the optional overlay.

The Hanlin installer owns selected-profile generation, `swift package dump-package`, native-artifact handling, its installation receipts, and its existing ignore-file changes below the new installed checkout/output. Keep the source cache available while the original shared checkout depends on it. The SDK generator also writes its ordinary `Generated/Host`, Compose/Spotlight outputs and project in this separate optional fixture workspace. No current standalone native workspace or global cache is selected by the adapter. A failed original command stops the sequence and leaves the owned output for inspection.

## Overlay and dependency contract

The seven selected original Hanlin products are `HanlinExtensionContracts`, `HanlinPlatformContracts`, `HanlinScriptContracts`, `HanlinScriptExtensions`, `HanlinScriptStore`, `HanlinTranslationUI` and `HanlinMiniAppShareUI`. The original installer derives their current transitive source and native-artifact closure. No historical cached framework, module-map, resource-copy command or reduced package is reused.

The overlay includes the unchanged SDK six-target spec and adds the two historical QA targets and `HanlinShareSystemLab` scheme. It replaces only ActionsLab's source/dependency arrays: the original app source is excluded in that one target and replaced by an output copy with the three authenticated app-switch insertions; the canonical host and original Hanlin products are selected explicitly. The optional ActionsLab embeds HanlinMiniAppsQA, ComposeAction and SpotlightPreview. ComposeShare remains declared/generated but is not embedded in this optional host. ActionsSecondHost, the ordinary system-test target, SDK package, templates and source files remain unchanged.

Host and extension share the original App Group `group.com.itorah.shortcuts.kit.actions.qa`, storage namespace `SystemShareQA/3be487f3` and SDK Group.entitlements. The derived host plist preserves all original SDK values and adds only the QA `HanlinExtensionHost` dictionary. Host Swift remains the checked-in 5.0 profile; no historical Swift 6/cache flags are implied.

Pinned [XcodeGen 2.48.0 specification](https://github.com/yonaskolb/XcodeGen/blob/62a1f685b231c0cd8633a658f481059bb9ed0641/Docs/ProjectSpec.md) and original parser/generator source establish the binding: included specs merge first, root values overlay them, and `sources:REPLACE` / `dependencies:REPLACE` replace arrays rather than append them. `relativePaths: true` rebases included source/package paths. Arbitrary build-setting strings are not rebased, so project output stays at the original ActionsLab directory. New source, package, plist and entitlement paths are absolute; ActionsLab explicitly overrides `INFOPLIST_FILE`, which has precedence over a separate `info.path`.

## Validation and remaining system acceptance

The existing portable command is:

```sh
python3 -B -m unittest discover -s Scripts/SDK/tests -p test_miniapp_share_adapter.py -v
```

The five original methods are retained. The appended data-preparation cases use exact original preparation files and temporary Git checkouts; they exercise source/app preservation, target and storage bindings, original delegated commands, and rejected input/output states. They do not invoke either installer, XcodeGen, Swift, a simulator or an extension. Those small test fixtures do not claim to be the complete standalone 44-file native input vector.

At source freeze, the appended portable tests and all eleven original UI methods are **NOT_RUN**. The original `testOperateObservedSignedShortcutRoute` needs `QA_SIGNED_SHORTCUT_UI_STEPS` and remains a diagnostic route. Editor discovery and the host's in-process result arithmetic do not prove an actual following Shortcut action. Current dependency graph/native-artifact counts, generated target output, signing, interactive completion/cancellation and actual Shortcuts continuation require the later original producers and system tests on admitted current inputs.

## SDK18980 compatibility update — 2026-12-11 (UTC)

The adapter also admits the complete seven-input preparation profile authenticated against SDK product `18980ee73e09c58e5891e4f7581d750683c8480c`. The three earlier profiles remain available. For this profile, use that full SDK revision with the existing preparation command and a separate owned checkout whose HEAD matches it. The dedicated Spotlight QA project variants at `9f7e65c3d3f1b60096134351b7fcb7b6ce49e9aa` and `e37df2d4929e269105da3e54e0d46910279f9db3` remain outside this Share preparation profile.

The current original ActionsLab app contains the Spotlight opt-in launch branch. Its first two Share insertions are unchanged; the closing insertion follows the authenticated current app footer. The derived app preserves every original app byte. This profile uses the same SDK12 QA host/App Group binding and `SystemShareQA/3be487f3` namespace, deriving the same two additional plist/UI files. The four original producer commands and all eleven canonical UI methods remain unchanged.

The [SDK18980 evidence](../../../../../docs/miniapp-sdk/evidence/share-sdk18980-profile01/README.md) records the source profile, regression, original bounded runner and its exact acceptance scope. The [SDK12 evidence](../../../../../docs/miniapp-sdk/evidence/share-sdk12-profile01/README.md) retains the earlier nine-method acceptance separately. This update does not change the shipping SDK580 consumer pin or qualify generation, an Apple build, Share UI, real Shortcuts continuation, foreground behavior or a physical device.

Actual portable verification completed at 2026-12-11 21:58:26 UTC. The old adapter produced the intended unsupported-profile error in the one newly selected method; the candidate passed all ten preparation-class methods. All thirteen inputs per arm remained unchanged, both temporary directories were empty, and independent process closure was verified twice. This is preparation acceptance only.
