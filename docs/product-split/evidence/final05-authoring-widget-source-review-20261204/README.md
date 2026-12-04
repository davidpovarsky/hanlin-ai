# Scoped independent source reviews

The authoring receipt change publishes success only after the original receipt write succeeds. Ten original raw references and four candidate Git inputs were independently checked; the same two actual compiler/filesystem cases demonstrate 1 FAIL / 1 PASS to 2 PASS. The original 25 test bodies were preserved and were not rerun. This is not native or full SDK acceptance.

The Widget timeline change uses the original persistence serializer to compare exact bytes inside the existing transaction. The source review found no new schema or renderer, and preserves the revision, nonce and render-retention branches. The three-case fixture was reviewed earlier in a46096a. Root's RAW30 execution receipt remains separately owned; this review does not claim independent custody of that run.

No product edits or repeated tests were performed for either review.
