# Stage 6: original import, Bridge and NativeScript files integration

This isolated following-stage candidate extends the same PR38. Original PRO-03 retains main, SDK production and release ownership. The frozen App99158 and SDK3aeb/run47264940363 are unchanged.

## Product changes

Import operations now own their captured staging files until their original workers finish. A replaced preview cannot discard an active earlier reader, and stale Install, Discard, diagnostic and repair requests cannot act on a newer attempt. Installation returns its actual installed package ID to the original delivery receipt. Catalog, standalone App and Studio callers carry the exact attempt identity. The two new user-facing states have original EN/HE/zh-Hans catalog entries.

Bridge idempotency uses the bytes produced by the existing sorted-key JSON encoder, preserving payload kinds, exact Unicode, URL text and fractional dates. Selected text is checked by exact UTF-8 bytes after the original UTF-16 range guard. The existing stores, locks, callbacks and persistence format remain the authority.

NativeScript exposes readBase64, writeBase64, delete and list through the same original Host file broker used by Expo. The original four storage areas and captured installed-package scope remain in force. No extra approval gate was introduced. Actual native requests retain the existing admission, cancellation and delivery lifecycle. NativeScript source, declarations and packaged fixtures were emitted and checked by the original generator.

The complete original FINAL04 Workspace restore leaves7cf/9d were integrated before generation. All original24 dependency preimages and postimages were verified. Shared generated-file conflicts were resolved only to independently verified original0bf output bytes, retaining Workspace and the new files API together.

## Verification and limits

STAGE6-ROOT-REVIEW.json binds exact source, original raw receipts and the remaining native gates. Root independently checked15 facade/generation raw references,10 facade inputs,4 baseline inputs,17 generator inputs and all10 generated outputs. Five unique fixture cases changed from5 failures to5 passes; the packaged check repeats those5 with4 unchanged existing cases. This is not native I/O acceptance.

The original Bridge package ran the same4 new cases: baseline3 failures/1 control pass, candidate4 passes. Its full37-member raw receipt and19 source inputs were independently reviewed. A subsequent one-line App selector correction uses the callback-capable original completion route; it passed syntax only and remains NOT_RUN as an App test.

Import concurrency4 new test functions expand to5 cases in the original application composition suite. Native files add5 selectors to the original Host suite without changing its prior25 bodies. Neither application suite has run on this following-stage source. Prior source-gate3 applicability is recorded per input; changed files do not inherit its result.

The four new W4 examples are present in the original nine-project catalog. The original source-only copy helpers exported all77 project files and their derived index with exact content. The first root comparison wrongly treated the exported index as a byte copy; it was corrected to verify the original helper's explicit path/entry projection and exact JSON serialization. No product or test execution was replayed. A shipping SDK, installed Studio and native interaction are separate open gates.

## Current common App boundary

Original FINAL04's App99158 build stopped at Hermes signature verification, before tests. Original PRO-03 owns recovery of the exact sealed resource; the ongoing original3aeb producer already contains the packaging fix. This candidate introduces no substitute signature, producer, catalog or App job. Work on Studio, original demos and extension concurrency continues independently.
