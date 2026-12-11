# Original SwiptermKit upstream refresh — 8 December 2026

## Result and boundary

The official upstream published `0.2.2026120802` while the isolated 30-minute
`0.2.2026120801` native soak was already running. This audit recorded the new
candidate without modifying that run, the canonical R5 receipt, the simulator
receipt, or the source-rebuild baseline. It downloaded and hashed the new public
binary archives and compared both source and archive-member bytes. No candidate
runtime was executed by this audit and no product dependency was promoted.

The bounded artifact audit ran from **12:11:06.002 to 12:11:33.035 UTC**. A
separate tag-object check finished at approximately **12:13 UTC**. The latest
candidate observed in those checks is package commit
`9b6bfa2dd81067757c0c2b771ced948a5cda1ec6`, with binary producer commit
`7a52d5dc55677c5a41e33265e63a30bd2bd986d6` and binary tag
`binary.ac4d23dd3c3e`.

## Source and artifact identities

| Input | Existing measured baseline | Observed candidate |
| --- | --- | --- |
| Release | `0.2.2026120801` | `0.2.2026120802` |
| Package commit | `3ddefa0506f162e45c7191497f959726c9530334` | `9b6bfa2dd81067757c0c2b771ced948a5cda1ec6` |
| Binary producer | `05619decd1b7af167232d589cbd9081931d2ad51` | `7a52d5dc55677c5a41e33265e63a30bd2bd986d6` |
| Declared Go version | `1.26.8` | Unchanged |
| Native kernel source | `ace7923618bfcac92416d8a06b207040d9b4451b` | Unchanged |
| e2fsprogs source | `1.47.4` | Unchanged |
| Original producer recipes and release workflow | Previously captured source | Byte-for-byte unchanged |
| Root license text | Previously captured source | Byte-for-byte unchanged |

Both new downloads match the checksums in the captured candidate package
manifest and the corresponding current GitHub asset digests:

| Archive | Actual bytes | Actual SHA-256 |
| --- | ---: | --- |
| `LibSwipterm.xcframework.zip` | 24,421,698 | `1dae450aa51a29b36ae74c08282f45301d38ac8bce53854c262cec42ab9b9f19` |
| `LibSwiptermKernel.xcframework.zip` | 30,842,705 | `bc50f0f0b4aa5dd27713a70a975c5ba9ceb1c677d41cf0abd039ebd0d4411896` |

All three kernel archive slices have different whole-file hashes from the
baseline, but their six `ar` member payloads are individually identical. Masking
only the twelve-byte timestamp field in each `ar` member header makes each
complete old/new kernel slice identical. This proves the observed kernel-archive
differences are timestamp metadata; it does not equate the unmodified archive
hashes.

The main LibSwipterm archives contain changed Go and bridge object payloads on
all three platforms. Eight members differ, including the symbol table, `go.o`,
and six bridge objects; the other 100 iOS/iOS Simulator members and 98 macOS
members are identical. The macOS top-level framework executable entries are
symlinks: the audit separately compares the actual `Versions/A` binary payload.

## Source changes and security interpretation

The package-source diff has eight paths. The public Swift configuration adds
`blocksDevicePairing: Bool = false`; its value passes through the Go network
bridge. The new optional TCP inspector examines forward `RPPairing` prefixes and
reverse XML/binary-plist prefixes following a four-byte length field. This source
review establishes neither general outbound access control nor the functional
correctness of the new optional inspector.

The sole `go.mod` dependency change is `github.com/sagernet/sing-tun`, from
`v0.9.7-0.20261204115249-8b7d7d5de8e8` to
`v0.9.7-0.20261208115507-8bea429fe24d`. Its new module checksum is
`h1:xIIlfic1gHirce0P8e0/G+k6H5dijMopTF+hf8apN+c=`. The other requirements,
declared Go version, native kernel pin, guest build input versions, and build
recipes are unchanged. **No prior advisory is marked fixed by this audit.**
Candidate-specific dependency and binary assessment is still required.

The GitHub commit-verification API reports a valid signature for producer
`7a52d5d…`; it reports the generated package commits as unsigned. These are the
captured API assertions, not an independent trust decision or distribution
approval. The existing combined-distribution/license and product-security gates
remain unresolved.

## Mutable release observation

At 12:01:35 UTC the latest-release API reported `0802`, published at 12:01:03 UTC,
with `immutable: false`. The initial `ls-remote` observation in the conversation
resolved its package tag to `38b73c3728fe9d0da9b58e7d2bb76df1fc721ece`.
The later ref resolves to `9b6bfa2…`. Both objects were fetched and are actual
Git commits. The current `git/ref` API says `type: commit`, and a current
`ls-remote` query including `^{}` yields no separate peeled entry. This is not an
annotated-tag object versus peeled-commit comparison.

The initial raw `ls-remote` output was not separately saved as a file; its
observation is retained in the conversation. The initial latest-release API
receipt, both immutable commit API responses, both package manifests, their
exact diff, and current raw ref/API evidence are saved. No historical ref API
response is claimed. The two package commits differ only in their two binary
checksums and point at the same binary asset URLs. Current asset bytes match the
later manifest and fail the earlier manifest's checksums. The later latest-release
API reports a publication at 12:06:21 UTC and remains mutable. Current refs were
unchanged across this bounded audit.

The intermediate main commit `3e188bff19070458710c7e138b80d22eed93407f` and
current producer `7a52d5d…` have identical Git trees, while their commit identities
and parent history differ. The baseline `0801` and its producer tags were
unchanged in the captured ref inventory.

Any follow-up candidate test must select the exact current package commit and
verify these captured binary hashes before execution. Baseline `0801` native,
simulator, soak, and source-CI evidence cannot be reused as an `0802` acceptance
receipt. A further identity change should produce an explicit failed identity
gate and a new bounded decision.

## Retained evidence and primary sources

The sibling evidence directory contains `upstream-refresh-summary.json`, the
full audit receipt and member inventories, exact diffs, original producer files,
both package manifests, raw public GitHub responses, ref-object checks, and
kernel timestamp comparisons. Binary archives are excluded from Git and their
bytes and hashes are explicitly recorded for closed-artifact retention.

Primary immutable sources:

- [Candidate package manifest](https://github.com/swipt-automation/SwiptermKit/blob/9b6bfa2dd81067757c0c2b771ced948a5cda1ec6/Package.swift)
- [Initial observed candidate manifest](https://github.com/swipt-automation/SwiptermKit/blob/38b73c3728fe9d0da9b58e7d2bb76df1fc721ece/Package.swift)
- [Producer source](https://github.com/swipt-automation/SwiptermKit/tree/7a52d5dc55677c5a41e33265e63a30bd2bd986d6)
- [Baseline package source](https://github.com/swipt-automation/SwiptermKit/tree/3ddefa0506f162e45c7191497f959726c9530334)
- [Original native-kernel source](https://github.com/swipt-automation/swipterm-kernel/tree/ace7923618bfcac92416d8a06b207040d9b4451b)

The release and binary download URLs are mutable locators; the recorded commits
and SHA-256 values define the inspected identities.
