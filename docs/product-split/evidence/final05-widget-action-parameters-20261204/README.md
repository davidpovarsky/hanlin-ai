# FINAL-05: ScriptWidget local action parameters

## Product change

The ordinary ScriptWidget WidgetKit action path serialized `HanlinWidgetActionCommand.parameters` correctly, then omitted the existing `actionParameters` argument when calling the original `HanlinScriptWidgetRuntime.run`. The original runtime therefore delivered `event.parameters = null` to the source handler.

The fix passes `command.parameters ?? .null` through that existing call. It changes no public signature, manifest schema, original renderer, native engine or generated API declaration. The separate original generator repair remains owned by its existing SDK producer.

## Exact original-source applicability

The full pre-change executor, ScriptWidget runtime and original element-command builder are byte-identical at `73ff7415a09fa4884ac7dc7447e9a76a6b5c8548` and `0da39210a607792feb67ebfd3a25da7a1ec0c548`. Their hashes are recorded in `NATIVE_SOURCE_IDENTITY.json`.

- Executor before: `781efebc72d75d0942f0d8a48b7713d3c3cfe2057947fdfbcfa04b000ea59ca6`.
- Executor after: `0750b1198da00f65e00543d4372bbd1dfc3516c0282de05579c6be3e6489f200`.
- Frozen final test file: `0f0b4af85500ac134c9a5bb41fc3258b4b18be4977899a4c0c8d6d89b04d36c0`.
- New test file belongs to the existing original `HanlinScriptExtensionsTests` target.

## Reproduction and validation

The same frozen two tests ran before and after the production change, on Mac2 with Xcode27.0/27A266a, Swift6.4 and the actual original Platform graph, original store, serialized original AppIntent and real ScriptWidget/JavaScriptCore:

| Source | Outcome | Exact failure or result |
|---|---|---|
| Original executor |2 tests /2FAIL |Both failed only at `delivered == payload`; actual delivered value was `.null`. |
| One-argument correction |2 tests /2PASS /0FAIL /0SKIP |Button and Toggle received the exact rich payload. |

The payload includes Hebrew/emoji, nested arrays/objects, null, Boolean, integer and fractional values. The tests separately check Toggle's intended Boolean, actual source callback count, persisted state after reopening the original store and same-nonce replay without a second execution.

Final baseline:2026-12-04 02:40:01–02:40:07UTC. Candidate:02:41:23–02:41:30UTC; candidate build4.20s and both tests0.144s.

Every one of the487 original Platform input files was requalified before each run. Baseline =486 unchanged0da files plus the exact current ShareStore fromdb14. Candidate =485 unchanged0da files, that same ShareStore SHA256 `15e8e558d319a9880b2b03719d812656f93d58b000f650014f96c64eea30d092`, and the changed executor. All six original upstream pins are unchanged. The verification driver selects original products and the exact new test file; no substitute dependency modules, mocks, stubs or alternate runtime are used.

These are native macOS component executions. They do not establish an iOS app/WidgetKit-extension archive, SpringBoard tap, simulator UI, signed device, timeline or TestFlight acceptance. Those gates remain with the coordinated candidate and original release owner.

## Retained setup diagnostics

All earlier attempts are retained separately from the final RED/GREEN comparison:

1. The initial runner misread the wrapper around the487-file source manifest and stopped before launching Swift. The corrected runner verifies its `files` map.
2. The first capture fixture wrote raw null into the original property-list storage and received CFNull rejection. Capture now uses the original string API with `JSON.stringify`, preserving every payload value.
3. The next capture reader used the tagged Codable envelope decoder on ordinary JSON. It was corrected to the original canonical JSON parser.

The final RED and GREEN use identical test bytes and the same exact rich-value equality assertion. No generic storage semantics were changed or inferred from these setup corrections. The original raw failures and earlier test-source bytes are included for review.

## Evidence

`RAW.tar.gz` contains all26 exact Mac evidence files, including raw logs, original/final runner, exploratory failures, baseline/candidate source, final tests, verification-driver manifest and pins. `MAC_EVIDENCE_MANIFEST.json` records each uncompressed byte count and SHA256 plus the archive hash. The archive was read back and every member checked. Final result/source/toolchain records are also readable separately.

GCP evidence: `/mnt/development/projects/evidence/hanlin-pro-coordination-20261201/FINAL-05/bridge/widget-action-parameters-20261204`.

Mac workspace: `/Users/m1/builds/hanlin-final05-bridge-20261204/notification-original-target/evidence/widget-action-parameters`. The bounded Mac2 compilation reservation ended at02:41:30UTC and was released to the runtime worker.
