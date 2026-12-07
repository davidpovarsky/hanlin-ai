# Actual Shortcuts routing failure — frozen 95dfb600

Product source: `95dfb60041f3e8ea913c2dfa39a5515104068cce`. This evidence-only commit preserves the failure before any execution-target correction. All 40 payload files were verified by exact byte count and SHA-256 after authenticated transfer; see manifest.json and TRANSFER-VERIFICATION.json.

## Observed outcome

The signed synthetic workflow was imported through Safari, Files and Apple's Add Shortcut UI. In execution10 the real system approval “Allow ‘share’ to run actions from ‘ActionsLab’?” was accepted. The workflow then failed at action index 0, Prepare MiniApp Share, with LNConnectionErrorDomain code 1100. Execution11 dismissed that error and performed a fresh Play without reseeding or activating the main app; the same failure occurred.

Both XCTest methods are diagnostic walkthroughs and passed only their observed-control/foreground assertions. **The actual Share → MiniApp → exact Get → following action workflow FAILED before Prepare completed.** Entity selection, extension interaction, exact Get and the following action were not executed by this Shortcuts run.

Every recorded checkpoint in these two runs showed ActionsLab state 1 (not running) and Shortcuts state 4 (foreground). These observations establish foreground inactivity during the failure, not a successful background workflow.

## Causal routing evidence

The actual system log for the fresh invocation explicitly selects bundle `com.itorah.shortcuts.kit.actionslab.hanlinshare`, extension point `com.apple.share-services`, for `HanlinPrepareMiniAppShareIntent` (mangled type `19HanlinTranslationUI0A25PrepareMiniAppShareIntentV`). linkd reports it cannot locate that bundle for the Share extension point and the invocation returns code 1100. Both the main app and the actual Share appex metadata advertise the same original intent types. The raw extractor output and installed/built metadata inspection are retained.

The installed Xcode 27.2 AppIntents interface declares `AppIntent.allowedExecutionTargets`, `EntityQuery.allowedExecutionTargets` and `IntentExecutionTargets` on platform 27+. Its exact path/hash and declarations are recorded in SDK-EXECUTION-TARGETS.json. This is source evidence for a separate next correction, not proof that the correction works.

Official semantic references:
- https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents
- https://developer.apple.com/documentation/appintents/intentexecutiontargets
- https://developer.apple.com/documentation/appintents/entityquery/allowedexecutiontargets

## Jobs and custody

- Incremental diagnostic driver compile: `job_eedd4973c06e`, inner exit 0, 9.914 seconds. One UI-test source compiled. The 535 production/source-closure inputs and actual app product bytes remained unchanged.
- Official Allow walkthrough: `job_5a467ca492fd`, 19:54:12–19:55:52 UTC.
- Fresh Play walkthrough: `job_d5191b966c26`, 19:57:32–19:58:01 UTC.
- Targeted terminal check at 20:00:44 UTC found all five owned compiler/test/recorder PIDs absent. The bounded UI window was released.

Full xcresults and both finalized native recordings remain in the original owned Mac2 namespace. manifest.json records each recording's exact path, size and SHA-256. The compact proof contains the full collected system log, both test logs, actual metadata, source/harness provenance, admission receipts and terminal results. No original artifact was deleted.

Two earlier encrypted Development Archive uploads failed with Google Drive quota 403 and remain preserved separately. This proof does not claim a new encrypted offload or restore. No new archive retry was made.

## Scope boundaries

No production source, workflow definition, entity identifier, bundle identifier, signing setting, App Group, metadata output or user data was edited to obtain these results. The original system driver gained only permission to target the observed SpringBoard approval UI. No database injection, private importer, permission database edit or foreground fallback was used. Physical iPhone/iPad, older operating systems and successful real Shortcuts/Snippet roundtrips remain NOT_RUN or open as applicable.
