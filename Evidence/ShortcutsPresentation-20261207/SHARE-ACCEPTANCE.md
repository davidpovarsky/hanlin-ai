# Native presentation Share adapter followup — 2026-12-07

Source parent: d15b4b9544c4e14d030fc6ff45443b59f5b4f5d3.
Owner: built-in ChatGPT worker /root/presentation_sdk, conversation conv-3be487f363704f81bcec61339386b15f.

## Behavior

The existing native presentation executor admits an explicit share kind against the original installed intentEntities descriptor. It uses the same session, exact revision, explicit output, confirmation and cancellation rules as the confirmed Snippet. No renderer, catalog, store or queue is duplicated.

The existing ContentView reports loading transitions and acknowledged executions. Hosts must clear confirmation candidates on loading and confirm only the exact acknowledged revision with hasOutput after loading ends. These hooks do not enqueue a MiniApp or publish an invocation receipt. The Share extension host owns its original invocation lifecycle and extension completion.

The old initializer and onEffect trailing closure remain source-compatible. The new initializer requires both callbacks explicitly. Five user-visible strings are translated in the original localization catalog (English, Hebrew, Simplified Chinese) and projected by the existing App Intents generator.

## Evidence

- Original TypeScript services suite: 8/8 passed, zero skipped, with pinned TypeScript 6.0.3. Includes share surface typing and explicit result values.
- Original ScriptWidget generated contract check: passed.
- Original App Intents localization projection check: passed, 78 keys.
- Original 83-file HanlinScriptExtensions module plus original resources compiled on Mac2, Xcode 27.2 / Swift 6.4.2, iOS Simulator SDK 27.2. Source and binary hashes are in share-native-compile.json.
- Attempt04 correctly failed a real legacy trailing-closure consumer: Swift selected onExecution instead of onEffect when the new callbacks defaulted. The original initializer was restored; the new one requires both callbacks.
- Attempt05 passed typechecking the actual native view and the unchanged legacy consumer probe against the fresh module. It also passed typechecking the lifecycle suite, original Expo toggle suite and original Get Result suite. The lifecycle suite now contains 13 methods / 18 parameterized cases, including both native engines on Share and rejection of output on unrelated surfaces.
- Compiler process groups completed and were empty. Exact sources were unchanged during each validation. No production declarations or dependencies were stubbed.
- Git diff whitespace check passed.

Runtime tests executed: **0**. These compiler results do not claim execution. Actual Swift Testing / XCTest execution, app metadata extraction, complete host build, Shortcuts Share result consumption, interactive system Snippet, real-device iPhone/iPad and release acceptance remain **NOT_RUN** for this followup.

## Reproduction and retained failures

Mac2 immutable module artifacts:
`/Users/m1/builds/hanlin-shortcuts-presentation-3be487f3/native-module-attempt04`.

Corrected native view and test compiler evidence:
`/Users/m1/builds/hanlin-shortcuts-presentation-3be487f3/native-module-attempt05`.

Both directories contain PREPARATION.json, RESULT.json and compiler logs. Attempt04 failure remains preserved. The earlier core module and evidence remain unchanged in attempt02/03. See share-source-validation.json and the matching text logs for Linux contract checks. No previous release or source SHA test result is attributed to this new candidate.
