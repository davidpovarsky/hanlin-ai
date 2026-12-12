# Installed action capability lists — source and actual acceptance

This packet records the extension of the original HanlinScriptStore registration parser and its existing audit/documentation producer. It retains the real installed Expo host fixture as **AUTHORED_NOT_RUN**. It introduces no capability identifier, schema, authorizer, registry, catalog, runtime or storage engine.

## Product behavior

`actions[].capabilities`, when present on a recognized action, takes precedence over the legacy `capability` field. The original capability initializer validates each string. Declaration order, duplicates and an explicit empty array survive registration. Explicit null, a non-array container or a non-string element fails with the existing typed manifest/schema error and indexed path. Invalid string identifiers retain the original identifier error.

When the plural field is absent, the complete legacy singleton/default behavior remains unchanged. This registration metadata does not expand the app's granted permissions. The existing broker and Host remain the source of authorization.

The six authored source paths are preserved exactly from frozen candidate `b9b916126d4104a8d0b41cbeacede7c298dffa5c`: parser, parser tests, audit mapping, audit tests, original installed Expo fixture manifest and original Host acceptance test. Source and independent reviews are in [source](source).

## Actual, separately scoped results

| Original route | Exact result | Evidence |
| --- | --- | --- |
| Swift package baseline `4181d784`, run48936924873 | Build succeeded; 24 methods/50 expanded cases passed; 6 methods/29 cases failed with64 intended issues | [baseline console](swift/baseline/full-console.log) |
| Swift package candidate `ec68159d`, run48936926854 | 30 methods/79 expanded cases passed,0 issues; original22 methods/34 cases preserved | [candidate console](swift/candidate/full-console.log) |
| Original Node prerequisite in each Swift arm | 9 PASS,0 FAIL/SKIP/CANCEL/TODO per arm | [Swift Root acceptance](swift/ROOT_ACCEPTANCE.json) |
| Original manifest-contract audit baseline | 0 PASS/3 FAIL, all at the intended unmapped plural contract | [baseline stdout](audit/baseline/stdout.log) |
| Original manifest-contract audit candidate | 3 PASS/0 FAIL/SKIP/CANCEL, empty stderr | [Node Root acceptance](audit/ROOT_ACCEPTANCE.json) |
| Original Host/docs workflow449313138, run48938887904 on `b9b916` | 357 tests:356 PASS,0 FAIL,1 original SKIP,0 CANCEL/TODO | [Host CI acceptance](host/ROOT_CI_ACCEPTANCE.json) |
| Original documentation checker in that Host run | 14 source blocks and7 JSON blocks across4 projects; no diagnostics; nativeLaunch NOT_RUN | [actual report](host/raw/build/runtime-host-validation/miniapp-documentation-snippets.json) |
| Original packed Host JITless smoke | 11 reported contracts passed in the same original Host run | [actual prepare log](host/raw/build/runtime-host-validation/prepare-host.log) |

These are the original recorded runs, not newly repeated tests. The44 authoring-callback tests are included in the357 Host total. The original over-300-second Node job is the one skipped test.

Swift warnings remain in the unmodified logs. The correct count is27 baseline/28 candidate unique repository warning headers after ANSI removal for counting, with none in the changed parser/test files. The older plain-pattern count of8 inside the original review data is not the complete warning count; its correction is explicit in [ROOT_ACCEPTANCE.json](swift/ROOT_ACCEPTANCE.json). All75 npm warning lines from the Host console are retained.

## Actual artifact and generated-document custody

Original GitHub artifact16601438528 is86,532,037 bytes with SHA256 `d331ec9c9a050e080aca35eb5f9d59ba0e0e171e9c428e622edcedfb893671f4`. The reviewed collector executed once as `job_900e0d1cfcd8`, exited0 in7.09seconds and verified the complete provider digest and all17 ZIP member sizes, CRCs and SHA256s. Fourteen raw metadata bodies totaling178,964 bytes were retained and independently checked again by Root. The physical16 files/7 directories occupy262,144 bytes.

Both known controller/child PID and PG identities were absent in two subsequent observations. The natural terminal, physical result and read-only custody report remain distinct. Physical RESULT precedes the final resource check; the terminal adds the two post-receipt fields and updates allocation by the12,288-byte receipt. [Root metadata acceptance](host/ROOT_METADATA_ACCEPTANCE.json) records the exact differences and all14 member checks.

The earlier `job_e5b78368e2f9` refusal remains a failure before root creation or GET. Its tmpfs shortfall was212,992bytes. The narrow successor applies free-disk admission to the verified primary filesystem where all output/control writes occur; tmpfs is still measured with zero planned output allocation. Primary132/128MiB, total4MiB disk,512MiB sampled RSS and all member/time/cleanup controls remain. [Original refusal](host/prior/REFUSAL_REVIEW.json) and [source peer](host/source/PEER_REVIEW.json) are retained.

The current `source-changes.patch` contains exactly95 hunks across four generated files. Root applied every old/new position, context/removal line and count against the actual frozen preimages, checked the recorded Git prefixes, and reversed all four complete postimages back exactly. All postimages were published and fully read back. [Recovery](docs/ROOT_RECOVERY.json) and [independent peer](docs/PEER_REVIEW.json) preserve these checks.

Generated `sourceCommit` remains the actual producer source `b9b916…`. The inventory still contains104 original inputs; the plural field raises script.json coverage120→121 and total manifest fields422→423. Updated hashes, line anchors and existing LiveActivity type metadata are source-derived. The100-cell surface matrix and its zero executed surface-E2E passes remain unchanged.

The generated104-input lists exclude the later Bridge insert helper and its tests. The separately tested Bridge guard has its own packet, source pin and native evidence. It receives no Host/docs or system-surface acceptance from this packet.

## Preserved limits

The volatile outer ZIP, inner RuntimeHostResources.zip and two large installer-receipt bodies were not retained. Their member bytes were validated during the original read; this packet does not establish nested SDK membership or durable full installed-graph custody. Host source-input, SDK input, SDK manifest and inner archive digests have different meanings and are recorded separately.

The installed native Host test remains **AUTHORED_NOT_RUN**: the original full app route requires the original fixture producer and private SDK dependency resolution. PR61 remains a separate credential integration. Package, Node and documentation results establish neither real Shortcuts/Share/Snippet behavior nor device, standalone SDK runtime, migration, signing, archive, Apple Validation or TestFlight acceptance. No Main merge, dependency-lock change or SDK repin occurs through this evidence intake.
