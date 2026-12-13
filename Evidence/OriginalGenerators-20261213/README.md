# Actual original generators — 2026-12-13

## Result

This evidence records actual generation of the root Swift package, its input provenance, the Xcode project and the OpenUI bridge resource for PR71. The five generated files come from the original repository producers. The complete original command receipts, logs, bounded controllers, materialization records, independent output reviews and process returns are preserved here unchanged.

Receiving source: `0c7e2eaef37f6e3e675a5fc0a8ae063812433885`, tree `1204ff24d1e8c0cb53932a64358f2c466e92b22b`. The earlier 159-key App Intents projection remains unchanged.

| Original command | Actual outcome |
| --- | --- |
| Swift 6.3.3 --version | Exit 0 |
| python3 -B Scripts/SDK/generate_manifest.py | Exit 0; 16.414 s |
| python3 -B Scripts/SDK/generate_manifest.py --check | Exit 0; 5.680 s |
| npm ci --no-audit --no-fund | Exit 0; actual package scripts and installed distribution separately qualified |
| node build.mjs | Exit 0 |
| npm test | 25 passed, 0 failed/cancelled/skipped/todo |
| node --test bridge.test.mjs native-preview.test.mjs | 26 passed, 0 failed/cancelled/skipped/todo |
| python3 -B Scripts/SDK/update_project.py | Exit 0; 5.814 s |
| python3 -B Scripts/SDK/update_project.py --check | Exit 0; 2.362 s |

The two JavaScript test commands account for **51 executions of 43 distinct names**, with eight overlapping tests. Their actual reporter is Node's spec reporter. This is separate from all historical SDK RC counts. The original creation-time status in BUILD_TESTS.json is preserved; ACTUAL_PEER.json records the subsequent complete-log review.

## Five generated outputs

| Path | Original Git object | Actual generated Git object |
| --- | --- | --- |
| `Package.swift` | `d1ef4fa493225e50202b9cc230ecda236214d6c8` | `6db48c23d6799f833f97e76697d43a293d283052` |
| `docs/agent-sdk/unified-package-manifest.json` | `c7e0bb4822134794b7293303379d867eb776a29a` | `95e8ce9e64906b1ca021c792e4febdf0afe46cc3` |
| `AI_HLY.xcodeproj/project.pbxproj` | `72382449951b894235b33df3b2c301bdce6b76ee` | `f8b85a27b995bd8aebd2560f95725a25cd4195bc` |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/bridge.js` | `0914c6797649f2cac47813fdc0234a9b7c685885` | `46c49bf121c9421ac1d4bf472368c3523d68c1a0` |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/catalog-manifest.json` | `cff1413f0fe3ce68bd885911599cf5e9b6db9872` | `1261bf4f0e7997b6acb90c02d05b58671807d137` |

### Swift package

The exact seven-group inverse restores the complete original Package.swift. Two products and four targets are added for the existing HanlinSchemaValidation and HanlinMiniAppShareUI sources and tests. The only changed old target is HanlinTranslationUI, which gains the existing SchemaValidation dependency. All 58 prior products and 128 prior targets retain their order; 127 old target bodies are exact. The SystemFixtures exclusion is retained.

The resulting root package has 60 products and 132 targets. The 28 dependency declarations, 44 lock entries and existing AI_Hanlin source/resource/settings body remain unchanged. Input provenance retains 24 of 27 input digests and corrects the three changed original package manifests.

The actual 836-file producer view preserved all 834 non-output physical identities. Generation and check used the authorized, existing Maya Swift 6.3.3 toolchain read-only; no new toolchain was installed.

### OpenUI

The original build changed only bridge.js and the corresponding catalog hash among the 16 resources. The other 14 resource bodies are exact, all 16 source identities are preserved, and the complete 32-file post-build view is unchanged throughout both test commands. The catalog differs by precisely one 64-byte hash substitution at UTF-8 offset 9754.

The original npm install is included, together with package script logs and the installed esbuild distribution qualification. A warning in npm's log did not substitute for actual script evidence: both original postinstall executions and their zero exits were separately joined. No reinstall, replacement compiler or approval command was used.

### Xcode project

The generated project adds the HanlinMiniAppShareUI product and changes the two MiniApps Share product references. Ordinary ChavrusaChatShare retains its original ordered ScriptStore, ShareExtensionUI and ExtensionContracts products.

All 18 native target identifiers/names are retained. The other 17 target bodies, 38 build configurations, 19 configuration lists and original source/resource/link/embedding phases are exact. One existing HanlinConversationLifetime source is added to the original source-ownership exception list; all 862 old entries remain. The original producer normalizes the ordering of three existing ScriptingPlatform entries. The five exact inverse groups restore the entire previous project.

SchemaValidation is supplied by the generated Swift package. The original updater does not create a separate direct Xcode SchemaValidation product object.

## Evidence and limits

- Manifest/ contains the complete 836-file materialization and generation/check receipts, original effect/environment qualification, whole-output comparison and independent review.
- OpenUI/ contains the original 32-file view, npm installation and distribution records, build/test receipts, complete logs, expected test-name map and independent review.
- Project/ contains the original 851-file view, its 15-file addition, generation/check receipts, complete project inverse/patch and independent review.
- ROOT-INTEGRATION.json records the exact intended Git changes and Root's prepublication checks.

All three actual runtime families have separate independent returns with known PID/birth, group and namespace observations and free locks. Only their own future allowances were returned. Retained files were not deleted, and foreign host capacity was not inferred. RSS figures are sampled descendants, not kernel quotas, and exclude the outer controller.

These bounded producer views are **not full repository checkouts or Git-index audits**. Their original producer input closures are explicitly identified. The six wrapper/plist/entitlement files outside the 851-file project view have their committed source/configuration identities qualified; no new physical staging or compiled acceptance is inferred for them.

The original ten system-extension validator tests remain **NOT_RUN** pending the separately scoped validator integration. Native builds, native UI tests, actual Shortcuts Share/Snippet execution, device acceptance, signing and TestFlight for this composed candidate are **NOT_RUN**. Main/SQC adoption is separate. No test was removed or weakened.

The standalone iTorahShortcutsKit repository and its existing Bridge contract are unaffected by this Hanlin generated-output commit.
