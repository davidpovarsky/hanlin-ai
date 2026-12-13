# Publisher fixture: preserve compiled exposures

Status: SOURCE_ONLY. Original Apple compilation, fixture execution, private-host admission and native acceptance remain NOT_RUN.

## Source and finding

The sole proposed path is `AI_HLYTests/HanlinScriptingPlatformCompositionTests.swift`. Current PR71 commit `be0944851401f384e55a40c723e222f8d82dd298` contains original `e5ede47880e38693fa628ad345c7a4a63e22b513`. Corrected source `e1df85c55848565d896a3ecb55639cf73a6f172f` is 62,380 bytes. Production publisher `6a461028a26706e67961a235f4c4cc7678762e39` remains exact.

Independent finding `94f56acb0d1a012a289617a8c4ff039d0facc0e3` established a source-contract contradiction in unexecuted first candidate `d74ce929e24674d9789a8b652cde3e15a70248f2`: the original publisher always appends the registered Swift Parity intent and can also publish its widgets. A private UnitExtensions store does not remove these exposures. No native failure was reproduced.

## Corrected oracles

The fixture requires an empty installed catalog, calls the original refreshExtensionSnapshot once, and reads the committed snapshot. It requires the real ReadSwiftParityState record with its compiled package, generation, entrypoint, variant, app ID and absent handler/presentation fields. No expected record or artifact reference is written.

The package is genuinely imported, prepared and atomically installed. Exactly two records are selected by the real returned installedPackageID. Their original exact entrypoint, packageID, generation, variant, action, appID, handler, native/rich descriptors, canonical output schemas, artifact bytes/refs/hashes, manifest rows and diagnostics remain checked.

Each phase preserves unrelated intent records, widget instances, translation records and native-presentation records as exact Hashable arrays. Unrelated widgets retain exact count, unique identity/family matches, displayName, actionIdentity, relevance, engine, payload, root and deepLink. Original publication refreshes validUntil and snapshot generatedAt, so those timestamps are excluded from stability equality. Actual baseline widgets are preserved; successful widget rendering is not established by this fixture.

Original disable/re-enable requires this package's records to disappear/reappear while preserving unrelated exposures. The original AtomicStore policy update and session restore still require the new generation and the native-presentation branch with the same genuine artifacts and schemas.

## Mechanical preservation

All 43,265 original bytes, 23 original test names/order, 177 original #expect sites and 32 original #require sites remain exact. The final new method has 72 #expect and 22 #require sites. These are source counts, not execution results.

Original-to-final proof: three insertions, three strict hunks, +278/0 lines. First-candidate refinement: five groups, three strict hunks, +57/-7 lines and +3,562 bytes. Complete forwards and inverses pass. Existing archive helper and added imports remain exact. Seventeen complete directory bodies qualify current receiving/source identities; one-file root 24d167011f5079442cd207f996ca779367ec35de is computed only.

The readset contains 48 current paths / 1,509,948 bytes plus one candidate overlay, totaling 1,529,063 candidate bytes. Forty-three previous complete reads are reused through unchanged app/package/test roots and the CI subtree. Five new compiled-route bodies are fully read and current path/mode joined. This is not the complete original application build closure.

## Genuine host boundary

Original method selection remains AI_HLYTests/HanlinScriptingPlatformCompositionTests/installedAppIntentPresentationsPublishExactArtifactsAndSchemas with the existing four-minute Swift Testing trait. The actual discovered Xcode identifier, products, command, external limits, simulator, containers/accounts and results remain null.

The additional baseline refresh has real original effects. The compiled adapter calls HanlinMiniAppDataStore.applicationSupportRoot, whose constructor and read-path container preparation can create directories and read parity.json. These operations do not follow rootOverride/UnitExtensions. Future execution requires an exclusively owned private original app host, stable compiled registry/state, and qualified Expo/default-AppGroup/compiled-data/Live-Activity/startup/account effects. No default user store was queried here.

The current Analyzer assigns prepared-foreground-action-v1 to AppIntent entries. The later typed policy update covers the publisher's separate native-presentation branch with genuine artifacts; it does not claim Analyzer/Import Preview emits that policy. The tiny Expo source is not an executed foreground app; OpenUI envelope/descriptor checks do not prove rendering or an actual returned user value.

Root relayed Main Root/A/B/C NO_OVERLAP from messages ce5fd445 and b8233c5b. This is only a writer-scope join. SQC review/adoption and Main semantic/native adoption remain unproved. P is sole successor reviewer; final review remains pending in this author snapshot. No production, registry, tree, branch/ref, host, compiler, simulator or test action occurred. Attach any later peer or execution receipt separately.
