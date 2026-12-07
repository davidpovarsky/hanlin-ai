# Original AppIntent execution-target correction

## Observed defect and source change

On exact95dfb600, the real signed Share workflow failed at its first Prepare MiniApp Share action with LNConnectionErrorDomain1100. Apple selected the ordinary Share-service extension for the shared intent declaration. The unmodified baseline failure, generated metadata, raw system log, real approval UI, fresh Play and foreground checkpoints are preserved separately in611044d5 / Evidence/ShortcutsRoutingFailure-20261207.

This correction uses Apple's original AppIntent.allowedExecutionTargets and EntityQuery.allowedExecutionTargets APIs. The allowed targets are the containing app process and a genuine AppIntents extension: [.main, .appIntentsExtension]. This restricts process routing; it does not request foreground presentation.

Exactly eight original declarations receive the property:
- HanlinPrepareMiniAppShareIntent and HanlinGetInvocationResultIntent.
- HanlinNativeSnippetEntityQuery, retaining the original catalog and stable entity identifier.
- HanlinShowMiniAppSnippetIntent and HanlinRunMiniAppSnippetIntent.
- HanlinNativePresentationSnippetIntent, HanlinNativePresentationActionIntent and HanlinNativePresentationToggleIntent.

The last three are the original interactive Snippet chain. Their existing kind guards remain. Every original body, parameter, initializer, identifier, supportedModes/openAppWhenRun setting and localization is byte-identical after removing only the added property blocks.

## Compatibility and deliberate exclusions

The existing packages declare Swift tools6.2 and macOS26 while iOS is27. The new property is compiler-conditional at Swift6.4 and explicitly available only on Apple platform27+. The actual installed Xcode27.0 uses Swift6.4.0 and exposes the new API; Xcode27.2 uses Swift6.4.2 and also exposes it. The exact interface paths and hashes are recorded. The guard prevents older compilers from resolving a type their older SDK does not declare. It does not retrofit the new routing policy onto an older operating system.

No Package.swift, deployment target or SDK lock changed. A build targeting macOS26 with SDK27 would establish availability handling, not a Swift6.2/SDK26 build. Both proofs must be reported separately; the older SDK is not installed on the observed Mac2 and its build/runtime gates remain NOT_RUN.

WidgetKit action/toggle intents retain their original execution targets. The legacy foreground Await action, queued invocation status snippets, and explicit foreground widget/live-activity host actions are separate contracts and remain unchanged. No new registry, entity, store, engine or foreground fallback is introduced.

## Qualification obligations

The source delta has independent root review and exact original-body reconstruction. Native acceptance is still pending in this source commit:
1. Build with the original modular host and actual Hanlin sources, using a separate owned cut and matching genuine dependency closure.
2. Inspect Apple's regenerated main-app and Share-appex metadata. Preserve all original type/mangled identifiers and parameter identities; verify the generated execution-target restrictions.
3. Re-run the failed real cold Shortcuts route, observe original entity selection and every actual following action, record foreground boundaries and exact result identity.
4. Keep successful generic Share-host proofs, prior native suites, diagnostic walkthroughs and actual Shortcuts acceptance distinct. Do not re-credit earlier passes to this new source automatically.

Physical-device acceptance and older OS runtime remain NOT_RUN.

Official semantics: https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents and https://developer.apple.com/documentation/appintents/intentexecutiontargets .
