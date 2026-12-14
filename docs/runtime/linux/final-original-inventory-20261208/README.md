# Original inventory execution and independent Git parity

The original inventory ran once at 20:30:36–20:30:37 UTC on 2026-12-08 from c164f23c5f16c31be5500fb1ddd35287c7bf76e4, with the already qualified Node v24.22.1. It exited0 in0.449574 seconds and invoked its existing monitor loader internally; no separate loader invocation or replacement updater was used.

The actual report contains 1925 manifests plus the native lock: 1926 selected files, 7636801 logical manifest bytes and 1884 sparse Git-blob fallbacks. There are no working-tree overrides. The exact 7452883-byte report SHA-256 is afd29acf6ec6609b633c2553803841503e6442e541a21dbf81dc11abd0277b9c. The historical1888-manifest receipt remains a separate earlier source observation.

The prepared independent reader ran once at20:31:25, without invoking the inventory, loader, native code or tests. It verified original basename/exclusion selection, entire index versus authorized HEAD, all selected Git blobs/SHA-256 and working bytes, origin counts, native lock, source registry, candidate manifest and passed-gate payload. Its PASS output is897781 bytes with SHA-25620fbfdbfb19a4362f98b6508dd4b469400fb720de65fb0700c1705220a9ef6c3. Selected product/distribution/promotion flags remain false.

The actual original monitor result is CONTENT_HASH_RELEASE_PRODUCER_AND_ASSETS_VERIFIED for the canonical6284-byte candidate-native-poc-v1 receipt, 12 checks, release0804/package12384d7 and producer3e36254. This is bounded structural provenance and authentic receipt consumption, not reproduced native semantics or product admission. License, source-to-binary and physical gates remain open.

prepared/ preserves the exact source-only preparation, including its historical NOT_EXECUTED state; execution/ and verification.json provide the later actual result. Tool notifications are serialized structured responses. Subsequent evidence-only commits may reuse this observation only after proving unchanged selected dependency inputs; they are not represented as this exact execution HEAD.
