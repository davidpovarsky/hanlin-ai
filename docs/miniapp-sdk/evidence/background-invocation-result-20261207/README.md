# Exact background MiniApp result lookup — 2026-12-07

## Source and API

Source commit: `88da2df7c6a8393fb104af079ac2f79cfa24f59f`, on `hanlin/shortcuts-result-20261207-3be487f3`, based on `7de4b7fd086e8278bfb1cd3de73205c2c20f019e`.

`HanlinGetInvocationResultIntent` adds **Get MiniApp Result** with an exact invocation UUID parameter, `supportedModes = [.background]`, and an `IntentFile` return value. It reads the existing `HanlinScriptExtensionStore` in the current host configuration and projects the original durable receipt. It does not admit, claim, resume, acknowledge or replay the action. A missing UUID cannot fall back to another receipt or another App Group namespace.

The original app package chain already indexes this source package: `HanlinMiniAppsIntents → HanlinWidgetIntentsPackage → HanlinScriptExtensionIntentsPackage`. No package registration, lock, queue, store or Xcode project change is part of this commit.

The public `HanlinShortcutResultFile.make(_ value: HanlinValue) throws -> IntentFile` provides a shared mapping for the result action, native snippet and existing direct MiniApp action consumers:

| Original value | IntentFile type | Established filename | Contents |
|---|---|---|---|
| String | `plainText` | `MiniApp Result.txt` | Exact UTF-8 |
| Data | `data` | `MiniApp Result` | Original bytes |
| Other supported values | `json` | `MiniApp Result.json` | Original `HanlinShortcutValueCodec.encodeJSON` |

The codec retains Int64, booleans, null and nested JSON values. A nested binary value that the original JSON codec cannot represent still throws. There is no extra JSON codec or implicit binary encoding.

## Receipt semantics

Only `succeeded` yields a result; a successful nil value maps to JSON null. Queued/running receipts report that the action has not finished. A terminal cancellation throws `CancellationError`. Failure, stale generation, expiry, deferred work, foreground requirements and legacy acknowledgement remain unsuccessful. The reader checks its own Task cancellation before and after conversion.

The original queue deliberately allows an actual successful handler outcome to remain successful when cancellation was requested while that handler completed. This reader preserves the recorded terminal outcome. It does not replace it with a fabricated cancellation.

The saved `HanlinAwaitInvocationResultIntent` retains its existing identifier, String output, waiting behavior and foreground declaration. All existing files implementing that action and the queue are unchanged.

## Validation evidence

| Gate | Result |
|---|---|
| Canonical AppIntents localization projection | PASS: generator and `--check`, 73 projected keys |
| Preservation of existing translations | PASS: all 1,432 existing canonical entries unchanged; four new keys in en/he/zh-Hans |
| Git whitespace check | PASS |
| Final source native compiler boundary | PASS on Xcode 27.2 / Swift 6.4.2 / iOS Simulator 27.2 |
| Authored test suite native typecheck | PASS |
| Authored runtime test invocations | **NOT_RUN — 14 cases authored, zero executed** |
| Full application/package build and metadata extraction | NOT_RUN |
| System Shortcuts execution and output consumed by next action | NOT_RUN |
| Share Extension roundtrip and interactive Snippet | NOT_RUN |
| Physical iPhone/iPad acceptance | NOT_RUN |

The native compiler proof imports the existing original HanlinScriptExtensions modules from the retained 7de4 application products. Private proof copies add only that import to the two new production files and adjust the test import to the proof module. Original declarations, method bodies and assertions remain unchanged. This proves native API/type compatibility at that boundary; full original-target compilation, metadata extraction and runtime execution remain separate gates.

Final source SHA-256 values:

- `HanlinGetInvocationResultIntent.swift`: `907d22dd5f82be1a011647f508d42d3f9fe1a21d02bb5872f8f3ee7c36a8ab36`
- `HanlinInvocationResultFile.swift`: `1b3e58a2a1612eb9f0bdbd39bc2182b99225419a5ca93c0057f3c8678d66a97a`
- `HanlinGetInvocationResultTests.swift`: `baa42f922a8b37ea95c07d28cad6521091c19cd043bcb1485159175e45fc2e1c`

The focused suite covers native bytes and Hebrew text, Int64 JSON fidelity, null, rejected nested binary, pending and acknowledged work, every unsuccessful terminal status, cancellation semantics, concurrent exact-ID reads, preservation of receipts and namespace isolation.

## Retained attempts

1. Attempt 01 failed on four stale explicit module map paths inherited from an unrelated full application compilation recipe. The compiler cache and all evidence remain retained. Removing those explicit foreign-target paths did not change any import or production declaration.
2. Attempt 02 emitted the production boundary successfully, then found a Swift Testing macro/throwing closure inference error in the new concurrent read assertion.
3. Commit `88da2df7c6a` moves the throwing read into a local `let output` before the unchanged assertion. Attempt 03 emitted the final shared helper and intent and typechecked the complete final test suite successfully. Both owned process groups exited.

`native-boundary-evidence.tar.gz` retains all three preparations, reports, runner scripts and compiler logs. `validation.json` contains the source identity, stage results and artifact hashes. The native originals remain at `/Users/m1/builds/hanlin-shortcuts-result-3be487f3/` on Mac2.

## Integration handoff

The coordinator owns replacing the existing direct action's inline file mapping with `HanlinShortcutResultFile.make` and integrating this branch with the current host source. The presentation worker consumes the same helper. Each consumer retains its own actual execution/session owner.

A native presentation session UUID is not automatically a queue invocation receipt. The forthcoming Share adapter must publish through the original invocation executor after actual interaction and acknowledged state commit. System Share forwarding of returned extension items remains an Apple execution probe; the exact background lookup is the explicit result retrieval path when needed.
