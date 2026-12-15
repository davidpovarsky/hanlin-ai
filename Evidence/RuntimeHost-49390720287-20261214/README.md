# Actual Host acceptance and generated documentation

Original workflow run [49390720287, attempt 1](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49390720287) executed at source commit 172c9d339346ecc449c67eee991ade0cd24f9f64.

The original node --test Tests/*.test.mjs selection covers 42 files. Its observed result is **330 PASS, 0 FAIL, 1 original opt-in SKIP**, with 331 total cases. All 32 authoring cases ran once, including the four new OpenUI/native-presentation contract cases. The skipped >300-second job remains SKIP; the opt-in gate was not changed.

The original Host preparation produced the packed runtime and ran its existing JITless smoke. The plan's existing native-release reuse is a separate operation. Native Node/Python builds, runtime assembly and release were skipped. This evidence does not establish Apple UI, Shortcuts, physical-device, signing or distribution acceptance.

Four generated document afterimages in this commit are exact bytes from that same packed Host artifact. Independent forward/inverse patch and source-reference checks establish provenance-only changes: source hashes, line anchors and the actual execution source commit. No capabilities, schema entries, permissions or runtime contracts are added. Product, test, workflow and dependency-lock files remain at the tested source.

## Evidence

- ROOT-INTEGRATION-ACCEPTANCE.json: Root's explicit scope acceptance and full before/after pins.
- OBSERVED-HOST-RESULT.json: complete actual pass/skip and authoring result enumeration.
- INDEPENDENT-PEER.json: independent full-source, log, artifact and generated-document review.
- RAW-EVIDENCE.json: lossless contents of all 15 already-held raw log/metadata/receipt files.
- RAW-INDEX.json: full immutable pins and original dispatch/observer references.
- GENERATED-DOCS-REVIEW.json: exact reverse patch and semantic provenance comparison.

The source commit recorded by generated documentation remains the execution commit. This documentation/evidence successor is not labeled as a second CI run. Artifact encrypted offload/restore is a separate pending custody gate; no artifact acquisition or test was repeated for this integration.
