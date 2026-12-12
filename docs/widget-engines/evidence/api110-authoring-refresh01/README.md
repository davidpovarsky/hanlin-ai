# Original ScriptWidget API 1.10 authoring refresh

## Product behavior

The refreshed original runtime exposes lazy readonly settings, nullable audio results and native Bluetooth functionality. The existing authoring generators now describe that same native API and validate its Settings/Bluetooth manifest contracts. There is no new runtime, compiler, renderer or catalog.

All 118 prior native method signatures are retained. The genuine generated inventory is 43 globals, 25 native objects and 125 methods. Availability metadata preserves native platform restrictions. Settings comparison keys use NFC to match Swift string equivalence while returned raw values and case sensitivity remain intact.

The seven source/test changes, four generated files and existing authoring-guide update were reviewed independently. The original strict native semantic fingerprint remains enforced.

## Actual acceptance

| Gate | Evidence |
| --- | --- |
| Original generation and both checks | PASS, 2026-12-11 07:26:28 UTC; 61 exact inputs; all four commands exit 0 |
| Original service suite | 19 top-level tests / 33 Node cases PASS, 0 failed/cancelled/skipped |
| Original manifest suite | 12 top-level tests / 44 Node cases PASS, 0 failed/cancelled/skipped |
| Combined original suites | 31 top-level tests / 77 Node cases; TypeScript 6.0.3, Node 24.22.0, Python 3.12.3 |
| Test input custody | 82 files / 1,861,917 bytes and 112 compiler/dependency files unchanged |
| Original public authoring behavior | The manifest suite builds and validates an actual MiniApp ZIP and exercises strict compiler errors |
| Full SDK audit and staging | Pending original installed Expo graph, audit --write/--check and stage/public consumer commands |
| Native app/UI/Shortcuts acceptance | Pending; no acceptance inherited from portable source tests |

The first collector incorrectly expected TAP summary lines although Node emitted its original default spec reporter. The service command itself exited 0 with 33 passed cases. Its complete output and original collector failure are retained in Suites/RESULT.json. Completion02 parses that same authentic output and executes only the still-pending manifest suite. No service replay, source modification or weakened test produced this result.

## Earlier original application failure

Run [48732088222](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48732088222) at product source 457f9202488acc54f914d7513b21c25b665907d0 stopped in original RuntimeCore preparation before native app tests. Its actual error was the unchanged manifest audit's source/schema drift check for ScriptMetadata.swift. The regenerated schema now matches the three current native hashes and six structure property sets; the complete audit still requires its own real execution and regenerated reference files.

The distinct unchanged-generator semantic-fingerprint baseline is retained under the prior coherent-runtime-refresh01/ManifestSemanticBaseline01 evidence. Neither failure is relabeled as a native app pass.

## Evidence layout

Source contains the final source receipt, reversible patch, immutable input closures and independent review. Generation contains the four original command logs and byte-exact generated-file publication. Suites contains both actual streams, exact inputs, original compiler dependency identities, the retained collector failure and completed result. Guide contains the narrow factual update and independent review.

Existing native Runtime6 and prepared-storage 15-method/29-case acceptance belongs to source 457f920 and its exact native dependency vector. This authoring-only change does not manufacture a new native test result. Device, Snippet, Share Extension, full application, signature and release gates remain open.
