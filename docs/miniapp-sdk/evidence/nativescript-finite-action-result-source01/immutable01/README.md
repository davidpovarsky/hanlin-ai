# NativeScript finite action-result preservation

The existing NativeScript action facade allowed JSON.stringify to silently turn a handler's primitive NaN or infinity values into successful null results, including nested values. The native consumer could not recover the lost number from that success payload.

This cut adds the finite-number check to the existing JSON.stringify replacer in Scripts/NativeScript/host-services.ts. A rejected number reaches the existing once-only failed reply. The provider, caller, action capability, original handler promise chain, successful reply, guarded error formatting, and native completion/cancellation contract remain unchanged. It adds no parser, validator engine, exported helper, module, dependency, or runtime.

## Scope and generation

The base is fixed Git c45647429f16ad77da8a307c3bd3cd4af4678040. Only the original facade and original action test were authored. The unchanged TypeScript 5.9.3 producer generated nine changed outputs: index.mjs contains the compiled correction, while the other eight change only the source-hash banner. COMPLETE-REVERSE-OPERATIONS.json restores all eleven changed files to the exact base with twelve literal/suffix operations. All 7,234 original action-test bytes and the five file-test methods remain exact.

This correction covers primitive non-finite numbers visited by the original JSON stringifier. It does not add a wider snapshot policy for toJSON, boxed numbers, omitted undefined properties, or unrelated serialization coercions.

## Actual checks

The same new test bytes were used for both sides. One filtered baseline invocation produced **1 PASS and 7 FAIL**: six invalid child variants failed because they returned lossy successful JSON, and their aggregate method also failed; the ordinary null/finite method passed. One unchanged original producer --write generated the outputs. One unchanged original producer --check then passed strict source/type/negative/package fixtures, exact generated drift, and both original Node files: **19 PASS = 13 top-level + 6 nested, no skips**.

The six variants cover root NaN, positive infinity, negative infinity, and nested object/array occurrences. Each successful candidate assertion also proves one failed completion and a subsequent ordinary request through the same provider. Seven valid null/finite/nested fixtures are assertions within one method, not seven separate tests. The existing error and provider tests remain in the actual full candidate run.

Raw output, result files, exact process IDs, and independent known-ID closure are retained. The existing 60-second child bound, 5-second TERM drain, and 2-second KILL wait were preserved. All three calls ended naturally; no signals or retries were used. No tests were replayed after the successful original check.

## Compiler custody

The initial preparation encountered a real metadata mismatch against the older retained compiler receipt. All 130 TypeScript package files still have the authenticated bytes/hashes, but 22 ancillary files have changed current modes/link counts. That failure and current observations are retained without changing shared files, modes, links, or requirements. The unchanged original portable driver's contract verifies the compiler and Node hashes, not historical 0644/nlink1 metadata, so the exact same compiler was valid for this original command. Pre/post current identity readbacks are separate from historical custody. No install, network fetch, or compiler substitution occurred.

## Integration and limits

SOURCE-IMPACT.json proves four affected original inventory rows and unchanged other 100 rows. All eleven changed product/test paths are outside the frozen A2UI 837-path vector and 14 authored paths; no A2UI/S3/SDK packet is changed. INTEGRATION-COMMANDS.json supplies the exact prior original inventory/reachability/planner commands for Root's later isolated combined integration. Those commands were not replayed here, and generated audit documentation was not hand-edited.

Root reviewed the complete authored correction, raw actual results, original driver, and closure, and authorized one local source/evidence commit. Publication remains local; no PR head, public branch, WCI, main, deploy, or native host is changed by this cut. Swift, Darwin, simulator, device, and actual NativeScript-host execution remain **NOT_RUN**. PLAN.json and earlier source freezes retain their original pre-run statements; FINAL-RESULT.json and raw receipts carry the actual outcomes.

All raw patches and logs are kept verbatim. Product-only whitespace validation passed; any later full evidence-diff whitespace warnings must be reported separately rather than rewriting evidence.
