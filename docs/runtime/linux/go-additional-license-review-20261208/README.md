# Additional Go source and license inventory — 8 December 2026

The four assigned source versions are authenticated against their exact `go.sum` anchors, and their retained license/notice text has been compared with the existing review. This is a **prospective source inventory**. It does not establish that CI3 installed or executed the bootstrap tools, that every archived module is linked, or that Hanlin may distribute the combined product. **This publication contains text evidence only. The four complete ZIP archives remain in the pinned private workspace; their sizes, hashes and exact private paths are recorded separately.**

## Scope and anchors

The candidate `sing-tun` requirement comes from original Swipterm producer `7a52d5dc55677c5a41e33265e63a30bd2bd986d6`. Its committed `go.mod`, `go.sum`, and captured producer-commit response were copied from Hanlin evidence commit `b83ef7ca56b283392faeae9a4919e9c8eaf4a524`; their exact identities are in [input-identities.json](input-identities.json). The captured GitHub response reports a verified commit; this audit did not independently reverify that commit's signature.

The three bootstrap versions come from the `go.mod` and `go.sum` inside the already authenticated `github.com/sagernet/gomobile@v0.1.13` archive retained by source CI2 (`48047989349`). They differ from the newer versions in the producer's root requirement set. This distinction is preserved throughout the report. The previous 24-module review remains at commit `2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374`; only four corresponding archives were used for comparison here.

| Source module | Exact reviewed version | Pin anchor | Observed legal files and comparison |
|---|---|---|---|
| `github.com/sagernet/sing-tun` | `v0.9.7-0.20261208115507-8bea429fe24d` | Candidate 0802 producer | GPL v3-or-later notice; unchanged root LICENSE and 35 tagged source headers |
| `golang.org/x/mod` | `v0.27.0` | Original gomobile v0.1.13 | Unchanged Go Authors BSD-style LICENSE and separate PATENTS grant |
| `golang.org/x/sync` | `v0.16.0` | Original gomobile v0.1.13 | Unchanged Go Authors BSD-style LICENSE and separate PATENTS grant |
| `golang.org/x/tools` | `v0.36.0` | Original gomobile v0.1.13 | Unchanged Go Authors BSD-style LICENSE and separate PATENTS grant; distinct goyacc notice retained |

## What was verified

Twelve bounded HTTPS responses from the official [Go module proxy](https://proxy.golang.org/) supplied four ZIPs, four `.mod` files and four `.info` records. The ZIPs total **5,127,373 bytes**. The unchanged collector helper independently recomputed the module content `h1` and embedded `go.mod` `h1`; both match the proper anchored `go.sum` for every version. Each separately fetched `.mod` also matches the archive's `go.mod` byte-for-byte and has the expected `h1`. HTTP timestamps, headers, final source URLs, byte lengths and SHA256 values are retained in [http/](http/) and [fetch-summary.json](fetch-summary.json).

The algorithm follows the retained original Go directory-hash implementation and the official [Go module reference](https://go.dev/ref/mod#authenticating). This run did not query or independently verify the checksum database. Its authentication claim is content equality with the committed producer pins and authenticated gomobile pins. No Go build, guest execution, or execution of a script from the downloaded source occurred.

| Module | ZIP SHA256 | Recomputed module h1 | Recomputed go.mod h1 |
|---|---|---|---|
| `github.com/sagernet/sing-tun` | `cf91a37d0ba1d132f4e9671b6bd1eec1e0615afa7749e430d2a53504cca9730a` | `h1:xIIlfic1gHirce0P8e0/G+k6H5dijMopTF+hf8apN+c=` | `h1:4zbFh2PyjeJikVCvcjdOC+wL71Jg6Kw+z5OKrLRdfOk=` |
| `golang.org/x/mod` | `19fb241d46e4397d3193b5fa899e2a9d62bb5d1c41f73d09d29c17c3c0d3953c` | `h1:kb+q2PyFnEADO2IEF935ehFUXlWiNjJWtRNgBLSfbxQ=` | `h1:rWI627Fq0DEoudcK+MBkNkCe0EetEaDSwJJkCcjpazc=` |
| `golang.org/x/sync` | `ca43984183eb14f7f50d33da350312fed1c42e106dceac2437bfd5084b497dcd` | `h1:ycBJEhp9p4vXvUZNszeOq0kGTPghopOL8q0fq3vstxw=` | `h1:1dzgHSNfp02xaA81J2MS99Qcpr2w7fw1gpm99rleRqA=` |
| `golang.org/x/tools` | `85b486030e995cd5b4d56dea92f247b32bf4e0ae2fe6816b29d4514b5a43fec8` | `h1:kWS0uv/zsvHEle1LbV5LE8QujrxB3wfQyxHfhOk0Qkg=` | `h1:WBDiHKJK8YgLHlcQPYQzNCkUxUypCaa5ZegCVutKm+s=` |

## License and notice findings

All nine filename-selected legal candidates have the same bytes as their previous counterparts. Seven are actual named LICENSE/PATENTS documents; two are x/tools Go files whose `copyright` names matched the detector. All **38 retained inline notice prefixes** also match the previous review. These include the sing-tun README notice and 35 SPDX-tagged file headers, the goyacc/Lucent notice, and the MCP repository license template. The bounded phrase scan is documented in [source-notice-scan.json](source-notice-scan.json); it is not a claim that every legal provision anywhere in every source file was discovered.

For sing-tun, the 674-byte root LICENSE explicitly states GPL version 3 or a later version, and is a notice rather than the complete GPL text. The 33 MIT and two BSD-3-Clause SPDX headers identify those source files; they are not promoted to a module-wide SPDX expression. The report leaves normalized module license fields unset instead of assigning an unproven combined expression.

Each of x/mod, x/sync and x/tools has the same 1,453-byte Go Authors LICENSE and 1,303-byte PATENTS text as its previously reviewed newer root counterpart. The license text includes source and binary notice-retention terms and a Google LLC non-endorsement condition. The separate patent document includes a patent-litigation termination provision. Both documents are retained without treating their presence as distribution approval.

The 2,122-byte opening notice in `x/tools/cmd/goyacc/yacc.go` includes Lucent/Inferno attribution and a permissive grant that applies to its stated directory scope unless another notice appears. That notice is unchanged, although the full Go file differs. `internal/mcp/create-repo.sh` embeds a license template for a different repository; it was read and retained as text, never executed or treated as the license of all x/tools. The two `copyright/*.go` filename matches remain classified as source code. Contribution guidance is retained separately in [contributing-notes/](contributing-notes/).

All four Wintun DLL members in sing-tun and four `.a` test-data members in x/tools are byte-identical to the previously reviewed counterparts. Their hashes are in [embedded-content-inventory.json](embedded-content-inventory.json). Filename-extension detection is only an inventory aid. It proves neither which source files were selected for a target nor whether a linked binary contains particular code. The earlier Wintun source-selection assessment and the separate full-archive redistribution question remain distinct.

## Source delta, with comparison direction preserved

The candidate sing-tun version adds `drop_counter.go` and `stack_go_inspect.go`, changes 30 existing members, and removes none. Its named legal files, 35 tagged source files, selected notice prefixes and four Wintun DLLs are unchanged. This is a source and notice comparison, not a behavioral or security regression result.

| Reviewed version versus earlier inventory | Added paths | Removed paths | Changed existing members |
|---|---:|---:|---:|
| `github.com/sagernet/sing-tun@v0.9.7-0.20261208115507-8bea429fe24d` versus `v0.9.7-0.20261204115249-8b7d7d5de8e8` | 2 | 0 | 30 |
| `golang.org/x/mod@v0.27.0` versus `v0.31.0` | 0 | 0 | 24 |
| `golang.org/x/sync@v0.16.0` versus `v0.20.0` | 0 | 0 | 8 |
| `golang.org/x/tools@v0.36.0` versus `v0.40.0` | 138 | 191 | 261 |

For the three bootstrap rows, the newly reviewed version is **older** than the earlier root-requirement counterpart. Added/removed paths describe that comparison direction; they are not described as an upstream upgrade. The exact path inventories and old/new hashes are retained in [delta-comparison.json](delta-comparison.json).

## Remaining gates and CI handoff

This closes the requested bounded source-license inventory for these four exact versions. The report's security, product integration, physical-device and distribution acceptance flags remain false. It does not resolve the GPL combined-product distribution model, alternate permission, delivery of complete required license/source materials, native dependencies outside these archives, or rights/provenance for redistributing the embedded Wintun binaries in a complete source ZIP.

When the corrected CI archive is available, compare its actual retained bootstrap ZIP bytes/SHA256, version and `h1` against the three reviewed bootstrap records. Bind those records to the actual gomobile/gobind executable hashes and `go version -m` metadata from that run. Downloaded source and a tool's own `go.mod` do not prove installed or executed tooling. The same distinction applies to the new producer: this source audit is separate from any peer's native probe or binary-security review.

## Evidence and reproducibility

- [review.json](review.json) records the reviewed findings, explicit acceptance flags and unresolved evidence.
- [archive-review.json](archive-review.json) preserves the original authentication collector output; its pre-review status is intentionally not rewritten.
- [downloads/](downloads/) includes only the eight exact `.mod` and `.info` text responses. [private-archives.json](private-archives.json) records the four complete ZIPs retained in the pinned private workspace, with exact private paths, sizes and SHA256 values. [members/](members/) records every authenticated archive member's size and SHA256; it does not contain those member bodies.
- [licenses/](licenses/), [inline-notices/](inline-notices/) and [contributing-notes/](contributing-notes/) retain exact selected legal/attribution bytes.
- [collection-execution.json](collection-execution.json) and [notice-review-execution.json](notice-review-execution.json), with adjacent stdout/stderr, retain the successful finite Python analysis commands and script hashes.
- [manifest.json](manifest.json), schema version 2, separates `files` (Git-retained text payloads) from `private_archives` (four ZIPs excluded from the public Git tree). The commit handoff separately states the manifest hash, verifies each Git payload against its committed blob, and checks that the four excluded ZIP blob objects are unreachable from the new publication commit.
- [private-audit-manifest.json](private-audit-manifest.json) and [private-audit-review.json](private-audit-review.json) preserve the original private audit records. Their original ZIP-relative paths refer to private evidence; they are not claims that those ZIPs are included here.
- [publication-scope.json](publication-scope.json) records the storage-only transformation. The original collector, notice-analysis and report-writer source files are frozen records of the private audit; their recorded commands target that original workspace. They were not rerun to generate new engine or license evidence during publication preparation.

Only this evidence directory was changed. No production provider, execution queue, permission system, native engine, updater, or release configuration was modified.

## Publication storage verification

The new publication branch is based directly on `a15850ed3a621baf12e452e99f876091face6086`, not on the private audit commit `67937c41e1dc2a33bc33c84ed90d76380aa19115`. The original commit, branch and exact ZIP bytes remain intact in the private workspace. A textual reference to that private commit is provenance metadata; it does not add it to this branch's Git ancestry.

Run `python3 verify_go_license_retention.py --review-root .` from this evidence directory to verify all published payload hashes and the absence of complete ZIP files. On the verified private Mac workspace, add `--verify-private` to also rehash the four existing archives at their recorded paths. Neither mode downloads, builds or executes source code. The local `.gitignore` prevents ordinary staging of ZIPs and executable/library file extensions into this evidence directory.

The parent coordinator must import the new publication commit only, not merge or push the private audit branch. Publication of these notice/metadata records does not clear redistribution of the archived binaries or the combined Hanlin product.
