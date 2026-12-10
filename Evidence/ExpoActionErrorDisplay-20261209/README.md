# Expo action handler error display — frozen source01

The original service could leave the handler-failure path while formatting a rejected value. The exact existing catch now guards its display conversion and always builds the original failed response with an actual string. Ordinary Error.message and string values, including empty text, keep their exact formatting. Unreadable conversion or a non-string Error.message uses `Action failed.`.

## Source and ownership

Base `2b9beac4be47617b669bf09dc64eeb73db0f9a75`; isolated branch `hanlin/expo-action-error-display-20261209-3be487f3`. Only `Packages/HanlinExpoUI/src/miniapp-actions.ts` and its original `tests/miniapp-actions.test.mjs` change. Root authorized the scope after reading the exact read-only audit; original inbox ownership is recorded in OWNERSHIP.json. Source and P report no overlap. This freeze precedes peer review and any local commit. Root owns integration; the earlier Share3b9 and Artifact1491 are unchanged.

One exact source replacement reverses to all 4,893 original bytes. All 17,366 original test bytes remain an exact prefix. The original JSON snapshot, handler dispatch, captured invocationID/deliveryID, sequential completion/ACK, cancellation disposition, transport and malformed-ACK failures remain unchanged. `actions.complete` is still outside the handler catch. No public helper, dependency, serializer, runtime, queue or native channel change.

## Actual original Node evidence

The same four new methods and the same test-file SHA were used against original and candidate source. Both use the retained `/usr/local/bin/node --test` one-file runner and original 15-second external cap, Node v24.22.0; no dependencies were installed.

- Baseline selected only the four new methods: **3 FAIL, 1 PASS**, exit 1, 0.366 seconds, no timeout. Raw failures preserve the TypeError before completion, the throwing message getter before completion, and the non-string error field. The ordinary-formatting aggregate already passed.
- Candidate ran the complete directly affected original file once: **37 PASS = 21 top-level methods + 16 original nested outcomes**, exit 0, 0.373 seconds, no failed/cancelled/skipped/todo cases or timeout. The original 33 outcomes and all four new methods ran in that one invocation.
- The final ordinary-formatting method iterates over four finite values but is one reported method. The new continuation case uses the original first/second delivery and ACK fixtures; it is not an implementation of the Swift channel.

Exact method names, commands, source hashes and counts are in TEST-LEDGER.json and the two RESULT.json files. Baseline stdout/stderr are retained unchanged. Raw diagnostic whitespace is evidence, not a product-source formatting defect.

## Limits

This proves the portable original JavaScript service contract with synthetic local data. Swift, Expo native adapter execution, mounted Share/WK UI, actual Shortcuts forwarding/next-action consumption and physical-device acceptance are **NOT_RUN**. No claim is made about non-terminating user accessors, arbitrary code execution deadlines, native success/failure receipts or a live extension hang. The patch does not catch completion transport/authorization/native-identity errors; their existing tests remain part of the passing original file.

## Evidence

PRODUCT.patch and REVERSAL.json bind the exact two-file delta. SOURCE-BOUNDARIES.json binds original exports, snapshot/dispatch prefix and ACK suffix. READSET-REFERENCE.json points to the immutable original task/source/formatter audit. The source manifest is intentionally frozen before peer; a later peer receipt must be bound separately without rewriting this packet.
