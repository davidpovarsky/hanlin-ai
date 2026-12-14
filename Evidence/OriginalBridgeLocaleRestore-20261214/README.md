# Original Bridge catalog locale restoration

This source milestone restores the existing catalog locale behavior and its final original fixture to the current integration branch. It is **source integration only**. Current compilation, tests and Apple system acceptance remain **NOT_RUN**.

## Receiving source and reason

Receiving commit: `14f3ae6752ffd4b6ac4ed1dedeb88b0d1e0e249a`; root tree: `e4863c0847f0019fabdbbd918c8b3358b847b520`; owned draft [PR 90](https://github.com/davidpovarsky/hanlin-ai/pull/90).

[Bridge02](https://app.asana.com/0/0/1220820444062560) story `1221391176341054` records the original requirement. HanlinPlatformContracts validates canonical hyphen-separated localization keys. HanlinExternalMiniAppCatalog copies those maps unchanged into the Bridge catalog, and the original Picker uses its title/subtitle resolution methods. Foundation identifiers can contain underscores, so the omitted alias lookup can bypass an available specific translation.

The original product was published in `5236b1ef064398a7b1eb1ae6619c199f71cb9998`. The final fixture corrects only an invalid assumption about Foundation preserving every supplied identifier spelling. No new resolver, catalog, engine or test design is introduced.

## Exact source changes

| File | Before | Restored original |
| --- | --- | --- |
| Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppContracts.swift | `b9ecd557d14a1248faa1be84d2fe0ac842c1b972` / 9,297 B | `3012590cafa556107fe7ad830e39043b323d14cc` / 9,475 B |
| Packages/HanlinMiniAppsBridge/Tests/HanlinMiniAppsBridgeTests/MiniAppCatalogLocaleIdentifierTests.swift | Absent | `e8808ca06e6da94fb8608edc32f38f2e8c5eebf7` / 2,718 B |

The two original product lines add 178 bytes. Lookup order remains exact original identifier, canonical underscore-to-hyphen alias, then the existing language/default fallback. The final fixture has two methods: three parameter cases and one exact-key-precedence case. Initial fixture `c890748e1c4d77f551eabe6dabeda6659851bbc6` is not restored.

The newly integrated insert guard `8cfb0376`, exact-payload tests `1dc45110`, existing Bridge tests, manifest, store, Picker, consumer integration, Expo source and all prior evidence are unchanged. Net source addition is 2,896 bytes across two paths. SwiftPM discovers the restored test in the existing target; there is no project or target mutation.

## Verification and limits

Root read the complete product and final fixture, checked the current producer/Picker data flow, replayed both strict patch hunks and all three inverse groups, and independently rehashed all fourteen before/after tree bodies and seven actual receiving directories. Only the two named source leaves change. The source-only computed tree `65579a36043d4e0952d4806039075f952a6b282d` excludes this new evidence directory and is not represented as the final published root.

Historical corrected baseline [48931041235](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931041235), head `9ffa1ff7f8378c897d0d243e91a9004ec4121148`, compiled and reported four intended title/subtitle issues. Historical candidate [48931043256](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931043256), head `454832f1b8bab96d47abae82519f784a397955c2`, compiled and passed both methods, including three parameter cases and one precedence case. Both had nine Node passes.

Those results remain tied to their original cohorts. Six raw artifact-member roles, five unique bodies totaling 8,681 logical bytes, were rehashed with CRC from the retained published carrier. No archive was downloaded again. The first fixture runs remain failures. The current combined branch receives no inherited test PASS.

Current full Bridge, app, Share Extension, Snippet, Shortcuts result chaining, physical devices, signing and TestFlight acceptance remain NOT_RUN. The earlier consumer's eight product passes and its retained resource FAILURE remain separate and unchanged.

## Ownership and evidence

Main's exact current reply `msg-1a526a4f3c9f4b5995f997fcf1eb5230` reports no current writer or positively authenticated adopted successor for these literal changes; historical adoption remains UNKNOWN. Core's exact query `msg-549de0f9e4d44119a8cd004fa0511273` was pending at this immutable snapshot. Root performs only the reversible original restoration in its owned draft under the user's explicit integration instruction. No Main adoption, native allocation or release ownership is implied.

SOURCE.json and AUTHOR.json contain the original-source and final-membership joins. ROOT-REVIEW.json contains independent review and actual-tree evidence. HISTORICAL-ROOT.json and HISTORICAL-MEMBERS.json retain the original acceptance and raw log bodies. COORDINATION.json preserves exact current messages. MEMBERSHIP.json enumerates every evidence payload without claiming its own recursive identity.
