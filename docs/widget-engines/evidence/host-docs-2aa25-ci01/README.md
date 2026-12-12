# Exact 2aa25 Host/docs CI and archive acceptance

This directory anchors the original combined Expo collision-protection CI and its actual archive evidence at source `2aa25b2182455c22522e241fa133ac0a2bcbf285`, tree `bda71f14320b42c1eaf05993eef01096ab610703`. These records retain that source identity when included in a later evidence or Share-profile commit.

## Actual original CI

[Run 48878622324](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48878622324), Ubuntu job `150313930354`, completed successfully on 2026-12-11 at 21:27:51 UTC. Original workflow `449313138` ran the unchanged Host-only route with its exact source checkout and pinned Node 24.5.0.

- Full Host result: **357 tests, 356 passed, 0 failed, 1 skipped**, with no cancelled or todo tests. All **44 authoring callbacks passed**.
- The sole skip was `actual Node job crosses 300 seconds with no hidden deadline`; it remains unaccepted.
- The new `Expo resources cannot replace generated bundles or source maps` callback executed with the SDK supplied by the original producer. Its one counted callback completed both sequential bundle and source-map collision cases.
- Shipping documentation passed **14 source examples, 7 JSON examples and four projects**, with zero diagnostics. The ten explicit exclusions and each original project's compiler settings remain unchanged; the NativeScript project retains its existing `skipLibCheck: true`.
- All six other workflow jobs were skipped. This run produced no Apple/native, device, simulator or release acceptance.

The actual producer was `931e72cd806ddd1157bea6eeb813042c66920161`; the tested authoring and test bodies were `d0850731aa7360fe40c22646ae57ab132d59165d` and `13c94798f9b41240240c171418aaf0a706ca4057`. The retained log is the complete decoded provider log string persisted as UTF-8, including its BOM/ANSI content; it is not described as a raw HTTP or log-ZIP byte capture.

## Actual archive and source joins

| Check | Accepted current result |
| --- | --- |
| Provider artifact | `16571680888`, `runtime-host-validation-48878622324-1`; 86,463,616 bytes; SHA256 `0d2bbe7b8175e5cbc9f59e90ef0530bd0be1686375868b5dc9a01c9f92dc91a0` |
| Inner Host ZIP | 82,073,780 bytes; SHA256 `4a37b248e5af31b1399025e1edf8308c4ac8bdad8b4cb8dbbbd1cfbf5fba1ec8` |
| Complete inner entries | 28,872 regular files; 357,836,858 expanded bytes; all CRCs and SHA256 values streamed |
| SDK membership | All 25,759 declared payload rows match exact bytes and SHA256; no missing or extra SDK payloads |
| Current source vector | 466 ordered rows / 78,357 canonical bytes; SHA256 `afdc6ab8fa6eaecf3838c2c792d16d5094b20149f50080b06d7f556ca6d7b1d0`; published Git `9a58908a68f43832c24cc6c52c86192661887f30` |
| Descriptor | 5,291,613 bytes; SHA256 `908d6180528aa3fe0b598f87ba37e68dd9949eb783b06b14610b10469b41d4d6`; Expo, NativeScript and ScriptWidget engines |
| Archived current sources | All 48 Host files, including the exact 42-module set; all 27 guides; four exact prepared documents |
| Prepared-source provenance | The actual 43-hunk patch derives four postimages from exact tracked 2aa preimages; the current vector contains five changed rows versus the preceding f191 vector |
| Preservation | The original outer size, SHA256, inode and mtime remained unchanged |

Outer acquisition `job_dd28e97c3e1d` finished naturally with exit 0 in 7.02 seconds. All 17 outer members and sixteen retained metadata files were checked. Controller/child PIDs and process groups `1450052` and `1450053` were absent in two independent observations at 21:34:09.675385 and 21:34:10.080400 UTC.

The previously reviewed bounded nested reader ran once as `job_88174bf10528`, naturally exiting 0 in 7.85 seconds. It read archive bytes and wrote metadata; it did not extract the archive or execute product code, tests, a producer or a fingerprint command. All original budget checks passed, with maximum RSS 216,907,776 bytes. PID/process group `1453267` was absent twice at 21:44:55.315092 and 21:44:55.720018 UTC, with an empty owned process scope. All four metadata outputs and the outer archive were independently rehashed afterward.

Retained allocation was 90,906,624 bytes in the outer custody root and 15,527,936 bytes in the nested metadata root. These are retained volatile tmpfs contents. **Encrypted archive transfer remains pending**; no reclaimed storage or durable binary upload is claimed.

## Immutable evidence map

The following fifteen payloads are the already published original bodies, each mode `100644`. No binary ZIP or duplicate large descriptor/index is added here.

| File | Git blob | Role |
| --- | --- | --- |
| [CI-RAW.log](CI-RAW.log) | `26c0a2424c34c1cf06b7d486dc588799f82b1433` | Complete retained decoded current job log |
| [CI-PROVIDER.json](CI-PROVIDER.json) | `90ce3dbd8b47b8cea1bead316fa5b3e6f14714ab` | Current run, job and artifact metadata |
| [CI-PEER.json](CI-PEER.json) | `e547541007e857fae8eb41130833d10394f158d8` | Independent current Host/documentation execution review |
| [OUTER-RESULT.json](OUTER-RESULT.json) | `e57c5b531aff05366950122a206855896ceca6cd` | Executed outer custody result |
| [OUTER-CUSTODY.json](OUTER-CUSTODY.json) | `cecdbf0fe495d33d960236862fe017cfb6c873ea` | Raw terminal and repeated physical outer closure |
| [OUTER-PEER.json](OUTER-PEER.json) | `e6a01fa020f54c3391dff7cb1b6caf4f7d25c087` | Independent outer bytes and member review |
| [NESTED-RESULT.json](NESTED-RESULT.json) | `6eb4d76023869fd55dc8c2902497cd5ed82ef199` | Executed complete nested payload inspection |
| [NESTED-CUSTODY.json](NESTED-CUSTODY.json) | `fa7d6f3eb3fb9947219001f700440252c8ff38aa` | Raw terminal and repeated physical nested closure |
| [ACTUAL-PEER.json](ACTUAL-PEER.json) | `26f4ae04d483f94241e7066ee5f673f19950f45b` | Independent integrated current archive acceptance |
| [OUTER-READER.py](OUTER-READER.py) | `39a06f6993948b02dcff156245e84901b31dae90` | Exact executed bounded outer reader |
| [OUTER-INPUTS.json](OUTER-INPUTS.json) | `9a6606af0d11540a55ce15965ca34d716ec99373` | Exact outer reader input bindings |
| [NESTED-READER.py](NESTED-READER.py) | `c8e443c2f7e4a7e10c16da620e4b9f806b903ff6` | Exact executed bounded data-only nested reader |
| [NESTED-INPUTS.json](NESTED-INPUTS.json) | `92fbfdffbb686527cebfe66975811ce9a4020a30` | Exact current expected source and payload bindings |
| [SOURCE-CHANGES.patch](SOURCE-CHANGES.patch) | `0c2c77f24187ace786f1b88ed233732505b2ca81` | Actual four-document CI preparation patch |
| [PREPARED-SOURCE-DERIVATION.json](PREPARED-SOURCE-DERIVATION.json) | `af8bff13ed95d36270a356d3f2915c3a21044902` | Strict current postimage and canonical-vector derivation |

The source and input files record the exact operations that ran. Their inclusion is not permission to run them again or allocate their original namespaces.

## Scope and remaining limits

The current full CI is execution evidence for exact 2aa. The outer and nested receipts, source derivation and independent peers join that result to retained archive bytes. Not every unarchived source-input body was independently fetched. The large descriptor, index and prepared-document-envelope Git IDs inside the actual receipts are computed physical identities, not automatically published objects. The canonical vector and the four individual derived documents were separately published.

The preparation route wrote four audit/reachability documents, so no clean-working-tree claim is made. It refreshes live-HEAD provenance before its SDK/Host reuse check: zero direct source intersection at a later commit does not establish an unchanged freshly prepared fingerprint.

Mac proof-import eligibility, Apple/native execution, Notebook473 compatibility, physical Shortcuts/Share/Snippet completion, next-action consumption and distribution remain separate gates. The historical focused Expo result and its physical-observer clarification remain separate evidence; this full current CI does not rewrite their observations.
