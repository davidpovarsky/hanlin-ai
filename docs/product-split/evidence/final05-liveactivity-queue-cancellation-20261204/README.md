# Live Activity queue: cancellation of an admitted waiter

Source base: `2957b9a75483519b1e0324cfbfd0c707eb5dac39`. Owner task: https://app.asana.com/0/0/1220918048685221/f.

## Product change

The existing queue canceled its internal task, but that task still awaited its predecessor before observing cancellation. An admitted waiting caller therefore could not return while the predecessor remained suspended.

The original actor now separates its waiting caller's result from the actual serialized operation. A private synchronized result slot resolves cancellation only before operation admission. The original task retains its serialization tail until the predecessor and any entered operation drain. Cancellation of an entered operation still reaches that task and the caller receives the operation's actual outcome. There is no new public API, dispatcher, queue schema or ActivityKit implementation.

## Actual proof

| Gate | Exact result |
| --- | --- |
| Original baseline, two new frozen cases | **1 FAIL / 1 PASS**; actual Swift command exit 1 |
| Candidate, all affected queue cases | **5 PASS / 0 FAIL**; three original + same two new cases, exit 0 |
| Pre/post input identity | All three phase inputs unchanged; test and private driver identical across phases |
| Existing tests | Three original test bodies and their original helpers preserved byte-for-byte |

The canceled waiter is confirmed admitted using an actor-isolated, test-only reflection observation of the original matching-key tail UUID. Missing reflection metadata fails the fixture; it is not treated as a product failure. The original baseline failed the before-release cancellation assertion, after this admission check succeeded. The entered-operation control passed both times. The later successor overlap check gives a 100 ms scheduling opportunity and asserts final trace counts; it does not separately observe successor admission before the negative check. Only the first canceled waiter has deterministic admission observation. No stronger scheduler or ActivityKit guarantee is inferred.

The private component compiles the **complete original independent Foundation helper** and **complete original test file**, with Swift Testing on actual Mac1/Xcode 27.0. It does not substitute queue behavior or dependencies. It is not a full HanlinPlatform/ScriptExtensions target build, an ActivityKit test, a system delivery or a UI/device/APNs result.

Baseline ran 05:50:41.984962–05:50:55.825485 UTC; candidate ran 05:51:45.473989–05:51:49.196966 UTC on 4 December 2026. Maximum child RSS was 344,293,376 and 244,219,904 bytes respectively. Existing QL jobs were retained. The prepared Mac2 graph was never executed for this queue proof.

## Source and artifact boundaries

The queue is absent from the original 16 native preparation inputs and the exact 41 ScriptWidget declaration-source rows. The original SDK collector **does include it** through the complete Extensions source root. The source fingerprint therefore changes for the following Node/SDK composition. No shipping SDK, archive, catalog, native artifact or frozen producer was modified or rebuilt by this leaf. Full archive/source applicability remains with the original producer.

`PROVENANCE-MEMBERSHIP.json` records the exact source membership calculation. Its read-only source collector ran on the observed Linux Node 24.22.0; it is not a Node 24.5 runtime or compiler acceptance claim.

## Evidence

`VERIFICATION.json` identifies exact sources, commands, tests and job boundaries. `RAW.json.gz.base64` contains a lossless 20-member map of original source/test snapshots, logs, input/result receipts, the private driver/runner and explicitly scoped environment receipts.

The environment projections exclude unrelated whole-host process command lines from the committed artifact. Original full environment receipts remain intact on Mac1, and each projection includes their hash and the exact omitted field. No original test output or input/result receipt was edited.

The first scheduling-ambiguous test draft and unexecuted Mac2 preparation remain in the external checkpoint and are not counted as tests or product RED.
