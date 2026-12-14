# Installed presentation risk prerequisite

This draft preserves an installed action's original `HanlinRiskLevel` through the existing native tool catalog and canonical shadow adapter. Legacy entries retain the exact `isSensitive ? .sensitiveRead : .read` projection through the new optional field's `nil` default.

## Product changes

- `NativeToolCatalogEntry`: trailing optional `declaredRisk` initializer argument and stored metadata.
- `NativeToolCanonicalShadowAdapter`: prefer the explicitly declared risk when present.
- `CanonicalToolAuthorityTests`: one additive test over both legacy defaults and all six existing risk values; same IDs and model schemas, revision changes only for a different effective risk.

The original 11 fixture methods and 68 expectation sites are preserved. The fixture now has 12 methods and 76 expectation sites. Runtime execution is **NOT_RUN**.

## Source and ownership

Base is actual PR90 commit `6bc467df9a86dbaea43845974c25e1402700e9c7`. The branch is isolated; PR90's original ref, workflow `4d7ac696e15def632d82c81a18a543b29861e5a6`, and all existing Evidence entries are preserved. The author packet was frozen against its earlier `075a8eea` basis; Root's additive review verifies the three unchanged preimages and current receiving trees.

`SOURCE.json`, `AUTHOR.json`, and `MECHANICS.json` preserve the author's creation-time statements. `INDEPENDENT-PEER.json` supplies subsequent independent source review. `ROOT-REVIEW.json` supplies current integration review. No historical pending statement has been overwritten to imply later test execution.

## Acceptance and remaining dependency

All three complete forward/reverse source patches, the current source trees, legacy defaults, and additive fixture preservation were independently checked. Compilation, fixture runtime, native UI, actual Shortcuts/Share behavior, signing and release remain **NOT_RUN** for this change.

No new registry, renderer, store, engine or presenter is introduced. `hostManagedMutation` and original native UI/output-schema/credential checks are unchanged. Risk metadata is not evidence of a read-only effect or completed user action. The original installed module/live context/scene binding remains a separate integration dependency owned with Main B. This public prerequisite includes no private B callable source.
