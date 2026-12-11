# NativeScript loader binding intake

This change prevents NativeScript package preparation from treating a locally bound `require` value as a package loader. It also retains undeclared packages reached through a renamed `createRequire` import or an initializer alias of a genuine loader.

## Source

The intake is based on Hanlin commit `09ae5206b01f9b85043398ca3df9391fa64843dc`. It reuses the original `runtimeImports` implementation from the authoring owner's `dc55fddc1e3904077cc6b1ca919fa1ef4b081156` and four original callbacks. The existing TypeScript binder identifies lexical symbols; the existing package copier, path guards, diagnostics, compiler, runtime and public build route remain in use.

Only the existing `runtimeImports` function changes in production. Its old 831 bytes become the original 4,068-byte implementation. The rest of the current 102,252-byte parent source remains exact. The 53,432-byte parent test is an exact prefix of the candidate; four callbacks add 11,353 bytes. All 37 current prior callbacks remain unchanged.

The change follows local initializer aliases. It makes no claim about reassignment, general dataflow, or the separately owned `loader.resolve` and SDK declaration-root changes.

## Actual focused regression

The same final test fixture ran once against each production source in the original bounded runner. Both arms used the original Node v24.22.0 and installed TypeScript compiler 6.0.3. The compiler's alias package declares version 6.0.2; the actual compiler reports 6.0.3. The current qualification records that distinction.

| Original callback | Previous production source | Candidate |
| --- | --- | --- |
| Local require bindings with an unbound package in another emitted file | Expected failure: local data incorrectly treated as a package | PASS |
| Undeclared package loaded by genuine createRequire | PASS control | PASS |
| Package loaded through renamed createRequire binding | Expected missing-copy assertion | PASS |
| Package loaded through initializer alias of genuine loader | Expected missing-copy assertion | PASS |

Baseline: four selected callbacks, one pass and three intended failures; natural exit 1. Candidate: four selected callbacks, four passes and zero failures; natural exit 0. Both have zero skips, cancellations and timeouts. The other 37 callbacks were filtered out and are not reaccepted here.

The callbacks exercise the public build path, actual TypeScript compilation, package copying, emitted ESM imports and the original CommonJS control. They check preserved source inputs and actual loaded values, including 42.

## Execution custody

Sentinel job `job_1956dae678b2` ran from 15:58:44.821942 to 15:59:20.231735 UTC on 2026-12-11, as recorded by the development host. The provider duration was 35.41 seconds. The baseline child took 14.3428 seconds and the candidate 13.1425 seconds. The original 50-second shared window and 15-second child limit were retained.

Each arm materialized exactly 12 source files: baseline 291,890 bytes and candidate 295,127 bytes. The final test fixture was identical. Original source inverses were checked before execution. Node identity and all 146 compiler files, totaling 24,357,235 bytes, were verified before and after each arm.

The independent physical receipt observed all 24 source rows and raw logs unchanged, both temporary directories empty, and the known controller and both direct child PIDs and process groups absent twice at 16:01:43/44 UTC. It does not claim closure of arbitrary detached descendants, the observer itself, or Apple applications/devices.

The original runner's late remaining-time check after Popen and its possible loss of a final RESULT following a postcheck failure remain documented limitations. This actual run completed naturally and did not exercise those failure paths.

## Evidence and acceptance boundary

The source and runner receipts contain complete inverse groups, full-body identities and their independent reviews. RESULT.json, the four raw logs, PROVIDER.json and PHYSICAL.json are the actual retained outputs. PEER-ACTUAL.json and ROOT-ACCEPTANCE.json record their independent review and this intake's acceptance.

This is acceptance of the four selected authoring regressions on the frozen 12-file closure. It is not a full Host suite, native Apple, Shortcuts, Share, Snippet, physical-device, signing or TestFlight result. Dependency locks and SDK pins are unchanged.
