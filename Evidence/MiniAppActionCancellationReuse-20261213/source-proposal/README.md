# Existing MiniApp cancellation correction: isolated proposal

This proposal reuses the already-published Plugin07 correction from commit `d195c3d0f5647fa9a65023060612edc3520caf31`. It copies the complete existing actor postimage `0a6f4e3253de96b8071c73607679edba71d96cd0` into one product path. It introduces no new cancellation implementation.

## Exact receiving base

- Repository: `davidpovarsky/hanlin-ai`
- Base: PR68 head `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f`
- Base tree: `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`
- Sole parent: `59f98710355a5c1cb395f5f1c7cdb0c2be6e97bd`
- Proposed branch: `proposal/miniapp-action-cancellation-reuse-20261213-3be487f3`

The exact path is `Packages/HanlinPlatform/Sources/HanlinMiniAppCore/HanlinMiniAppActionChannel.swift`. Its PR68 leaf is mode `100644`, blob `a2aa64e90c91ec70aa16a520f446400c81f56838`, 5,359 bytes. That complete body equals the original correction's parent file. The original three-hunk delta (8 additions, 4 deletions; 207 net bytes) reproduces the published 5,566-byte afterimage and reverses exactly.

The complete changed tree frontier is supplied in the external intake plan. All entries outside its explicitly changed child links remain the original Git objects, including PR68's existing Share proposal. This record does not repeat the repository's complete recursive tree.

## Behavior and scope

Each admitted request has a private `admissionID`. Its queued cancellation removes pending work only when both the public request UUID and the private admission ID match. Public request IDs, JSON, duplicate-pending-ID rejection and the original `complete(id:result:)`, `register`, `close`, delivery and reader-cancellation behavior are preserved.

The separate late-completion-after-public-ID-reuse contract is still open. No completion API redesign, tombstone store, second runtime or timing harness is included.

## Evidence and authority

- `CORE-CAPSULE.json`: the exact supplied Core capsule `0fc985c783afc3e0e746f18af08df435cef8b5f6`.
- `SOURCE-REUSE-HANDOFF.json`: the exact source-only reuse receipt `5ec27943c59432c9f8b78143b9b49cc459b3c988`.
- `MANIFEST.json`: the four non-self paths plus this manifest's explicit self-location; the external plan binds the final five-path overlay.

The original Git publisher and task publication account are known. A distinct original agent author remains unqualified; no agent attribution is added here. Core9c19 is the current courier as attributed by Root. Main/SQC owns actual adoption. SDK0a and Main6508 remain held.

Compilation, tests and runtime are NOT_RUN for this proposal. Original source review and pure data/hash checks do not establish current native behavior. No source authoring beyond reuse, host operation, tree creation, commit, branch/ref mutation or PR action occurred in this preparation lane.

Original publication: https://github.com/davidpovarsky/hanlin-ai/commit/d195c3d0f5647fa9a65023060612edc3520caf31

Plugin07 task: https://app.asana.com/1/1219597879016953/project/1219603102275846/task/1221194198451523
