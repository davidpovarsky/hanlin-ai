# Original ScriptWidget SDK audit and staging acceptance

## Result and source

All eleven original commands passed at source commit `2aae6add681965db0d03fed5c6da608e669ffa13`, after the reviewed API1.10 generator refresh and source-prevalidation fix. The real execution occurred on 2026-12-11 from 09:02:19 to 09:03:37 UTC under SentinelX job `job_c48ccaaa8bd6`.

The commit that records this evidence adopts the four actual generated audit/reachability documents. It does not regenerate or modify their bytes. It adds no runtime, source lock, workflow, native source, or release change.

## Original commands and evidence

| Scope | Actual outcome |
| --- | --- |
| Original `Scripts/Expo/prepare-types.mjs --check` | Natural exit 0, original sync and verification retained |
| Original SDK audit `--write` and `--check` | 104 sources and 223 local public exports |
| Original reachability generation and check | 100 unique canonical cells |
| Original `stage-sdk.mjs --engines=scriptwidget` | 198 payload files; original engine and catalog |
| Original public CLI SDK discovery | Natural exit 0, exact original enriched engine contract |
| Four original public resource reads | Native API JSON, original API declarations, widget manifest declarations and schema exactly match staged file bytes |

Every command ended naturally with exit 0 and no resource stop. The execution receipt records actual PIDs, resource observations, original arguments, timestamps and process group absence. Raw stdout/stderr and samples are retained alongside `SdkAuditStage02/RESULT.json`.

There are 466 distinct source inputs. Their original Node `JSON.stringify(sourceInputs)` digest is `28e866d5ad5cfc530941ba755dc01fec271e4d9a25d1da1302cb636bb93e10bf`. All actual source bodies and all staged payload bodies were read and matched. The 198 payload files total 26,009,160 bytes; the 133,547-byte descriptor makes 199 physical files totaling 26,142,707 bytes.

Descriptor SHA-256: `df5bdade6867f78f9cbcd85af7fa8fd6a01e07d9593303a861b22cc5588b856d`. The original upstream order remains `632ed5bc1e8f1b8447a0f6b8299ca04e3915434b,68f04194f00222558c44d5a832e7617a96f62574`. The inventory is 43 globals, 25 native objects and 125 methods. Package `@typescript/typescript6` version 6.0.2 deliberately reports actual compiler version 6.0.3 through the original compiler-identity API.

## Retained admission and collection failures

The first staging admission refused the prospective 256 MiB allowance above the unchanged 1 GiB free-space floor before any producer ran. Its refusal is retained. A separately reviewed 64 MiB staging allowance was derived from the exact original copy inventory, with 29,896,704 rounded bytes and 37,212,160 bytes of margin. The real successful stage added 30,662,656 allocated bytes and retained the 1 GiB floor.

Only 596 verified content-addressed blobs from this worktree's own normal npm content cache were retired after complete holder and source checks. Their inventory, hashes and actual 187,543,552 allocated bytes are retained. Source, node_modules, original installation receipt, index and logs were preserved.

The first result collector made an incorrect assertion that the CLI's selected engine equals the raw descriptor directly. The original CLI enriches that object with `packageResources` and `declarationEntrypoints`. The corrected collector requires exact equality to the CLI's engine object, removes only those two original fields for the descriptor comparison, and joins both arrays to the actual package.json and tsconfig. The failed collector is retained as `FAILED-COLLECTOR01.json`. No original staging command was replayed.

## Boundaries

This is genuine ScriptWidget SDK authoring, packaging and public consumer acceptance. The earlier original 31 top-level / 77 Node authoring cases and native Runtime6/storage15-method results retain their separate source identities; they are not new tests from this stage.

The four generated documents are included in the original application and paired-product routes. Full RuntimeHost, Expo/NativeScript application hosting, App6, paired52, system Share/Shortcuts roundtrip, interactive Snippet, physical iPhone/iPad, signing and TestFlight are not accepted by this result. The system-surfaces rich OpenUI guard remains share-only; a declaration named "snippet" does not establish full rich Snippet support.

All published blobs were fetched back in full. `PUBLICATION.json` maps the saved evidence, and `ROOT-CUSTODY.json` records the complete descriptor/source/public-resource joins. Independent source and actual-output reviews are stored with this evidence.
