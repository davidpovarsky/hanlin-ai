# Memory retrieval public error privacy

Source fix: `13a519f133d0fea64e107bed4d520e9fdcd61805`.
Baseline: `6e6315186e7774cd82c4d213dc49c3afb4df2eca`.

`APIManager.retrieveMemory` returned `error.localizedDescription`
in its tool-facing String. Store and access errors are not a public-data contract
and may contain private host or user details. The catch now returns a fixed
public failure message. The existing Chinese/English prefix remains unchanged,
so both original prompt builders still recognize and omit failed retrieval.

The product delta changes only the error projection. It does not replace the
retrieval/ranking implementation, change the canonical store, add a provider or
alter memory budgets, UI, scope policy, migration or import/export behavior.

## Focused execution

The runner extracts the complete original retrieval method without rewriting its
body. Store/read and access-control boundaries are explicit synthetic fixtures;
no production SwiftData, live memories, provider, credential or user archive is
read. The isolated executable uses the original resource-unavailable fallback,
not the production memoryConfig bundle. These tests prove public error handling,
not the underlying authorization implementation or retrieval-quality benchmark.

On replacement Mac1 M4, Apple Swift 6.4 / Xcode 27.0, Swift language mode 6:

- Baseline compiled and executed five cases. Two FAILED because synthetic private
  error detail reached the return value; three compatibility cases passed.
- Fixed source compiled and passed 5/5 cases: store failure, access invalidated
  after read, initial access denial with no store read, successful authorized
  fixture read, and empty query with no read.
- Every error detail used in the tests is synthetic. The original failed logs
  remain under baseline, alongside their input and harness hashes.
- No provider/store/device acceptance is inferred. The 100-scenario Memory07
  matrix, context-budget/quality work and Memory01–11 completion remain open.

```sh
python3 Scripts/Tests/run_memory_privacy_tests.py \
  --output <new-output-directory> \
  --source-sha 13a519f133d0fea64e107bed4d520e9fdcd61805

```

Receipts include every input hash, extracted-method and generated-harness hashes,
source revision, compiler, platform, command, exit codes, UTC times and case
outcomes. Baseline and fixed use identical fixture/runner bytes.

The previously tested formatter is unchanged: extracted method SHA-256
`dbc6cc38e3c11e8c119537bfbf97877d5fc74ec4112cec9c4cdb56da3bd76e6b`
matches the original PR96 receipt. Its cases were not rerun for this separate
retrieval catch change, and no fresh formatter pass is claimed.
