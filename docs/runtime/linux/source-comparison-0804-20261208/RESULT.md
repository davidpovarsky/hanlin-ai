# Completed supplemental comparison of original0804 artifacts

The corrected comparator completed its single authorized read-only analysis across all six retained published/local slices. It decoded 340 archive members: 334 Mach-O64 objects and six explicitly recognized BSD ar symbol-index members. All six slices have status COMPARED and no parser limitations. Every complete ar payload differs from its published counterpart. COMPLETE describes coverage of this analysis; byte identity, semantic equivalence and reproducibility are not established.

The original LIMITED report remains unchanged at SHA256 d164876b3848c70b8e24846add5c4b24f1d5db56d902f85b61726b462c8f8fa8. The new full raw report is preserved byte-for-byte in result/comparison.json: 16,085,576 bytes, SHA256 a3446808c4f9e0963e2d4fc9bef7e8c1e41063aa0528dd68f7102a48139c6783.

## Coverage and observed differences

| Library | Slice | Members | Payload-different members | Non-DWARF difference entries | Layout-different objects |
|---|---|---:|---:|---:|---|
| LibSwipterm | macos-arm64 | 106 | 104 | 93 | 000005.o, 000007.o, ext4_writer.c.o |
| LibSwipterm | ios-arm64 | 108 | 106 | 89 | 000005.o, 000007.o |
| LibSwipterm | ios-arm64-simulator | 108 | 106 | 99 | 000005.o, 000007.o, ext4_writer.c.o |
| LibSwiptermKernel | macos-arm64 | 6 | 5 | 2 | None |
| LibSwiptermKernel | ios-arm64 | 6 | 5 | 2 | None |
| LibSwiptermKernel | ios-arm64-simulator | 6 | 5 | 2 | None |

The non-DWARF column counts section additions/removals or changed payload/size/raw-relocation entries. It is not a count of changed machine-code functions. LibSwipterm entries include LLVM bitcode/command-line sections and Objective-C metadata as well as text/data/unwind records. Section header/offset/ordinal differences are retained separately; none are normalized away.

The originally blocking 000005.o section-layout difference is now explicit on all three platforms: 19 published sections versus 20 local sections, with an additional 18-byte __TEXT,__cstring section of SHA256 e866995b7e8c0d8086ffb5fb0a32312d93b0296777f817214c04af7271af9c42. Its __objc_classname payload changes from 274 to 256 bytes. Existing raw relocation and section-header differences remain visible. Additional layout differences exist in 000007.o on all platforms and ext4_writer.c.o on macOS and simulator. These observations do not establish a compiler/toolchain cause or equivalent relocation targets.

The genuine kernel differences remain in runtime.c.o on every platform. Its __TEXT,__text payload and size differ, with 235 published versus 230 local raw relocations. macOS/simulator text sizes are 4916 versus 4872 bytes; iOS sizes are 5060 versus 5016. The 1152-byte __LD,__compact_unwind payload also differs, while that section's raw relocation bytes/count remain equal. These differences are not reclassified as timestamp-only or debug-only.

## Exact execution and custody

Executed comparator controller: e963164ec459722731803cf19ca8a85765fee0c2; source SHA256 414816fe5fd57e2ccf3e2391c5ac42c1d670cd9b62106afc06dc7490031b85b5. The docs closure commit follows that measured source; it is not the executed controller. Sentinel job job_20c8a9929f84 ran once, 17:14:57.286484–17:14:58.990168 UTC. The child interval was 17:14:57.491489–17:14:58.857026 UTC, 1.368510208 seconds, exit0, no timeout or retry. The report's internal analysis interval was 0.864064375 seconds.

The wrapper required a clean exact HEAD, exact source and prior-report hashes, and all four canonical archive paths/sizes/hashes before launching. It retained hashes and device/inode/mtime/ctime identities before and after; all remained unchanged. The original comparator also hashes through the same read-only open file handles. Python3.9.6 tool identity and resolved executable hash are retained in preflight. The operation used nice19, a 120-second CLI budget, 150-second owned process-group timeout and 175-second Sentinel bound. Original time-l reported 1.35 seconds real, 1.21 user, 0.10 system and 483,393,536 bytes maximum RSS. No engine, compiler, runtime, network request or archive upload was executed.

result/run preserves the exact wrapper, executed comparator copy, command, source/tool/input guard, running/final receipt, raw stdout/stderr/time, post-read custody and terminal Sentinel result. result/investigation preserves the original accepted investigation and bounded raw object-header/payload/SDK observations with their original hashes; no historical evidence was rewritten. result/assessment.json contains compact coverage, layout and kernel-difference details. The full report retains all decoded headers/section hashes/relocation hashes and object/whole-ar identities.

## Validation scope

Twenty-one original pure controls passed on the first source. After independent review identified the unknown-format status issue, only three new focused controls ran against the corrected source; the original 21 definitions remained AST-identical and were not repeated. The correction limits raw-only treatment to the observed __.SYMDEF and __.SYMDEF SORTED metadata names. Unknown formats, one-sided Mach-O and duplicate section identities remain LIMITED.

This report closes the earlier positional-layout analysis limitation for these exact containers. Product integration, physical-device validation, licensing, security, distribution and semantic/byte-reproducibility acceptance remain unestablished. No measured runtime, collector, benchmark or native test was repeated for this artifact inspection.
