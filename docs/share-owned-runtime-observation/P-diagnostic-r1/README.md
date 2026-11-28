# Owned Share failure observation

Status: **source reviewed; compiler and native execution NOT_RUN**.

The original real NativeScript Share test can receive a terminal failed receipt before its existing wait expires. Its old timeout-only diagnostic therefore does not expose that receipt's failure enum on the fast path. The actual retained failure does not establish whether lookup, callback execution, a runtime result, or decoding failed.

This one-file diagnostic records a fixed, allowlisted last-observed callback phase and prints bounded receipt metadata only when the original status/attempt predicate is false. It uses the already-read original receipt. The success and error reply expressions still execute once, and the original request/results, assertions, cancellation/queue predicates, two sessions, five runtime engines, and timing remain unchanged. The fixture body is explicitly amended for observation; it is not claimed byte-identical.

The phase scalar is reset and may be overwritten. It is not an atomic event history, batch ownership proof, or proof that a phase did not occur. Registration-call-returned does not mean registration was accepted, and before-reply precedes serialization and the reply call. Diagnostic bridge failures are swallowed. The bounded output contains no shared text, payloads, source, stdout/stderr, or arbitrary error descriptions.

Independent W2 review checked all seven original packet payloads, both whole-source inverse forms, all 18 original assertion lines, all four timing lines, and unchanged await/Issue.record lines. The actual patch is retained losslessly in source.patch.gz. The original P Git bindings and the original source qualification are retained alongside the review.

Root owns integration and future original test acceptance. This adds no production capability, runtime wait, native test, success fallback, or acceptance result.
