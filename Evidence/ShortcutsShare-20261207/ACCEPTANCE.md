# Interactive MiniApp Share — source and native acceptance

Date: 7 December 2026. Conversation: conv-3be487f363704f81bcec61339386b15f.

## Outcome

The original MiniApps Share extension opts into a native interactive adapter over the existing Share Inbox, invocation executor, presentation renderer and durable stores. The adapter is an optional HanlinMiniAppShareUI product. Original HanlinShareExtensionUI stays independently consumable, and ordinary sharing retains its original path.

This cut starts at Share 51db01e0dec0b41efe585e3e3a68bc3b11a9c1a6 and preserves its text-body, rich-file, cancellation and mounted-input fixes. The exact-result, confirmed-Snippet, request-admission, plain-JSON and authoring changes are integrated from their original owners. Latest Studio 15b2857a and the separate e19155df host SDK integration are to be composed next; this cut does not claim to contain them already.

This is focused component acceptance. Actual system Shortcuts, extension-host completion, physical devices and release gates remain open.

## Original contracts and user route

Prepare MiniApp Share uses the installed native action entity and its original descriptor/artifact. Preparation returns a bounded, versioned request file without enqueuing a command. The shortcut retains the exact command.id, then supplies the file to system Share.

The original Share controller commits its inbox batch before the adapter examines that exact batch. It never scans for the latest request. The original HanlinInvocationExecutor admits and claims the command; only its claimed handler opens the existing native presentation renderer. An already claimed or completed command cannot open a second UI.

Done requires explicit output, the current rendered revision and the renderer's loading/commit acknowledgment. Confirmation persists through the original presentation store before the handler returns. Explicit null is valid output; omitted output does not enable Done. View generations fence old callbacks.

Cancellation drains the original durable cancellation operation before extension closure. Concurrent cancellation callers join that same work; persistence errors are retained as failures. A confirmation already durably completed retains its actual outcome.

The controller uses the original result-file mapper and returns an NSExtensionItem. Get MiniApp Result reads the exact durable result in the background by command.id. Direct forwarding by Apple's Share action is not assumed; the exact lookup path remains available for qualification. No foreground application fallback is added.

The UI session is transient coordination over the original stores. No second queue, storage engine, renderer, JavaScript engine or MiniApp catalog was created. Prepare lives in the existing TranslationUI module beside its original action picker and Snippet adapter.

## Native gate

Actual native execution passed 104 cases in 60 test methods across seven suites, with zero failures, skips or expected failures:

| Suite | Passed cases |
| --- | ---: |
| Original Expo toggles | 8 |
| Exact background MiniApp result | 14 |
| Confirmed native presentation lifecycle | 19 |
| Original committed Share Inbox ingress | 26 |
| Original MiniApp Share request admission | 24 |
| Real NSItemProvider file URL naming | 3 |
| Native Share confirmation and cancellation | 10 |
| Total | 104 |

The execution used iPhone 18 Pro, iOS Simulator 27.2, build 24B8117, actual Swift 6/C++20 source and original dependencies. Eight targets compiled 153 production Swift files and linked 117 hashed original dependency objects. Build-for-testing took126.82 seconds; the test command took81.59 seconds. Source, binaries and descriptor remained unchanged, and the owned process group was empty afterward.

native-complete-source-intake.json independently maps all534 native source/resource entries to this repository cut:153 production Swift files,7 test Swift files and374 other entries. All hashes match. The separate root payload map matches408 of409 files. Its sole difference is adding the explicit original HanlinScriptStore product dependency to the existing UI test target. package-test-registration-proof.json removes only that one dependency line and recovers the exact prior manifest hash. Production declarations are unchanged; final manifests were evaluated natively.

Evidence/ShareNative-20261207 was published by original commit3783fb8100deb66f53c49d6b8727369b267308f4. The compact archive includes full xcresult, logs, commands and hash manifests. SHA-256:7cbaa1032f05d25efcafce9eeb581f16f4754274490e95aca35c3ebae1230068.

The earlier90/91 failure remains preserved. It exposed the original milliseconds codec normalizing a Date by about0.000000119 seconds. The repaired test checks the complete canonical receipt and exact persisted receipt/record bytes before and after Get. It adds no timestamp tolerance and changes no production store behavior.

## Integration gates and preserved failures

The original package generator consumed27 real native Swift manifest evaluations, with only temporary source-root prefixes relocated. The final root Package.swift evaluates to129 targets and58 products. The original full Xcode generator is idempotent.

Relative to51db, exactly three Xcode objects change: optional product declaration, MiniApps Share framework reference and MiniApps Share product dependency. All other native targets compare identically. Shipping remains two apps and eleven extensions.

Five focused product-boundary tests passed, including rejection of stale, duplicate or leaked adapter links. The unchanged original system-extension portable suite returned8PASS/1ERROR. Its error expects an obsolete Spotlight guard string; the same error reproduced against untouched51db with the unchanged test. The production guard and assertion were not weakened. This original suite is not reported as fully passing.

The original AppIntents projection has80 keys in English, Hebrew and Simplified Chinese. Shared UI and Prepare strings come from the canonical localization source.

The original TypeScript strict suite passed11/11, and the original compiler/documented presentation examples passed9/9. The existing ScriptWidget type producer projects the Swift surface enum and checks its public union, retaining41 globals,24 objects and118 methods. The initial missing sparse fixture failure is retained with the successful run. These authoring gates do not prove Apple UI behavior.

## Qualification fixes

- Original file URL loading now carries NSItemProvider.suggestedName into its existing sanitized copy path. Three actual provider cases verify request naming, ordinary naming and fallback.
- The original Share controller gained default-no-op committed-batch and presentation/completion hooks. Only the MiniApps wrapper selects the optional adapter; AI Share keeps the original controller.
- Cancellation before presentation, during confirmation and across concurrent callers waits for the original durable outcome.
- Explicitly named request files with valid JSON but a missing/wrong marker fail admission. Ordinary JSON files with the same contents keep ordinary sharing.
- Plain JavaScript output decodes through the original plain-JSON codec wrapper, retaining the persisted tagged-value contract.
- Request admission uses current catalog generation, verified artifact, exact identity, original canonical limits and committed-batch ownership checks.

## Open acceptance

NOT_RUN at this source cut: actual Shortcuts Share UI with the next action using its result; interactive SnippetIntent in the Shortcuts host; actual extension-context completion/cancellation under system dismissal; physical iPhone/iPad App Groups and entitlements; visual/accessibility/RTL/dark-mode and performance qualification; complete shipping app build, dependency resolution, signing, archive/export, Apple validation and TestFlight.

The standalone iTorah SDK has separate source and evidence. PR2 merged into its feature branch asd78ee2cbc68249c154f348d57a52a279f171c61b; PR1/main and physical gates remain open. SDK cold-launch notification association remains under investigation and is not closed by these Share tests.

Next: compose latest Studio and host sources, refresh the original capability audit, and execute the system Share/Shortcuts route on the owned simulator. Docs/SDK/MiniAppShortcutsSurfaces.md describes the developer workflow and supported limits.
