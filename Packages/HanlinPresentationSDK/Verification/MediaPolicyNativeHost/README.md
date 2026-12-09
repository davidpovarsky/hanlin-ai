# Original SDK live-media native component gate

This is a focused adaptation of the existing checked-in Composer native app-host fixture. It references its unchanged SwiftUI WindowGroup host source, with a distinct application/test bundle name and retained native TEST_HOST/BUNDLE_LOADER dependency. It references the original local HanlinPresentationSDK package, products and bundled resources. INPUTS.json binds the actual package manifest at the candidate source; the resolved lock and native evidence identify the precise dependency graph.

The original full Hanlin application and private Motion Lab are not this host. This gate supplies the real UIWindowScene required by the exact original SDK tests. It does not claim full Hanlin/Notebook application, physical-device, performance, release or authenticated-provider acceptance.

Regenerate the graph with Python 3 running prepare.py at this directory. INPUTS.json binds the original fixture, host and whole test files; no test source is sliced or modified by preparation. The existing project parser and serializer generate and check the two-target graph.

Five suites execute because the changed original OpenUI view/configuration, native image mapping, entry-page reload/navigation and RichDocument host forwarding affect them:
- OpenUILocalPreviewTests: all existing acquisition/callback/ownership positive controls plus the ten new live-media cases.
- HanlinRichDocumentMountedInputTests: original view/editor input and window authority.
- OpenUIInputCommitPublicTests: original public live input ACK, both native and React.
- OpenUIActionCompletionTests: original renderer/action lifecycle and failure handling.
- OpenUIToolInvocationWebKitTests: original generation, load failure and explicit refresh route.

The bridge JavaScript, local parser/evaluator implementation and catalog bytes do not change for this media policy. The composed SwiftSoup compatibility candidate changes the original SDK dependency requirement to exact 2.14.4; its separate SwiftSoupCompatibilityNativeHost gate covers the original metadata/parser lifecycle suites. The earlier 8abc1321 media-policy source and native launch evidence retain their original bba848db dependency identity and are not relabeled as acceptance of this candidate. No Node bridge suite is rerun solely for native media policy.

Use Xcode 27 and a dedicated owned iOS 27 iPad simulator, Debug/Swift 6, the existing native SDK paths, a unique DerivedData directory and a unique SourcePackages directory. No skip-macro/plugin validations, target lowering or assertion changes are part of this graph. Original Debug testability is enabled as required by its @testable imports.

Record exact Git SHA and source-transfer manifest, resolved package revisions/hash, Xcode/SDK/destination, complete command and real exit status, unfiltered logs and xcresult. Confirm every selected method/parameterized invocation actually ran; an empty result is NOT_RUN. Retain failed evidence. The public Notebook factory remains closed until the original boundary is qualified and the source pin is coordinated.

The component host uses standard Debug ONLY_ACTIVE_ARCH=YES so the test bundle uses the same native simulator architecture as the original SwiftPM products. The first actual native compile exposed the fixture default attempting an additional x86_64 test slice against arm64 package modules. Query build settings with the Test action (`-showBuildSettings -json test`) to inspect both the application and its test target; the ordinary Build action displays only the app target. Verify actual ARCHS, TEST_HOST and BUNDLE_LOADER before running. No original package source, deployment minimum or test assertion is changed by this host adaptation.

The TestAction launcher and launch-environment inheritance follow the actual native-qualified original AI_HLY scheme at c806e88d37dee6667a5a23d173e22004f5a257c9, published unchanged at e3a9e1f656647fb6c3f9608617e90df87569188a. It uses Xcode.DebuggerFoundation.Launcher.LLDB with shouldUseLaunchSchemeArgsEnv=NO and retains the original LLDB debugger. The old Composer review fixture had different launcher/inheritance fields; its compilation alone did not qualify native launch. INPUTS.json binds the generated scheme as well as the project graph. Use the original accepted Xcode27.2/27B52 build-for-testing and generated-xctestrun test-without-building route; inspect the real descriptor/host and retain all selected original tests. Do not edit the descriptor or disable debugger/security checks to obtain a pass.

## Native bundle signing admission

The inherited Composer review fixture disabled CODE_SIGNING_ALLOWED and CODE_SIGNING_REQUIRED in both Debug targets. The actual accepted original application uses standard Automatic signing, and its accepted build-for-testing command has no such override. The preserved B07 app, executable and test bundle each failed strict codesign verification: only linker signatures existed, Info.plist was not bound and resources were unsealed. The two exact diagnostic receipts are retained in the sibling SwiftSoupCompatibilityNativeHost/Evidence/Signing-20261209 directory. The historical c806 accepted binaries are absent at their recorded paths, so this is a source/command comparison, not a binary-signature equivalence claim.

Preparation now removes only the review fixture signing-disable overrides and uses the original standard Automatic route. Do not add a command-line signing-disable override for this native test host. Build-for-testing must produce app and test bundles that pass codesign --verify --strict before launch. Keep the generated xctestrun unchanged and retain all original tests, debugger and security checks. This source alignment has not yet proved startup or a native test result; prior zero-case failures remain preserved separately. No production SDK source, entitlement, provider or release-signing configuration changes.
