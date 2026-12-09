# Original SDK live-media native component gate

This is a focused adaptation of the existing checked-in Composer native app-host fixture. It references its unchanged SwiftUI WindowGroup host source, with a distinct application/test bundle name and retained native TEST_HOST/BUNDLE_LOADER dependency. It references the original local HanlinPresentationSDK package and its unchanged manifests, products, dependencies and bundled resources.

The original full Hanlin application and private Motion Lab are not this host. This gate supplies the real UIWindowScene required by the exact original SDK tests. It does not claim full Hanlin/Notebook application, physical-device, performance, release or authenticated-provider acceptance.

Regenerate the graph with Python 3 running prepare.py at this directory. INPUTS.json binds the original fixture, host and whole test files; no test source is sliced or modified by preparation. The existing project parser and serializer generate and check the two-target graph.

Five suites execute because the changed original OpenUI view/configuration, native image mapping, entry-page reload/navigation and RichDocument host forwarding affect them:
- OpenUILocalPreviewTests: all existing acquisition/callback/ownership positive controls plus the ten new live-media cases.
- HanlinRichDocumentMountedInputTests: original view/editor input and window authority.
- OpenUIInputCommitPublicTests: original public live input ACK, both native and React.
- OpenUIActionCompletionTests: original renderer/action lifecycle and failure handling.
- OpenUIToolInvocationWebKitTests: original generation, load failure and explicit refresh route.

The bridge JavaScript, parser/evaluator and catalog bytes do not change; no Node bridge suite is rerun solely for this native media policy. Prior source/evidence attribution stays separate.

Use Xcode 27 and a dedicated owned iOS 27 iPad simulator, Debug/Swift 6, the existing native SDK paths, a unique DerivedData directory and a unique SourcePackages directory. No skip-macro/plugin validations, target lowering or assertion changes are part of this graph. Original Debug testability is enabled as required by its @testable imports.

Record exact Git SHA and source-transfer manifest, resolved package revisions/hash, Xcode/SDK/destination, complete command and real exit status, unfiltered logs and xcresult. Confirm every selected method/parameterized invocation actually ran; an empty result is NOT_RUN. Retain failed evidence. The public Notebook factory remains closed until the original boundary is qualified and the source pin is coordinated.

The component host uses standard Debug ONLY_ACTIVE_ARCH=YES so the test bundle uses the same native simulator architecture as the original SwiftPM products. The first actual native compile exposed the fixture default attempting an additional x86_64 test slice against arm64 package modules. Query build settings with the Test action (`-showBuildSettings -json test`) to inspect both the application and its test target; the ordinary Build action displays only the app target. Verify actual ARCHS, TEST_HOST and BUNDLE_LOADER before running. No original package source, deployment minimum or test assertion is changed by this host adaptation.
