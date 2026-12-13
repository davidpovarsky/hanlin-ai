# Original rich Share graph inputs for the isolated PR68 composition

## Status and scope

This is a source-only five-file proposal on `davidpovarsky/hanlin-ai` commit `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f`, tree `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`. Root explicitly delegated these graph-input hunks. The donor is the existing original rich Share implementation at `48f747530cf03290b1a72fce9a4b0ecbbb940050`; source map `6409ddc06a249b6ed7276c786a3ca46a2a93dbf0` identifies its relationship to the receiving source.

The proposal supplies the package products, targets and MiniApps-only product remapping required by the separate original Share source intake. It does not itself add that source intake, generate a project or package, resolve packages, compile, run tests, or create a Git tree, commit or ref. All five files retain mode `100644`.

## Exact changes

| Existing input | Original additions applied | Final blob |
|---|---|---|
| `Packages/HanlinAppExtensionsSDK/Package.swift` | All five original insertions: optional Share product and target, its test target with the original `SystemFixtures` exclusion, AgentSDK package dependency, and TranslationUI schema-facade dependency | `5d6981e20ffb710ef2610d767dc599dd75552a07` |
| `Packages/HanlinAgentSDK/Package.swift` | Only the original schema-facade product, target and test target | `c4d326dea298a087184c2c636ecbdc7312546171` |
| `Scripts/ProductSplit/extension_inventory.py` | Original optional MiniApps product field, fallback property and Share-only override | `f13116eae553fe5bca6ed98bd12dbf8b6c0588d0` |
| `Scripts/ProductSplit/miniapps_extensions.py` | Original three MiniApps-only package-product and cloned-build-reference remap groups | `09e05621651e6d3fd74e8c3fa83fa0a80836f39f` |
| `Scripts/SDK/update_project.py` | Only the original `HanlinMiniAppShareUI` PRODUCTS entry with ID `AC1FFA1F42462B3BE19E1A6A` | `47db0d76467d53c62b8ba96d6d4decc3f5aeaf03` |

The five inputs grow from 63,579 to 66,241 bytes: 2,662 added bytes across 15 sequential literal groups and ten strict diff hunks. AppExtensions, inventory and MiniApps cloning are byte-identical to their donor files. AgentSDK and the project generator preserve newer current source.

## Preserved current graph behavior

The entire current `HanlinAgentCore` dependency block is unchanged, including its direct `HanlinExactJSONSchema` dependency. The new schema facade is a separate target over the already declared `JSON` and `HanlinExactJSONSchema` vendor modules. Existing external dependency revisions, platform requirements, tools version, Swift language mode and all lockfiles are unchanged.

Only a 61-byte table line changes `update_project.py`. Removing it restores the complete 43,551-byte current file; every original function and call remains exact. In particular, this proposal does not import the donor's unrelated HostContracts, Schema or main-application rewiring. The existing PRODUCTS iteration creates the product reference and the existing call passes that table to the original MiniApps cloning helper.

The original ChavrusaChat Share product remains `HanlinShareExtensionUI`. The optional override applies only while cloning its MiniApps counterpart. Both the clone's `packageProductDependencies` and cloned framework `productRef` are remapped; the ordinary template target is not rewritten. Existing bundle names, extension roles, signing/entitlement declarations and all other extension choices remain exact.

The proposed product ID has no occurrence, case-insensitively, in the fully read current project blob `72382449951b894235b33df3b2c301bdce6b76ee`. The current original call chain supplies the required optional product wiring at source level. No additional project-generator hunk was found necessary for this delegated scope; that is not a generated-project or build result.

## Concrete dependencies and integration limits

The separate original source intake must supply the facade `HanlinSchemaValidation.swift` (`584bb4d763449afdfccbadb2d089fa7a56edbf19`), Translation's existing output-schema caller (`36948ce0ff3658a60f494125b7d1a7869174e56a`), the optional Share target sources, and MiniApps Share wrapper `19fb23d5478b976e4164f947225dfb07943ca324`. The wrapper imports `HanlinMiniAppShareUI`; the original AI Share wrapper is outside this edit.

The new test targets require four original files in `Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/` and the original `HanlinSchemaValidationTests` fixture. Share owns their separate absent-only map and Root owns their intake. Declaring a target does not establish those files' presence in this five-file proposal or give any compilation/test credit. The Schema fixture pointer `bde61912691bb184c729d19fa1ce860cd9a17299` was supplied by Share; its complete path/absence map remains a separately reviewed intake dependency.

The separately reviewed five UI/form/lifecycle files, locale additions, the newly authorized sixth RichDocumentCommit test composition, b41's other three lifecycle/legacy leaves, and the held Main/SQC publisher are not modified here. The b41 three-leaf prerequisite does not add a codec `decode(_:as:limits:)` overload; any such original source dependency must be separately qualified and intaken by Root.

Root must compose all qualified source prerequisites and use the original manifest/project producers for a coherent generated graph. The current generated root Package.swift and project.pbxproj are unmodified. Package resolution, resource compilation, generation/check, compilation and tests are all NOT_RUN for this proposal. Existing source and historical evidence do not constitute current integrated acceptance.

## Mechanical evidence

The complete inverse records every sequential preimage, replacement and intermediate Git/SHA identity. Whole forward and reverse application succeeds for all five files. The strict patch also applies and reverses exactly. Seven complete scoped directory hashes independently reconstruct the receiving paths and all five current modes/preimages. Published bodies are fully fetched back and checked for exact byte/Git/SHA identity.

This packet is ready for independent source review and Root's later integration. It grants no host, native, generator, test, commit or ref operation.
