# Original 0804 source build and actual rebuilt native execution

## Outcome

The original `0.2.2026120804` producer completed once on the owned Mac1 executor, and the canonical all-mode consumer built against its newly produced local frameworks passed all **12 checks** with JIT disabled. This is an explicit local continuation of the two successful Linux stages in [GitHub run 48077466209, attempt 1](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48077466209). The hosted run remains **FAILURE**: its Apple job was cancelled after 15 minutes with runner ID 0, zero steps and GitHub's capacity annotations. No Linux stage, published-candidate probe, inspector, benchmark or soak was repeated by this continuation.

See the [closed local summary](raw/closure/local-source-0804-summary.json), [original producer receipt](raw/native/receipt.json), [actual functional receipt](raw/native/functional/summary.json), and [unmodified execution outcome](raw/run/outcome.json). This evidence does not establish byte reproducibility, full licensing clearance, security clearance, physical-device acceptance, either Hanlin consumer's integration or distribution permission.

## Exact identity and execution

| Item | Actual identity |
| --- | --- |
| Source profile | `original-0804` |
| Original producer revision | `3e36254af48c34214e739f5b5a0c09ae220a49ca` |
| Original source tree | `12ca369dac7053cf02a4e3cf8c4b7869a688b09f` |
| Published package revision | `12384d711b95fce50da5ec43acba78e3be45c0b6` |
| Original binary tag | `binary.b5c4478e10b3` |
| Linux run/head | `48077466209`/attempt 1; `08eb5e7c245fa31dfc2050c16def565f97a31599` |
| Local run | `hanlin-local-0804-ff770f81-20261208-02` |
| Local executor | `host_4b47bdb65d00e49d`, `local-native-continuation` |
| Frozen local controller | `1b12fd54fcf7ad8377b84b0b4ffd2998b5c9cf96` |
| Executed helper SHA256 | `4dd661bfe4d607292e0ed1be481858d9bdc8e9cd34eaaa9dcf4783dfb8267acc` |
| Frozen launcher SHA256 | `a1a1a333de21a364484119f20635a4053b3a28b32e6536b35d700e31725e64c5` |
| Frozen local spec SHA256 | `91c0a90dc8030ab9ba722b7bd6311a6218d7d01e1c306d3c635a28860c2cc343` |
| Original Go version | `go1.26.8` |

All dates below are December 8, 2026 UTC. The one actual continuation ran 14:48:02.587–14:49:18.216, **75.634 seconds**. The unchanged upstream command `go run ./internal/cmd/build_libswipterm` took 44.434 seconds. The new local consumer's Swift compile took 16.913 seconds; its actual runtime execution took 3.211 seconds,14:49:14.609–14:49:17.821. The launcher performed no automatic retry.

The first local specification was authenticated but never executed. Before the single native dispatch, its capacity estimate was correctly attributed to the prior 0801 recipe/toolchain campaign and the owned storage cap was tightened. Both authentication-only and final specifications remain unchanged in this evidence; the `-02` identity is not a second native attempt.

The independently attributed [peer review](raw/inspection/peer-review/review.json) reported no blocking finding for these exact final hashes. Its [manifest](raw/inspection/peer-review/manifest.json) and all three underlying observations/diffs are retained. It is a review, not a cryptographic signature or substitute for execution. Final live guards checked hashes, pristine producer inputs and available capacity before dispatch. The launcher and producer children received explicit minimal environments, with no supplied token or GitHub execution identity variables; source API authentication was a preceding read-only operation.

## Functional evidence and actual retained executable

The 12 raw checks cover JIT-off, rootfs import, native macOS boot, eight concurrent guest processes synchronized before release, combined PTY output and exit7, file round-trip, read-only host mount and symlink boundary, guest TCP loopback without host forwarding, upstream process signal cancellation, suspend/resume, shutdown and final POC result. These are the existing canonical all-mode checks, executed once against the newly rebuilt local frameworks.

The executed binary is retained at `evidence/native-r2/functional/HanlinLinuxUpstreamPOC`: **35,142,120 bytes**, SHA256 `eb8572f5e29976a5162f50b865d260e7cfa1c11383b082347950b79d0e549c58`. Its retained bytes were rehashed against both the pre-execution linked-binary identity and the post-execution receipt. The raw generic canonical G1 wording remains unchanged; this source-build receipt and native execution receipt are separate from device, VMM, license and consumer acceptance.

## Measured resources and toolchain

| Observation | Actual value |
| --- | ---: |
| Resource samples |21|
| Maximum sampled owned aggregate RSS |1,255,325,696 bytes|
| Maximum sampled owned allocated storage |2,204,315,648 bytes|
| Minimum observed system memory-free percentage |68%|
| Minimum observed free disk |12,370,690,048 bytes|
| Unavailable observations / watchdog aborts |0 /0|
| Owned processes remaining at closure |0|

These measurements describe this run and its safety envelope; they are not comparative performance acceptance. The resource estimate used unchanged original recipes/toolchain from the earlier 0801 campaign, with0804's different source identified explicitly. Final admission required11 GiB free disk, with a 3 GiB owned storage cap and6 GiB residual runtime floor. The reserved headroom included other owners and the separately bounded source scanner. That scanner actually finished at 14:45:12 before this 14:48:02 launch, so there was no scanner execution overlap. The source remains tracked-file clean after the producer.

Actual toolchain metadata is retained in [toolchain.log](raw/native/toolchain.log): macOS 27.0 build 26A428, Xcode 27.0 build 27A266a, Swift 6.4, clang 21, and macOS/iOS/iOS Simulator 27 SDKs. The authenticated original Go 1.26.8 archive and the actual consumed Go-tool hash manifest are retained. Local SDK/compiler selection is mutable; this is not a hermetic-build claim.

## Sources, generated inputs and license-identity binding

The exact same-run guest and kernel containers were authenticated against GitHub API before and after download, original run/attempt/head identity, every staged payload, complete original producer Git content and source archives. Their original containers are part of the closed payload; no earlier CI3 receipt supplied current execution evidence.

All 24 original root-module ZIPs/manifests and four distinct bootstrap source entries are retained. The [identity binding](raw/license-binding/go-local-0804-license-binding.json) reuses the existing license inventories by exact bytes:23 unchanged root modules from the 0801 inventory, plus the previously reviewed exact `sing-tun`8bea revision consumed by 0804. Bootstrap binding covers gomobile v0.1.13, x/mod v0.27.0, x/sync v0.16.0 and x/tools v0.36.0. There are 27 distinct module/version pairs because gomobile appears in both groups.

The bounded audit rehashed 16,511,513 bytes of actual source ZIPs, verified separate `.mod` bytes against their authenticated ZIP members/h1 pins, and rehashed both actually installed tool binaries:19,848,596 bytes total. It parsed the retained build metadata for the current tools without executing them again. It did not relabel older tool hashes or older-source execution, repeat whole-tree license review, prove a target-linked package graph or grant GPL/distribution clearance.

The exact Arm input archive, selected input identities and notice are retained. All six generated tables were recorded by the executed helper. A retention gap was found: that helper recorded table hashes without copying the table bytes into its output directory. The [post-execution supplement](raw/closure/generated-bytes-supplement.json) retains the actual six files, totaling 2,870,390 bytes, after checking them against the unchanged original generated receipt. The source producer and raw receipt were not modified or rerun. A future pipeline fix is a separate change; this executed helper remains 4dd661bf.

## Comparison with the exact published 0804 archives

The [comparison](raw/comparison/local-native-artifact-comparison.json) reuses the existing frozen ar/Mach-O section and relocation parsers, with only the new exact input bindings and explicit ZIP-member accounting. No new runtime or benchmark was run.

| Library | File-member payloads equal | Whole ZIP | AR/section assessment |
| --- | ---: | --- | --- |
| LibSwipterm |23/27|Different|All 3 slices reach a parser/layout limit at `000005.o` after 7 members; partial data only|
| LibSwiptermKernel |14/18|Different|All 3 slices compare 6 members; runtime.c.o has non-DWARF machine-code/unwind differences|

For each ZIP, the four differing file payloads are Info.plist and its three platform archives; directories are excluded from these file counts. All six whole AR files differ. The LibSwipterm parsed prefix has LLVM bitcode/command-line differences, but the section-count/name/order mismatch prevents a complete positional section comparison. In each kernel slice, `runtime.c.o` differs in `__TEXT,__text` size/payload/relocations and `__LD,__compact_unwind` payload; four section relocation records differ, including DWARF records. Non-Mach-O archive members were compared only as bytes. These findings cannot be described as timestamp-only or debug-only differences, nor as semantic equivalence. No cause is asserted.

## Closed raw payload

The closed archive is `/Users/m1/builds/hanlin-linux-native-0804-ff770f81/closed-source-0804-1b12fd54.zip`: **551,542,117 bytes**, SHA256 `ff940845e70c281bc56040e8c3142ff0897c41e86d03bd3f2248cdc52b1ed869`. It contains 304 payload files/305 ZIP members and 582,309,305 uncompressed payload bytes. Every payload was streamed back through CRC and SHA verification. The [closure receipt](raw/closure/archive-closure.json) and [complete payload manifest](raw/closure/payload-manifest.json) bind all sources, notices, current Linux containers, native outputs, actual executable, six generated table files, tool inputs/binaries, exact published comparison ZIPs, raw logs and peer review. No upload was performed by this lane.

The Git text evidence is bound by [text-evidence-manifest.json](text-evidence-manifest.json). Raw bytes, including original whitespace and line endings, were preserved and compared with the staged Git blobs. Binary payloads remain in the closed archive. No engine implementation, product package pin, original runtime, broker, permissions or production updater was replaced by this evidence closure.
