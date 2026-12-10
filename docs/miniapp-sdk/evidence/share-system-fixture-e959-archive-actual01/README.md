# Share fixture archive evidence — e959 / SDK 1f1

This packet preserves the original source-archive packing, transfer, encrypted archive PUT/GET verification, and independent closure evidence. It contains no source payload tarballs, generated native products, or native-test acceptance.

## Source and scope

- Hanlin source: `e959c3d227f2e078b1d9618e76f80221d9eac81f`.
- Standalone SDK source: `1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8`.
- The fixed original selection is 58 text files and 1,070,216 logical bytes: 43 top-level archive-execution files plus five files from each of the three named relay phases.
- The original files use 54 distinct Git bodies and 663,404 distinct bytes. The 406,812-byte profile result and its raw relay stdout are byte-identical; the empty stderr files also share one Git body.
- `INVENTORY.json` retains the exact prepublication proposal accepted by Root, SHA256 `26551b48fbf54af9f9ae3cef98b611d7f5b5a5b9a385d49de6f9edc8414f089c`. Its historical proposed-only status is preserved. No later top-level file was added automatically.

## What the actual receipts establish

The host archive receipt records an encrypted PUT/GET verification of all 53 payload members, totaling 346,357 uncompressed bytes. The profile receipt records the same original route for all 1,204 payload members, totaling 37,727,278 uncompressed bytes. Together they cover 1,257 members / 38,073,635 payload bytes.

Both original receipts retain the exact source pins and report `productBinariesArchived=false`, `nativeTestsExecuted=0`, and `localDeleted=false`. The archives do not embed the manifest; the recorded verification used the separately pinned original manifests. The full per-payload size, hash and mode rows remain in the original result JSON.

The host and profile Root closures are preserved independently from the archive producer receipts. The relay records preserve `BINDING.json`, `LAUNCHED.json`, `TERMINAL.json`, `stdout.raw` and `stderr.raw` for:

1. `archive-host-inputs01`
2. `archive-profile-inputs01`
3. `archive-profile-receipt01`

A successful transport record is not itself remote acceptance. Its original status and the separate Root acceptance/closure records remain distinct.

## Boundaries and failures

The three `ROOT-NATIVE600-*` files are source-review context only. They preserve the original locator diagnostic and review source; they do not establish a native execution or a runtime PASS. Existing stage, helper-qualification, resource, provider and closure records retain their own historical scopes and timestamps.

`PUBLICATION-DIAGNOSTICS.json` preserves the initial Sentinel output truncation and JSON parse failure, followed by a separate unreturned metadata blob-post call and its readback handling. Neither caused an archive, test or native operation to be repeated. The raw source artifacts were not rewritten.

No input-transfer payload dispatch, binary archive, unnamed relay phase, new source tree or cache payload is included. No credentials or binary input payload were found in the selected text/structure scan. The two long base64 fields are exact encodings of the existing 5,570-byte helper qualification JSON.

## Provenance and publication

`COPY-MAP.json` lists every original source path, exact byte count, SHA256, Git blob identity and original physical mode. Proof files are proposed as Git mode `100644`; this does not change the original filesystem modes or make the preserved control sources executable.

`SOURCE-READBACK.original.json` preserves the complete post-read check of the fixed 58 original files. `MANIFEST.json` covers the original copies and the publication metadata. `READBACK.json` binds complete remote-body checks, not abbreviated previews.

At this packet's freeze, only immutable Git blobs were created. No branch/ref, commit, checkout, lock, source input, archive object or Mac state was changed by publication preparation. Root owns any later integration and publication.
