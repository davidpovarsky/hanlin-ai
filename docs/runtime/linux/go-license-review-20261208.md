# Original Swipterm producer: exact Go dependency license review

**Result: the bounded license-text inventory for all 24 root `go.mod` requirements is complete. G0 distribution clearance and full build-graph license closure remain open.**

The review used the exact module ZIPs retained by [source CI run 48047989349](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349), native artifact `16164075534`. It did not download dependencies, install Go, run dependency code, rebuild an engine, or change production code. The original producer revision is `05619decd1b7af167232d589cbd9081931d2ad51`.

The [source input identity](go-license-review-20261208/source-identity.json), [CI producer receipt](go-license-review-20261208/ci-receipt.json), [artifact download receipt](go-license-review-20261208/ci-native-download.json) and [machine-readable review](go-license-review-20261208/review.json) bind the scope. The containing artifact ZIP is 72,733,491 bytes, SHA-256 `ce9bc18fc5852e47cec9f27e4414274ce1f5d19f6f44dbd7dd85b8dfc2a537cc`. The source producer built successfully, but its receipt explicitly does not establish byte reproducibility or distribution approval; this audit does not change those states.

## Verified evidence

| Check | Observed result |
|---|---|
| Root requirements | 24: 6 direct and 18 indirect |
| ZIP byte count and SHA-256 against retained CI inventory | 24/24 match |
| Independently recomputed Go content `h1` against original `go.sum` | 24/24 match |
| Independently recomputed module `go.mod` `h1` | 24/24 match |
| Root LICENSE / LICENSE.md | Present in all 24 archives |
| Legal filename candidates retained | 41 files; 39 legal/attribution documents and 2 copyright-checker Go source files |
| Additional exact source prefixes retained | 73 prefixes, 71,518 bytes |
| Additional contribution-policy documents | 2 files; neither treated as a redistribution grant |
| Literal SPDX source declarations | 35 files in sing-tun: 33 `MIT`, 2 `BSD-3-Clause` |
| Content hashed | 5,857 archive members; 42,609,762 uncompressed bytes |
| Engine runs and dependency downloads in this audit | 0 |

The [raw collector result](go-license-review-20261208/archives/archive-review.json) preserves every ZIP hash, expected/recomputed Go sum, exact version, legal-file path/hash, and complete archive-member hash inventory. [The actual command receipt](go-license-review-20261208/collection-command.json) records exit 0 and 24 verified modules. Hash agreement establishes consistency with the pinned producer inputs; it is not a license decision or a new publisher-signature attestation.

Go `h1` hashes a sorted description of file names and file content, rather than ZIP compression bytes. Both identities are therefore retained. The calculation was checked against [the exact x/mod v0.31.0 implementation](go-license-review-20261208/tools/original-xmod-dirhash.go.txt) and the [official dirhash reference](https://pkg.go.dev/golang.org/x/mod@v0.31.0/sumdb/dirhash). The [Go module reference](https://go.dev/ref/mod#authenticating) explains the distinct `.mod`, ZIP and content checksums.

## Per-module observations

The following labels describe the read license text. They are not inferred module-wide SPDX expressions. The machine-readable module SPDX field is deliberately null; literal file-level SPDX declarations are retained separately. All listed versions are exact producer requirements, including pseudo-versions.

| Module | Exact version | Requirement | Root text observed | Original root text |
|---|---|---|---|---|
| `github.com/miekg/dns` | `v1.1.72` | direct | BSD 3-Clause License (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/5587c5fb4745786d/LICENSE) |
| `github.com/sagernet/gomobile` | `v0.1.13` | direct | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/012af5f6463b2f7a/LICENSE) |
| `github.com/sagernet/sing` | `v0.9.7-0.20261110095940-27b73774b240` | direct | GNU GPL version 3 or any later version (explicit notice) | [LICENSE](go-license-review-20261208/archives/licenses/d346d0daa65809d8/LICENSE) |
| `github.com/sagernet/sing-tun` | `v0.9.7-0.20261204115249-8b7d7d5de8e8` | direct | GNU GPL version 3 or any later version (explicit notice) | [LICENSE](go-license-review-20261208/archives/licenses/0bd01e402c67a00c/LICENSE) |
| `golang.org/x/sync` | `v0.20.0` | direct | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/2e02e44b066e55e6/LICENSE) |
| `golang.org/x/sys` | `v0.47.0` | direct | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/dc957412cc909276/LICENSE) |
| `github.com/florianl/go-nfqueue/v2` | `v2.1.0` | indirect | MIT License (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/85b20acff346ee8e/LICENSE) |
| `github.com/fsnotify/fsnotify` | `v1.9.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/378f777c98af074f/LICENSE) |
| `github.com/go-ole/go-ole` | `v1.3.0` | indirect | MIT License (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/4dbe05cbdb75cb34/LICENSE) |
| `github.com/google/btree` | `v1.1.3` | indirect | Apache License, Version 2.0 (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/e4abff79393a81b9/LICENSE) |
| `github.com/google/go-cmp` | `v0.7.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/68154086d1bb97c0/LICENSE) |
| `github.com/mdlayher/netlink` | `v1.11.2` | indirect | MIT License (explicit title) | [LICENSE.md](go-license-review-20261208/archives/licenses/df87380eaff7fba4/LICENSE.md) |
| `github.com/mdlayher/socket` | `v0.6.0` | indirect | MIT License (explicit title) | [LICENSE.md](go-license-review-20261208/archives/licenses/799ee64aa89e2c0f/LICENSE.md) |
| `github.com/sagernet/fswatch` | `v0.1.2` | indirect | GNU GPL version 3 or any later version (explicit notice) | [LICENSE](go-license-review-20261208/archives/licenses/15a9b9320d2676bd/LICENSE) |
| `github.com/sagernet/gvisor` | `v0.0.0-20260727.0-sing-box-mod.1` | indirect | Apache 2.0 text plus separate MIT-style and BSD file scopes | [LICENSE](go-license-review-20261208/archives/licenses/4262d0dce5e02de8/LICENSE) |
| `github.com/sagernet/netlink` | `v0.0.0-20261125120807-b006b90aa077` | indirect | Apache License, Version 2.0 (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/d38be71e2ba03c09/LICENSE) |
| `github.com/sagernet/nftables` | `v0.3.0-mod.4.0.20261114074246-0b310c3e010b` | indirect | Apache License, Version 2.0 (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/fee0ccd12f75d25f/LICENSE) |
| `github.com/vishvananda/netns` | `v0.0.4` | indirect | Apache License, Version 2.0 (explicit title) | [LICENSE](go-license-review-20261208/archives/licenses/58fbfac5b949c741/LICENSE) |
| `go4.org/netipx` | `v0.0.0-20231129151722-fdeea329fbba` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/f066bcb2a6a3f58e/LICENSE) |
| `golang.org/x/exp` | `v0.0.0-20250711185948-6ae5c78190dc` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/52da72f7ded38455/LICENSE) |
| `golang.org/x/mod` | `v0.31.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/fbbdce652763a40b/LICENSE) |
| `golang.org/x/net` | `v0.57.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/249afe93c89fea27/LICENSE) |
| `golang.org/x/time` | `v0.15.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/45c2972ee85c68bd/LICENSE) |
| `golang.org/x/tools` | `v0.40.0` | indirect | Three-condition BSD-style redistribution text | [LICENSE](go-license-review-20261208/archives/licenses/b694a842e1e1ec0a/LICENSE) |

## Scoped notices and unresolved points

The complete observations and source references are in [review.json](go-license-review-20261208/review.json). Exact supplemental prefixes are indexed in [inline-notices.json](go-license-review-20261208/inline-notices.json), with original full-file SHA-256, retained byte range and prefix SHA-256. The [literal scan](go-license-review-20261208/source-notice-scan.json) and [additional case-insensitive scan](go-license-review-20261208/additional-source-notice-scan.json) retain their search scope and matches.

- **GPL notices:** `sing`, `sing-tun` and `fswatch` explicitly permit GPL version 3 or any later version. Their root LICENSE files are identical 674-byte notices. No full GPL text was found among the legal files or bounded source-prefix review. Complete license-copy packaging, corresponding source and the combined product distribution decision remain open.
- **Nested terms:** `sing/contrab/freelru` contains Apache 2.0 plus an Elasticsearch NOTICE. The gvisor root LICENSE explicitly preserves separate permission/BSD scopes for some files, with Lucent/Vita Nuova/Go notices visible in its assembly source. `x/tools/cmd/goyacc/yacc.go` states a notice scope covering its directory and subdirectories unless overridden. These texts must remain associated with the relevant source scope.
- **Explicit file declarations:** sing-tun includes 33 MIT SPDX headers and two BSD-3-Clause headers. They include platform-specific files, test files and the iOS gvisor buffer source. The actual target-selected package/file graph was not retained in this CI inventory, so presence in the module is not treated as proof of inclusion in an Apple binary.
- **Description/text ambiguity:** the x/net html5lib test README describes a BSD-style license while reproducing MIT-style permission text. The go-ole LibreOffice example labels its notice MIT but omits the usual notice-inclusion condition from that inline notice. Both original texts are preserved without silently repairing or normalizing them.
- **Attribution beyond the module root:** fsnotify retains a Patrick Mezard notice in its copied test helper. All 31 x/exp shootout headers have the same separate three-condition grant naming the Computer Language Benchmarks Game/Shootout, with contributor comments preserved. Root COPYRIGHT, AUTHORS, CONTRIBUTORS and the eight PATENTS documents are retained.
- **Embedded binaries:** [the exact member inventory](go-license-review-20261208/embedded-content-inventory.json) identifies four Wintun DLLs inside sing-tun, with their own SHA-256 hashes, plus binary testdata in gomobile, x/sys and x/tools. MIT labels on Go wrappers do not establish the DLL license, matching source or signature validity. No claim is made that Windows DLLs are linked into Apple targets.
- **Filename and keyword false positives:** the two x/tools copyright-checker `.go` files are source, not standalone legal terms. The MCP repository-creation script contains a license template for a different repository. The two CONTRIBUTING files describe contributor policy. These matches are retained but do not replace module licenses.

## What remains outside this completed inventory

The original gomobile/gobind bootstrap executables use `x/mod v0.27.0`, `x/sync v0.16.0` and `x/tools v0.36.0`, which differ from the root requirements reviewed here. Their exact retained source archives and actual executable build metadata are expected from the separately corrected source pipeline. The shared gomobile module version alone does not close that bootstrap graph.

The [scope inventory](go-license-review-20261208/inventory-scope.json) also records five additional module paths represented only in `go.sum`, plus an older x/sys `.mod` entry. They are not silently counted among these 24 source archives, nor assumed to be linked or test-only. The Go toolchain/standard library, C and kernel sources, rootfs packages, generated-data sources, embedded-binary provenance and final app/distribution terms are separate reviews.

All module members were content-hashed. Legal-text discovery used matching LICENSE/LICENCE/COPYING/COPYRIGHT/NOTICE/PATENTS names, root AUTHORS/CONTRIBUTORS, explicit SPDX headers and bounded 64 KiB source-prefix scans. This is a reproducible bounded inventory, not an exhaustive legal interpretation of every source line, every nested binary/archive or every possible target. The Go ZIP format also omits some vendor/nested-module contents; those are not implicitly covered.

**Final gate state:** `BOUNDED_ROOT24_LICENSE_TEXT_INVENTORY_COMPLETE`; `full_build_graph_license_closure=NOT_ESTABLISHED`; `legal_clearance=NOT_ESTABLISHED`; `distribution_approved=false`. No product or physical-device acceptance state is changed.

## Reproducing the read-only collection

Use the retained native artifact, the exact source inputs and a new output directory. The helper refuses to overwrite an existing collection and never downloads or executes module code.

```sh
python3 go-license-review-20261208/tools/collect_go_licenses.py \
  --artifact-root /path/to/run-48047989349/native \
  --inputs go-license-review-20261208/source \
  --output /path/to/new-root24-review \
  --ci-run 48047989349
```

Raw texts use scoped Git attributes to preserve their original bytes. The evidence manifest and committed-blob verification bind the saved files; no module archive or original engine source was modified.
