# BusyBox ordinary support/config source custody — UNIT2

This source-only proposal prepares one bounded collection of the 30 support/config inputs already enumerated in frozen proposal `fe523a7b137c0f84faa3c6e42e0fc3b23a4220a4`. No request or collector execution has occurred in this unit. Root source review and separate dispatch authorization are required before collection.

The exact original aports revision is `670c4c332e98ff2e88db95867c088c82161d1cf5`. The retained24336-byte APKBUILD has SHA-256 `cb3b747181db45907d3cbff3f58b7496386f9df92199ae14884cbb884837b0ff` and Git blob `3f293eaee4a0dd8af2c30242f17fd08c6985d2a1`. Each proposed file's SHA-512 must occur under its exact filename in that recipe. The recipe is parsed as text only and is never sourced or evaluated.

## Existing custody code reused

The collector reuses the established UNIT1 official API custody implementation at `dfd99be7194045e9860fd141df7d7475a39597da`. Fourteen helper/class ASTs are unchanged; `reuse-analysis.json` attributes them to the original source hash. The API decoder and request capture retain their existing byte/ref/Git-blob checks, with a narrow change to authenticate one of the30 support filenames and additionally require its declared recipe SHA-512.

UNIT1's optional404 alternate path, recipe lexical-declaration analysis and unresolved-origin projection are removed. This unit has no alternative candidate or retry. It is a one-off evidence collector and adds no runtime manager, package solver, updater, service or workflow.

## Fixed admission and bounds

The collector accepts only the30 exact filenames, official API URLs and source revision in `specification.json`. It verifies clean exact controller HEAD, committed collector/spec bytes, the externally supplied spec SHA-256, and the immutable original proposal/recipe Git objects before any request. Its private output directory must be absent.

At most30 sequential HTTPS requests are permitted, with no redirect, alternate URL, retry, proxy credentials or source execution. Each request is limited to20seconds and2MiB of raw API body; decoded content is limited to1MiB/file. Aggregate raw bodies are limited to16MiB and aggregate decoded content to8MiB. The campaign has a600second outer ceiling with570seconds for work and30seconds reserved for bounded closeout. An existing logical evidence writer enforces a64MiB owned storage ceiling, including a2MiB closure reserve. A fresh measured128MiB free-space floor covers this small own envelope and margin; it does not reduce another owner's reservation.

Every successful file must have matching API filename/path/ref/commit, strict base64 with declared-size length/padding and remaining decoded-budget checks before decoding, declared size, SHA-256, recomputed Git blob and original recipe SHA-512. Present identity headers must also agree. HTTP errors, malformed identity, ambiguous JSON, size/deadline violations or digest mismatches stop the campaign immediately. Already received bytes and the first failure are retained; remaining files stay NOT_STARTED.

Downloaded content is saved as inert `decoded-source.txt`, with its original filename and executable-mode declaration recorded only as metadata. No fetched text is imported, sourced, compiled or executed, and no declared executable bit is applied.

## Dispatch after root review

Use the exact reviewed frozen commit and specification digest:

```text
/Applications/Xcode.app/Contents/Developer/usr/bin/python3   /Users/m1/builds/hanlin-linux-ci-controls-ff770f81/docs/runtime/linux/busybox-support-unit2-20261208/collect_support.py   --execute-authorized-once   --expected-commit <reviewed-commit>   --expected-spec-sha256 <reviewed-specification-sha256>
```

Root owns archival and publication. The existing original BusyBox archive is not downloaded or rehashed. The closed UNIT3 apk-tools archive and receipts remain immutable. This unit includes no patch, vulnerability/advisory or reproducer retrieval and does not resume the stopped AWK lane. It performs no signature verification, full-index scan, test, package install, native/guest/device action or runtime/lock change.

Successful source custody alone does not establish corresponding-source completeness, subpackage applicability, build-toolchain closure, legal/security clearance or distribution permission.
