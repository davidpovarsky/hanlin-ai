# Require all frozen R6 compatibility controls and their metadata source

This successor changes the existing upstream workflow's compatibility minimum from 37 to 44 and explicitly records the new mandatory fetch-name-bindings.json input. The four existing commands remain unchanged. Their minimum counts are 24 dispatcher, 91 POC, 24 framework identity and 44 compatibility controls: **183 in total**. The receipt now requires exactly 39 source paths.

## Immutable source binding

The compatibility source is a57e71263429906c7dd95b1124313a82b0833cab. Its test module is 40,352 bytes, SHA-256 b110827b28eb9ba48cadd96919f173fb5b1909a4c62ffdde17ff6596bdc73599, with 44 test methods. Static AST comparison with the R5 source finds seven added methods, 36 unchanged existing methods and one intentionally changed existing admission method. This audit did not import or execute the owner module.

The new metadata fixture is 28,884 bytes, SHA-256 b8bde241f099096f4732970542e4c359a4b58b087847a4146d4f78a9f616dbb6. All 11 existing guest fixture files remain byte-identical to R5.

source-binding.json records all 39 paths with SHA-256, Git blob identity and precise origin. The two separate comparator files bind the unchanged integrated root 8e10fc2e827a83d96d2db5a89dcf4af6495c183d; the remaining owner inputs bind immutable R6; the two changed CI files bind the owned successor bytes. The complete comparison records the five R6 input differences from that root, without claiming that the earlier root already contained R6.

## Actual focused verification

Exactly three existing receipt-controller methods ran once at 2026-12-08T19:50:06Z using Python 3.9.6 on Mac1, with exit 0 and 0.180 seconds wall time:

- A synthetic 44-test compatibility completion is admitted, and the new metadata source hash is included among all 39 sources.
- Missing mandatory inputs, including the new fetch binding, fail before any suite process is launched.
- A synthetic 43-test result with exit zero and OK is rejected; skipped-control results are also rejected.

The receipt harness uses synthetic suite processes. These outcomes are **not** an execution of the 44 compatibility tests or the full 183-control hosted operation. The dispatcher still contains 24 methods; the other 21 method ASTs are unchanged. Raw stdout, stderr, actual argv, times, interpreter and source hashes are retained.

## Change and custody scope

Reversing only the added source path and changed minimum reconstructs the entire previous workflow byte-for-byte. Existing routing, permissions, exact-head checkout, producer/native operations, four suite commands, raw failure retention and upload behavior are unchanged.

validate_and_run_once.py is the exact attributed audit-and-three-control command used here. Its one-shot evidence-directory guard prevents silently overwriting this run. No owner suite, full dispatcher, framework comparison, hosted workflow, producer, native/guest operation, signature command, index scan or final inventory was run. Runtime, physical-device and distribution acceptance remain false.

The root agent owns integration, publication and any first hosted 183-control dispatch.

The raw delta.patch retains Git's single-space prefix on blank context lines. A whole-evidence whitespace check reports those four raw context lines; the separate check of the two actual changed source files passes. format-observation.json retains both outcomes. No test was repeated.
