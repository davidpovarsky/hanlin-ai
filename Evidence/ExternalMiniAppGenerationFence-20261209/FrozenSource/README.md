# External MiniApp callbacks keep their originating load

This isolated two-file source successor binds both production callbacks to the existing load generation and immutable invocation ID. A callback copied by an adapter or native view can no longer enter a later pending load without passing that original identity through the operation/completion path and final original effect/transaction guard.

The branch starts at bf19614c6929aab47ded99d29e50d984379b45d6. All24 audited source blobs match724df/ed143 there. No root worktree, public ref, other owner source, Mac, generator packet or controller was changed.

## Original contracts preserved

Direct perform/complete/return methods retain their signatures and original result behavior. The native direct complete body is byte-identical. Exact encoded-byte retries and conflictingResult remain owned by MiniAppBridgeStore. There is no blanket result-is-nil permission check and no new Task.checkCancellation policy. miniapps.cancel keeps its original no-rotation behavior.

load uses the extracted original begin, same-generation cancellation cleanup and defer/loading-reset functions itself. Its actual callbacks come from makeLoadCallbacks. The captured pair travels through each relevant async hop to the final original write guard. Standalone miniapps.return validates at its own source-open admission. The original finish transaction and its complete post-commit source-return body are byte-identical, so reentry during source opening does not reclassify an already committed winner.

## Validation status

All12 original test method bodies are unchanged. Seven new XCTest methods are authored using those actual production-created closures, the original real MiniAppBridgeStore fixture, and finite synthetic data. They cover pending-load retry, both callback forms, UI cancel/close, exact-byte retry/conflict, miniapps.cancel semantics, and synchronous/awaited source-open reentry. Loops inside methods are not separately reported XCTest cases. All19 methods are NOT_RUN for this source; no Swift compiler, Node surrogate, native host or live engine was invoked.

The product diff check returned0. All13 source edit operations reverse to the original2c76 source exactly; removing only the appended test block restores original836ae. SOURCE-PRESERVATION records11 unchanged original routine bodies and untouched transaction/return/lifetime suffixes. These are source checks, not compilation or behavioral acceptance.

## Review and custody

Proposal peer7b3a reviewed the prior proposal only. This immutable implementation requires its own independent peer/root review before any commit. The compact manifest binds complete original/current files, exact patch, reversible edits, ownership, method ledger, source checks and audit authority. The initial no-checkout empty-index clean-status assertion failed before any source file existed; its raw25019-row status and exact diagnostic remain retained and are identified separately. Initialization was confined to the new empty owned worktree.

The session is one input of the frozen A2UI837 packet. Its new28e760 source intentionally differs from that packet's original2c76 body. The old packet and14 authored cut stay unchanged; this implementation claims no generator or native acceptance for the changed input.
