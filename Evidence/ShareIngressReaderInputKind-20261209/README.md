# Share classifier second-open input-kind correction

This source-only cut adds O_NONBLOCK to the existing Darwin.open in HanlinSharedMiniAppIngress.readOwnedFile. The public fromCommittedBatch classifier first asks the original Inbox to verify an owned file, then opens a separate descriptor to check the exact bytes it will classify. The second descriptor already has its own regular-file, link-count, size, limit, cancellation and hash checks. Its open now uses the same nonblocking flag pattern as the original Inbox reader.

Only Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinSharedMiniAppIngress.swift changes. The exact production delta is:

    O_RDONLY | O_NOFOLLOW | O_CLOEXEC
    O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK

Removing the final operand restores all 6,477 original file bytes. There is no public API, dependency, parser, storage layer, queue, catalog or controller change. Descriptor close/defer, fstat regular-file/nlink checks, exact recorded size, bounded reads, Task.checkCancellation and final byte/hash verification remain unchanged. Batch identity, marked-request classification, ordinary Share handling and delayed execution-store initialization are also unchanged.

## Source ownership and input custody

The isolated branch hanlin/share-ingress-reader-input-kind-20261209-3be487f3 starts at exact published2b9beac4be47617b669bf09dc64eeb73db0f9a75. Root authorized this one-file edit after the original fromCommittedBatch readset was frozen. The original inbox ownership message is msg-9a6d3a51b2c246c3b0a42482ff3b6ef3. P's Presentation/Studio metadata work and Source's standalone SDK labels do not overlap.

Before editing, A2UI-INPUT-INTERSECTION.json independently compared this path with the pinned837-file generator manifest db1a7ef0 and the14 authored paths bound by manifest4aa3bd0d and SOURCE-FILES818268e6. Both intersections are empty. This body-only flag change adds no path/import/target/resource or package declaration. The existing packet/controller bytes and their original snapshot/overlay provenance remain unchanged; this comparison does not qualify native behavior of this newer source.

The separately published artifact reader1491, delivered-ID5873, current root worktrees and consumed native fixtures remain immutable.

## Existing tests and execution boundary

The original HanlinSharedMiniAppIngressTests.swift is retained byte-exact at15,181 bytes /76fb107f. Its13 methods cover exact retained request selection, ordinary data preservation, malformed and oversized request rejection, integrity failure, immutable batch identity, companion attachments and ambiguous/malformed companions. No test assertion, fixture or helper is edited and no new test or alternate harness is added.

Baseline and candidate Swift/Darwin tests are NOT_RUN. No live special-file, swap, blocking or extension experiment was performed. The finding is source order before the existing descriptor type check. It is not a reproduced Darwin failure, a timing oracle or a whole-operation I/O deadline.

## Evidence

PRODUCT.patch is the exact one-path Git diff. REVERSAL.json binds the full original/candidate bytes, original test identity and product diff-check0. SOURCE-SCOPE.json records the accepted edit boundary and preceding readset; TEST-STATUS.json lists the unchanged method names and explicit execution limits. The final manifest binds this source cut. Root owns review, integration and any later Apple acceptance.
