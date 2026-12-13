# Original MiniApps Share validator — failed actual run

**Actual result: 9 PASS / 1 ERROR. The whole original ten-test suite is FAILED.**

This directory preserves one real execution and its full source/stream/process custody. It adds evidence only to receiving commit `979c6eefdd67157100e53a30a1a37e9e521b3d76`. It changes no product source, fixture, dependency lock or release state.

## Actual execution

The original command was:

```text
/usr/bin/python3 -B -m unittest discover -s Scripts/SDK/tests -p test_system_extension_targets.py -v
```

Job `job_3ea5c92dc973` ran from **2026-12-13 11:12:32.260794 UTC** to **11:12:48.303062 UTC** and exited **1**, with no provider error or truncation. The original unittest log reports **10 tests in 7.089 seconds**, with one ERROR. Nine cases passed, including the test that executes the genuine Swift package generator and verifies idempotence. There were no assertion failures, skipped tests, expected failures or unexpected successes.

Read the [complete original log](ORIGINAL-UNITTEST.log), [raw execution receipt](ACTUAL.json), [terminal provider](PROVIDER.json) and [complete outcome oracle](ORACLE.json). The original runner retains its 120-second Swift child limit, with a separate prospective outer 180-second command limit and 400-second checked whole-run budget. These limits were not loosened.

## Failure and proposed correction

`test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps` errored at its line112 exact source-string lookup. It expected the old spelling `guard Self.isAvailableForCurrentProduct else { return }`. The receiving production implementation uses the captured product identifier and its transfer-state guard before publication. The production guard is present, but this source-based fixture did not recognize its current spelling.

The failure remains a failed acceptance gate. Source inspection is not a passing test result.

A separately reviewed candidate `c40ec3862b79c61d215af7c7f2c6a3435febc7f0` changes only that original fixture method. All nine other methods and all13,008 outside bytes remain unchanged. It preserves the original protection obligations and adds five assertion sites. Its independent source peer is `1e206727dfbcfa5e2adb7985213fa4a3267bf7b7`; AST record `30524994aa83c683b5d94153f314b3df19a349d7` passes. **That correction is not integrated or executed by this evidence commit.** It receives no PASS credit here.

The next useful execution is the changed original method, after its source/ownership/input checks. The nine unchanged valid cases should not be repeated merely to create a new aggregate label. Any later combined assessment must identify the separate exact runs and their preserved input joins.

## Source and process custody

Execution uses the frozen source commit `860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc`, tree `4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0`, with exactly **811 files / 10,472,340 bytes**. The [current selected-input join](CURRENT-979-SELECTED-JOIN.json) proves these inputs have no intersection with the ten TypeScript integration changes in receiving979. This is selected-input provenance, not full-repository or native acceptance.

The original stage and its independent return preserve all811 files, the775 original discovery paths, all five selected real Swift tool identities, and the actual Git-delivery captures. The bound runner differs from its inert original in exactly three materialization constants; its inverse and syntax/physical checks are retained.

After the failed test command, Root independently reread all811 sources,775 discovery paths, three controls, five tool identities and the complete log. Seven PID/birth identities, six process groups and two sessions were absent in two samples at **11:20:18.036540** and **11:20:18.290410 UTC**. The existing own lock was free. Retained allocation was18,182,144 bytes before writing the independent return; retained files were not deleted or credited as freed capacity.

[The sole actual-result peer](ACTUAL-PEER.json) independently joins the complete published stage, execution, log and return records. The exact39-range raw transfer has no failed provider or outstanding host call. Original receipt bodies and nanosecond values are retained byte-for-byte; this README and INTEGRATION.json are derived explanatory records.

## Scope still pending

This evidence does not provide Apple compilation, AppIntentsTesting, native UI, actual Shortcuts Share/Snippet interaction, physical-device or notification acceptance, signing, archive/export, Apple validation or TestFlight. Historical results on other candidates are not transferred. Main ownership and native/release execution remain separate.

## Complete original records

| Record | Git blob | Bytes |
| --- | --- | ---: |
| [MATERIALIZATION.json](MATERIALIZATION.json) | `2e389574ebf1f46745ae580398227ef6745ad49b` | 2432073 |
| [MATERIALIZATION-RETURN.json](MATERIALIZATION-RETURN.json) | `895b9860f6e026a6cee95b790cbdfdbda42209c5` | 839664 |
| [MATERIALIZATION-PEER.json](MATERIALIZATION-PEER.json) | `2bd74d15d347022b98350dcc899c13c93ec66202` | 44080 |
| [MATERIALIZATION-TRANSFER.json](MATERIALIZATION-TRANSFER.json) | `9f95e62ec64b3f8236cca17f85d5cbbb06638d03` | 159777 |
| [EXECUTION-TEMPLATE.py](EXECUTION-TEMPLATE.py) | `04da717bef82cb8463f5706b877b5ddaca3b4673` | 24486 |
| [BOUND-RUNNER.py](BOUND-RUNNER.py) | `0a0845e97a2330f230c0d4d78b08f949d93d5b36` | 24527 |
| [BINDING-PEER.json](BINDING-PEER.json) | `7e91bcb177403405effdbc25344419a590191102` | 8021 |
| [BINDING-ROOT.json](BINDING-ROOT.json) | `75f6707540108279a15e15897d8a8a9e17cd1836` | 279 |
| [BOUND-AST-PHYSICAL.json](BOUND-AST-PHYSICAL.json) | `06b4ba784f235642c130edb70639fa3f5d18f68d` | 1241 |
| [EXECUTION-INVOCATION.json](EXECUTION-INVOCATION.json) | `39914b900c044bb219cf51ac5f23818fade40260` | 4721 |
| [ACTUAL.json](ACTUAL.json) | `4209b05fbcda79499ec6f15f76a997c0799d398e` | 809018 |
| [ORIGINAL-UNITTEST.log](ORIGINAL-UNITTEST.log) | `912f86543293cd1dbf5e52bdcd069a204596088c` | 2833 |
| [PROVIDER.json](PROVIDER.json) | `05cde97959112d8fb7cb16247e36ef42453675f9` | 1745 |
| [ORACLE.json](ORACLE.json) | `190b49e554e67edca929ac0b28a9fed1a871d5a4` | 9430 |
| [LOG-PEER.json](LOG-PEER.json) | `cd636240172d3a772650c8e33761da425c95fbe9` | 11183 |
| [INDEPENDENT-RETURN.json](INDEPENDENT-RETURN.json) | `98f483f299ce3166985adffb646a1eb076786d8d` | 430289 |
| [RETURN-SUMMARY.json](RETURN-SUMMARY.json) | `101a4f84432dec21c65b165af17f6bf99130c0ed` | 2391 |
| [ACTUAL-TRANSFER.json](ACTUAL-TRANSFER.json) | `5ee40146038405eb5dda0d6b7c40300b613c7198` | 56578 |
| [ACTUAL-PEER.json](ACTUAL-PEER.json) | `e9d778bb5f8bfb10de31124cac0b39d89f771de0` | 29901 |
| [CURRENT-979-SELECTED-JOIN.json](CURRENT-979-SELECTED-JOIN.json) | `474c5154cf1d7859d63160848772f5a3be421024` | 1678 |

[INTEGRATION.json](INTEGRATION.json) records the additive publication scope and each complete record's SHA256. The evidence directory can be removed from the resulting Evidence tree to restore the exact receiving tree; no product file participates in that inverse.
