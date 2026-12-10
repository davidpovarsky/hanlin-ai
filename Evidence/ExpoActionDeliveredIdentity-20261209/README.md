# Expo action completion keeps the original delivered identity

This source cut changes only the original TypeScript service and its original Node test file. Base: `82b6bdcf6409d5d0fe02392e15fc3fe54c810959`; isolated branch: `hanlin/expo-action-delivered-id-20261209-3be487f3`. Root owns integration and all native decisions.

## Requirement and observed source gap

INT-02 requires invocation-specific result identity, canonical routing, explicit failures and cancellation. The existing first Node method explicitly requires the same invocation id in the completion reply. The service already captured `deliveryID` before calling the public handler, but re-read `request.id` from the same mutable handler object for successful and failed replies and for the later completion-ACK comparison.

The three new ordinary synthetic regressions were run against the unchanged source. All three failed naturally: success and error replies used the handler-local replacement id, and a genuine original ACK was rejected when the retained request object changed after the handler returned. This was an actual original TypeScript service/transport-fixture result. It is not a Swift channel, Expo application, production or foreign-invocation observation.

## Minimal source change

Capture `invocationID` next to the existing `deliveryID` before the handler receives the object, and use that value at the two reply constructions and existing ACK identity comparison. Four literal reversal operations restore the entire original source byte-for-byte.

The public invocation object remains mutable. No object freezing, copying, public API/type/schema or new validation engine is introduced. The existing JSON snapshot walk, handler error conversion, sequential handler/ACK ordering, legacy no-token behavior, cancellation disposition and strict ACK validation stay intact. Native UUID parsing, token ownership, unknown/duplicate rejection and channel close behavior are unchanged. Transport and authorization failures still leave the handler catch and reject the service.

## Original tests and actual outcomes

All 13,954 original test bytes are preserved as an exact prefix: 14 top-level methods and 16 original nested outcomes. Three methods are appended:

1. `handler-side identity mutation preserves the delivered id in a successful reply`
2. `handler-side identity mutation preserves the delivered id in a failed reply`
3. `completion ACK uses the delivered id after handler return and then services the next request`

The first two use the unchanged `oneRequest` helper. The third uses the existing service's synthetic transport boundary, holds its completion ACK, mutates the same request object after handler return, then verifies the exact original ACK and next request. It does not implement or substitute for the Swift channel.

Baseline: the three selected new methods reported 3 FAIL, 0 PASS; no timeout. The same exact test bytes were retained.

Candidate: one execution of the complete directly affected original file using `/usr/local/bin/node --test Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs`, Node v24.22.0, reported 33 PASS, 0 FAIL/cancel/skip/todo. Those 33 outcomes are 17 top-level methods plus 16 original nested outcomes. This includes the unchanged cancellation, malformed/wrong ACK, native-error/transport propagation and JSON snapshot regressions.

Both raw stdout/stderr and exact source/test hashes are retained. Product-only `git diff --check` returned 0. No full publication whitespace result is claimed here; raw patch context must remain unmodified if later evidence-level warnings occur.

## Limits and ownership

Swift channel, Swift adapter, Expo native, simulator/device and end-to-end acceptance remain **NOT_RUN**. The Node transport fixture is the original directly affected portable contract test, not a native harness. There was no external service, real foreign invocation, capacity reservation, package installation or Mac action.

`REQUIREMENTS.json`, `SCOPE.json` and `READSET-REFERENCE.json` bind the original task and read-only evidence. The full original coordination inbox stays in the readset directory and is excluded from Git publication. `OWNERSHIP.json` preserves the original announced two-file scope. Prior Inbox0e0c, JSON snapshot4b59, cancellation and Form evidence remain unchanged.

One local packet-authoring call was rejected by the orchestration parser before any remote tool call, due to unescaped Markdown backticks inside its JavaScript template literal. The frozen product/tests and actual test receipts were not changed or rerun; the separate diagnostic preserves that authoring failure.
