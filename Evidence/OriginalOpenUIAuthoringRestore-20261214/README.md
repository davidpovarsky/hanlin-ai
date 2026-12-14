# Original OpenUI Share authoring restoration

## Result and scope

This private source proposal restores the original released OpenUI authoring declarations and their existing tests on Hanlin commit 5e6da3ad90df228e6c244751dab5b1aa118ed9a8, root ed155a459fd6020da8d947a929fbcefba9bdb79c. It changes six existing files. No branch, commit, ref, host, generator, compiler, test, SDK stage, or native operation was performed.

The current original OpenUI metadata decoder and native Share adapter already consume this declaration. The current authoring package instead has the earlier widget-only declaration and version 1.0.0. W4 task 1221078484607767 records the original six-file release in its “SHORTCUTS AUTHORING INTEGRATION 2026-12-07 22:08 UTC” section. Genuine donor snapshot 916819b78b7db0754f0ec0e056ef19da2b28154c, root 41baca3165e223c07f46ab5c56e1c9a53afd74a3, contains the original release and evidence.

The public NativePresentationDefinition remains an interface. Its original widget properties remain; an optional widget discriminator is restored. A separate OpenUIPresentationDefinition and NativePresentationDeclaration union extend the existing installed entrypoint map. This does not apply the withdrawn PR62 interface-to-union proposal.

## Exact six-file change

| Path | Current Git blob | Proposed Git blob | Scope |
| --- | --- | --- | --- |
| Scripts/MiniApps/native-presentations.d.ts | 53c7cd5e650d7e740b2194939cc6b0e4e4b7722d | 93fb15d06c84b39fbd73a98a46863b2c12dd939d | Original full declaration body; four groups, +1,425 B |
| Scripts/MiniApps/system-surfaces/package.json | c7e2e9dc618c4af08a12249014f56a573705c944 | 64c14597d886bc9fc85bbe64e71c3aa4fa54b77b | Original 1.1.0 version and description, +26 B |
| Scripts/MiniApps/stage-sdk.mjs | 98882a8ce4fe6e5eb2208897e0c1f962826da2be | 62e40bcb96aef78dfefe710d9d22f1a0330e3df4 | Nine original OpenUI fingerprint inputs, +847 B |
| Scripts/MiniApps/Tests/scriptwidget-services.test.mjs | 8a68e916d47de9bc6fa70b1fbd6333a0a6ebf667 | cfd1b74d05567b0c024c05404b939aade351f62d | Three original tests appended; all current 16 retained, +3,886 B |
| docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md | 74734dfa6a8dbeadab46d2f309c8cbe941649633 | 76593b5c5581706a9332093a7f8931dae4ba201a | Original OpenUI section appended, +3,937 B |
| Scripts/MiniApps/scriptwidget/native-api.json | 52b81c937660fcfd6903dafdb3c05c5f9b933f8d | bf4cc26bf812f04877f270441e035fb357918d21 | Only the native-presentations.d.ts SHA256 source row |

The current generator is unchanged at 346cd08b01ee0476514b442aadd1fd2f0d3da103. It reads the declaration through its existing source-hash recorder and uses only the unchanged NativePresentationKind declaration to project service types. The provenance postimage retains the current 43 globals, 25 objects, 125 methods, 46 source rows, bindings, catalog provenance, and all other JSON fields. The current original-api.d.ts (2695b252f65fd7f78eeb8cd180898c5b3121c0c3) and service-shapes.mjs stay exact. The one hash update is a source-derived expected output; actual generator freshness has not been run.

The complete current 27,819-byte fixture is preserved as a prefix. Three exact original OpenUI cases follow it, producing 19 top-level tests. The original strict compiler helper, current 16 methods, inventory counts, newer undefined/optional-result tests, and runtime 1.10 checks remain intact. The documentation restores only its original OpenUI section and the exact 158-byte JSON example. The donor’s unrelated Parameters JSON admission paragraph is excluded.

## Source compatibility

All nine fingerprint inputs were fetched at the current receiving commit and at the donor. The metadata decoder e3ed79b8794c1de9e2e9b299f04d9a1181327bd5 and JSON projection e4cd4eb0e9366f52363233d2a6fe705673e37c6f are exact. Current preparation still requires appIntent for OpenUI and preserves program bytes; the Share adapter still resolves the exact original profile, limits this surface to Share, and retains invocation-specific state and acknowledgment.

The seven other dependency bodies have evolved since the donor. Their current schema validation, stale-callback checks, form-rule validation, and explicit motion catalog additions are retained. No runtime, renderer, profile registry, store, native capability, or generator algorithm is copied from the donor. The fingerprint records the actual current dependency bodies.

## Mechanical evidence

The complete six-body inverses contain 10 groups and the strict patches contain eight hunks, +162/−4 lines. All UTF-8 forward/reverse whole-body joins pass; 189,463 bytes outside the groups are unchanged. Eight actual directory vectors reconstruct the current root and a computed-only prospective root a879037d517d3d20fa3cc1afb682ee838ce92085. Every unrelated root member, current Packages subtree, and existing Evidence member is preserved. No computed tree or commit was created.

- Mechanics: 5c6ef7daa7f453f26d3aff32871cf1a956b7bae4
- Strict patch container: 40f43d714ce1ab6f25da0c853e13c9702ebb4324

## Historical and current validation

Original EXECUTION e4cfa98884e15eb303e44fd3571b6de55bd7efc8 and SOURCE-REVIEW c46bd21da7f9a52520633bab40f135f5162daece bind the December 7 donor acceptance. The complete targeted stdout c08cbb251b27a5f21151536c24f17c4da13d58a5 records four passed tests, zero failures and zero skips: the original three OpenUI tests plus the then-current generated inventory test. Generation and freshness had zero return codes; their old inventory was 41/24/118. Those outcomes do not apply to the current six-file proposal.

The original route uses node Scripts/MiniApps/generate-scriptwidget-service-types.mjs, its --check mode, and node --test --test-name-pattern "OpenUI|generated API inventory" Scripts/MiniApps/Tests/scriptwidget-services.test.mjs with HANLIN_AUTHORING_TYPESCRIPT pointing to the genuine original compiler. The historical compiler was TypeScript 6.0.3, SHA256 569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39. Fresh tool identity, inputs, resource admission and execution capture remain Root’s separate work. No historical finite caller bounds or current tool availability are inferred from the old duration fields.

Current syntax, generation, freshness, TypeScript, full 19-test fixture, staged SDK distribution, native metadata execution, editable native UI and real Share/Shortcuts behavior are NOT_RUN by this proposal. Native window and current product acceptance remain separate.

## Ownership

Root owns integration and independent source review. The two local peer lanes report no active, pending, unpublished, equivalent, or held adopted overlap in these exact six hunks. Root sent precise Main query msg-74748ceab5f44de5bb60f4168eb6f764 and Core query msg-f39faf1343d94df583b588ab81f3a990 at 10:26:55 UTC. Their replies were pending when this source snapshot was sealed. The source-stage and Expo controls are separate owner scopes.
