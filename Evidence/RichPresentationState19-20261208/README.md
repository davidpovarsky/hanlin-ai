# Original rich presentation state: native build failure and exact successor

## Current result

The d411 candidate's original build completed preparation and project generation, then failed compilation in the whole original test file. **No authored test ran; 19 cases remain NOT_RUN.** Xcode exited65 after47.576375 seconds on 2026-12-08 at00:58:43UTC. The original production/fixture targets had compiled and the shared dynamic host had linked before the test error.

Source d411be118c972ab4bc13c38caf6ce216fb70876d includes144 whole original production/fixture Swift files plus the one whole15-method/19-case test file. It is distinct from the earlier c3e47 OpenUI fixture and from later Share request-file changes. No old test result is attributed to this candidate.

The test compiler failed at line205: a SwiftTesting #expect expansion could not infer two throwing canonicalJSONData calls inside the confirmation validator closure. Root's exact successor7e906e280cf60ff4ddb4121aca8b480706fa3727 evaluates those same calls into local values before the same byte comparison. The value assertion, all methods/cases and all144 production/fixture inputs are unchanged. This is a test-only correction, not a product workaround or accepted runtime result.

## Actual artifacts and process scope

All six original modules compiled as Swift6 with actual package identity hanlinplatform, arm64 iOS27.0 simulator / Xcode27.2. The83,340,392-byte HanlinRichStateNativeHost dynamic binary has SHA25683580ee29815f65ca646b0e7fdc0f8eb339011675aec561049ab7e943682749d. Its link map contains the six fresh aggregate objects and22 consumed members of the retained113-member original archive. The old host's exported symbol inspection found no definitions from those six production modules. These are concrete artifact facts; overall native acceptance failed and tests did not execute.

The original guardian controlled the Xcode process group. Actual Swift workers52087/52090 were observed outside that group through the shared build service. This limits the old own-group RSS/closure claim. After completion, all known controller/guardian/Xcode/worker PIDs51682/51698/51699/52087/52090 were independently absent and a fresh own namespace/output-prefix scan was empty. Full historical argv/start identities for those two already-ended workers could not be retroactively captured. No shared service or foreign process was signalled.

The next controller adds exact compiler write-output/UID/PID/start tracking, including final closure and RSS accounting. Its source peer review removed per-worker synchronous pipe output before cleanup and admitted the actual --output spelling. Mac2 original log/xcrun/realpath confirmed the scoped Xcode27.2 metadata executable; no wider executable prefix was introduced. Deadline/abort behavior of this new controller has not yet been fault-qualified.

## Successor state

The successor package preserves all159 source/provenance entries,145 original Swift inputs, native module/resource source evidence and old failure. It proposes compiling only the whole corrected test and two unchanged diagnostic host files against exact completed native modules/framework/resources. No source slicing, empty package targets, production recompilation, new dependency resolution or additional static archive linking is introduced.

Root independently reviewed the successor controller and159 original source entries. Source staging196/196 succeeded at01:31:36UTC, but preparation/compiler/test did not start: actual memory pressure was2, while the original gate requires1. The proposed180s build/2GiB own cap retains OS4GiB and current peer forecasts>=13GiB. Simulator1BD85 stays Shutdown. Boot, app lifecycle, signing and test execution remain separately unapproved gates.

## Evidence boundaries

The attached native-failure-essentials ZIP includes22 full payloads, including all phase results/preflight records, the whole native.log, diagnosis/closure/resource/provenance reviews, plus two inventories. FULL_RAW_MANIFEST.json lists all42 raw files, including full link maps, nm output and Build.xcresult. Those full binary/raw payloads remain unchanged on Mac2 and in the full raw archive; the essentials ZIP does not pretend to contain them.

Full raw archive path:
/Users/m1/builds/hanlin-rich-state-d411-3be487f3/native-attempt01/compact-failure-proof01/lower19-d411-native-failure-proof.tar.xz
5,238,816bytes, SHA256000331badaa452cd28a3847c69b0a617667c11ea7b9078c5779672d01d2d63e4.
The original ZIP is7,026,121bytes / SHA2564e060264d212e0cbc46931193dbc48ce4651743bceafd62d61d625605493bdc6.

The full transfer was paused after connector internal errors; its partial upload remains preserved. No encrypted offload or full remote-custody success is claimed. The smaller essentials transfer was fully hash-verified. Original native source, derived products, caches, every historical failure, raw files and simulator data remain untouched.

No UI, Shortcuts, system Share, physical-device, release or whole-shipping-package acceptance follows from this checkpoint.
