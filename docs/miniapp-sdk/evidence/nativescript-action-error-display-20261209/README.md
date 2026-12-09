# NativeScript action rejection display — 2026-12-09

The original registered-action rejection callback could send a null error string when Error.message was not a string, or throw during String(error) before invoking the native reply. The existing native adapter interprets a null result and null error as successful JSON null. The correction keeps the original registration, provider ownership, successful JSON conversion and native cancellation/completion mechanisms.

Only rejection display conversion changes: begin with "Action failed.", preserve an existing string message, catch conversion failures, then invoke the existing reply once outside the formatting catch. No new engine, registry, API, catalog, store or dependency is introduced.

## Actual portable evidence

The same two appended regression methods failed against the original generated facade. The unchanged original Scripts/NativeScript/build-host-services.mjs --write generated nine files with the qualified retained TypeScript 5.9.3. Its original --check passed 11 methods: four existing action methods, two regressions, and five unchanged file methods. Original strict positive/negative type fixtures and generated-byte comparisons also ran. There were zero skips, failures or cancellations in the candidate check.

The baseline remains a real failure: 1ddba2158449287c008366b1cea2ca03a2a9438a80718a6aa5d2d8988321b1f5.
The candidate result is 8887766cbd140dc9fb268e6a4ff9b95d233e39eaadf5dcdc58ebee038900063d.
The exact compiler, Node version, input hashes, raw output, original timeout/closure observations and correction diagnostics are retained in Author. No test replay was needed for integration: all 31 relevant current input hashes match that actual run.

## Source and generated documentation

The 11 product paths contain two authored source/test changes and nine original producer outputs. Eight generated outputs change only their source-hash banner. Twelve exact inverse operations reconstruct all eleven original files. Public declaration bodies are unchanged.

The original source-inventory and reachability writers/checkers passed after integration: 104 source files, 223 public exports and 100 source-backed reachability cells. Only four inventoried source hashes change. All public exports and all 100 cell qualifications remain identical: 90 partially wired, 10 not tested, zero surface E2E passes, physical acceptance NOT_RUN. The project-target reference catches up to the PBX already committed at parent1f05; this change does not edit that project.

The documentation snapshot records fixed parent 1f05e66d2d8a3cc2d4e8499eac516070a8dd3227 plus exact uncommitted source hashes; it does not pretend to know its future commit. The original audit uses retained @typescript/typescript6 package6.0.2, which reports TypeScript6.0.3, distinct from the original NativeScript compiler5.9.3.

## Review, integration and limits

SourcePeer contains the independent source/compiler/evidence review 280f81ada7ed408a828cb9fda1c74e320e3c9abaad25c0bd3be45d1ef588920b. GeneratedPeer contains independent documentation/source-vector review ed373a875b0f0f5b99d91c34cc6a414f85f88a276cc426d3a3e929f739a1e113. Both found no blocking issue within their stated source scopes. Root independently verified the source reversals, exact31-input integration, actual audit receipts and preserved preexisting worktree states.

The original CI planner and map are retained unchanged. Its selected groups are a plan, not executed CI or native acceptance. Swift, Apple NativeScript VM, native cancellation, installed current runtime package, actual Share/Snippet/Shortcuts-next-action and physical-device acceptance remain separate and NOT_RUN for this correction. The historical source/failed attempts are preserved; no main merge or distribution is implied.
