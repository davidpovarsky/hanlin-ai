# ScriptWidget exact JSON storage — original runtime regression

## Product defect and bounded change

The active original authoring contract declares ScriptWidgetJSON as null, Boolean, number, string, array, or object, and declares $storage.set/get for that exact type. The original transactional storage adapter converted dictionaries into its existing JSON Data representation but left explicit null and arrays containing null as raw Foundation values. Its unchanged property-list budget check therefore rejected CFNull before the action could persist.

HanlinOriginalScriptWidgetSession.swift now normalizes dictionaries, arrays, and explicit null to the already used JSON Data representation both when restoring state and when accepting a write. Export decodes that existing Data with JSON fragment support. No storage schema, namespace, engine, generated API, callback route, or budget is replaced. Existing scalar storage remains scalar; existing setJSON/getJSON object behavior and rejection of arbitrary non-JSON binary Data are retained.

## Exact source and execution

Source branch: hanlin/final05-bridge-20261204, predecessor b69fc0d95ab82291e4e0ebe76e4ebd502625f3d3, original base 0da39210a607792feb67ebfd3a25da7a1ec0c548.
Baseline production file SHA256: b419a2741e8a05dc4acbe6d3f614e9d7395ef48e6e3f42f6c31fcd7b02670f5b.
Candidate production file SHA256: 6369224e16ec4de0dd5cc9a891c0241136375db0a86da8466c7a4dec867cb520.
Frozen original-target test file SHA256: 2f7a74f152821dbbe1334fa2274ee5d5e95fde1e5af8954e47661f5736278f50.

The same three tests ran through actual HanlinScriptExtensionStore, artifact loading, HanlinWidgetActionExecutor, original ScriptWidget, and real JavaScriptCore. Each storage case writes the exact value, checks its immediate getter/key presence and other original APIs, reopens the store in a fresh action/runtime session, and checks the persisted value and revision. Test inputs include explicit null and nested arrays with null, Boolean, integer, fractional number, Hebrew, and emoji. No stub dependency modules or fake runtime were introduced.

| Gate | Exact result |
| --- | --- |
| Baseline, 2026-12-04 02:54:46–02:54:55 UTC | 3 executed: 2 FAIL at original NSCocoaErrorDomain 3851 / CFNull; binary rejection control PASS |
| Candidate, 2026-12-04 02:58:50–02:58:59 UTC | 3 PASS, 0 FAIL, 0 skipped; 5.37 s build, 0.343 s test execution |
| Prior actionParameters test bytes | Unchanged at 0f0b4af85500ac134c9a5bb41fc3258b4b18be4977899a4c0c8d6d89b04d36c0; not rerun for count |
| iOS app / actual WidgetKit intent dispatch / OS extension / physical device / signing | NOT_RUN by this focused component gate |

The original Platform source inventory contains 487 files pinned by Git object identity and byte size. Before both commands the runner checked the complete copied inventory. Baseline: 485 equal to 0da plus exact current ShareStore (15e8e558…) and the already reviewed executor actionParameters fix (0750b119…). Candidate: the same qualified graph plus this single Session file; 484 files equal to 0da. Original six upstream dependencies and the same Package.resolved (1111cd7220323be9e2091de4a7689c44af71ed3f665ae46b55bef1fc9eb4df1f) were reused from the prior original target proof. The small driver only selects original product dependencies and original test files; it does not replace the original module graph.

## SDK and release boundary

SOURCE-INPUT-MEMBERSHIP.json records the canonical source rules and actual original collectSDKSourceInputs output. Neither this Session leaf nor the preceding executor leaf is among the 16 native recipe inputs. Both are direct members of the recursively fingerprinted original SDK roots, so a source-current Node Host SDK preparation is necessary under its existing sole owner. This record does not qualify an old archive for the changed source, regenerate metadata, or claim acceptance of the complete integration candidate. Generated API provenance and the original release11301_seal producer remain with their existing owner.

## Evidence custody

RAW.tar.gz contains the byte-exact Mac2 runner, logs, results, driver, dependency pin file, source inventory, and frozen test/production snapshots, plus the source baseline and canonical membership receipt. RAW-MANIFEST.json records every member length and SHA256; archive readback verifies each member. Readable baseline-results.json, candidate-results.json, SOURCE-MANIFEST.json, SOURCE-INPUT-MEMBERSHIP.json and toolchain.json accompany the archive. Logs are immutable; no failure was hidden or rewritten.

No original native25, producer, shipping SDK, simulator application, or TestFlight run was repeated. The earlier published 8401 release and original SDK producer remain unchanged.
