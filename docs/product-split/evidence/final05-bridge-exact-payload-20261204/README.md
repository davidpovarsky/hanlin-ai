# Exact Bridge payload and stale-selection repair

The original shared Bridge accepted canonically equivalent Swift strings as an identical request/result even when their Unicode byte sequences differed. Its original selected-text guard could also replace a byte-changed selection at unchanged UTF-16 bounds. These are data-integrity defects in the original transport/helper contract.

The store now compares its own existing sorted-key JSON encoding for admission and uses the same encoder for atomic persistence. Public models, Hashable behavior, schema, locking and wire types stay intact. The text helper compares UTF-8 bytes after its original range validation. The App session delegates duplicate completion to this original store before opening a callback, retaining its saved-result and cleanup behavior.

## Executed evidence

The unchanged real Foundation package, original Package.swift and original test sources were copied with all hashes into a private Mac2 workspace. Four new cases were frozen before the meaningful baseline. Actual baseline: three failing cases and one passing control, with four assertion issues. Actual candidate: four passed, zero failures. The test includes cold reopen, before/after acknowledgement conflict refusal, unchanged exact retries, dictionary insertion order, fractional Date bit preservation, typed file/URL/text values, text-vs-JSON distinction and Hebrew/emoji UTF-16 selection context. The old fifteen test cases were not repeated.

Both original package products compiled under Xcode 27.0 / 27A266a and Apple Swift 6.4 on macOS 27. All nineteen input hashes matched before and after each meaningful run. A preliminary test-only compile error from three missing inner try annotations is preserved separately with zero executed cases; it is not a product RED. No assertions were weakened.

The complete original App session and augmented App tests passed iOS syntax parsing. The actual new App callback selector is **NOT_RUN** and requires the original coordinated App gate. No component result is counted as iOS UI, App Group delivery, downstream document save, physical device or release acceptance.

## Custody and source impact

RAW.json retains 37 individually gzip-compressed source/receipt/log members with byte counts and SHA256. All members were decoded and rehashed after pinned GCP-to-Mac2 SSH retrieval. VERIFICATION.json joins the exact baseline/candidate sources, frozen regression, commands, toolchain and outcomes.

SOURCE_INPUTS.json records the original SDK input-definition check. These three leaves are outside that Node authoring input set and outside the native sixteen recipes; all sixteen current recipes were rehashed against 73ff. This isolated fact does not qualify the parent candidate or existing artifacts. The shared Bridge and MiniApps App/consumer source gates still require the new source. No producer, generator, SDK install, signing or upload was started.

The separate repeated-reclaim queue hypothesis was rejected by source inspection: deferred is terminal in the existing contract. That code was neither changed nor tested again. OTZ/Pinkha receipt journals and active import/Studio ownership remain separate.
