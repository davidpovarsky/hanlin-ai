# Expo action result: validate and send one snapshot

The original service validated a handler result and then serialized that original object again. The retained two-test baseline demonstrates successful replies losing information: a getter returning 7 for validation and NaN on the next read, and a hidden toJSON method substituting NaN, both sent count:null. The same original oneRequest helper and serveMiniAppActions implementation produced those failures.

This two-file change extends the existing private JSON walker to return the data it has checked. The existing JSON.stringify/JSON.parse wire conversion receives only that snapshot. Plain-object entries are copied into a null-prototype object, so own __proto__ and constructor keys remain data and a non-enumerable serialization hook is not invoked. Arrays retain the original for-of traversal. Finite-number, cycle, plain-object and undefined rejection remain in the original walker/callsite. Shared non-cyclic references remain valid; the source result is not mutated. There is no new parser, serializer, validation engine, schema or public API.

## Original requirement and ownership

INT-02 (1220373923201005) requires typed results/errors through the canonical action path and no silent success. The unchanged original guide says action handlers return finite, acyclic JSON. REQUIREMENTS.json records the relevant current task/guide evidence. Root authorized these two original paths after a real reproduction, on an isolated worktree at 78e3b6f7ccc9e4616176543cd1a394e7ebb9c982. OWNERSHIP-INBOX.json retains the original development-inbox declaration. The published broker privacy change at that base stays untouched.

## Scope and preservation

- Packages/HanlinExpoUI/src/miniapp-actions.ts: the existing private walk returns a checked snapshot; its one callsite serializes that snapshot.
- Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs: four methods appended; the complete original 11,073-byte file is an exact prefix.

REVERSAL.json records the two literal source reversals and equality of exported types and the whole remaining service. Delivery identities, ACK validation, cancellation sequencing, the handler catch, transport error propagation, registration and invocation IDs are unchanged. No budgets, payload schemas, native channel, queue or generated catalog were changed. The usual source-inventory audit remains an integration responsibility.

## Actual validation

The original two selected getter/toJSON regressions failed (2 FAIL, 0 PASS), preserving raw baseline stdout/stderr and receipt. After the source fix, the original command `/usr/local/bin/node --test Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs` passed the complete directly affected file on Node v24.22.0: 30 reported outcomes, 0 failed/cancelled/skipped/todo, 14 top-level methods. The four appended methods use the unchanged oneRequest transport helper. Existing cancellation, ACK identity and normal failure tests are part of this same run. TEST-LEDGER.json gives exact method names and clarifies nested/aggregate counts.

The additional cases check one getter read, no hidden toJSON call, null-prototype/special-key/shared-value preservation, and original rejection of nested non-finite/undefined, sparse/cyclic arrays, non-plain objects, Date, function and Symbol values. The baseline and candidate use the exact same new test bytes. Product-only git diff --check passed. Raw patch/reversal artifacts retain their original bytes even if a whole evidence diff reports context-whitespace warnings.

## Limits

This is actual Node execution of the original TypeScript service with its original transport fixture, using synthetic data only. Swift, native Expo, Mac, device and external-service acceptance are NOT_RUN. The snapshot fix does not claim a new runtime sandbox or exhaustive behavior under mutation of global JavaScript intrinsics. It preserves the established JSON contract and fixes the two reproduced check/serialization mismatches.
