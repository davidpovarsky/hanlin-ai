# Bounded macOS object compiler metadata

Exactly three published/local macOS object pairs were inspected once: LibSwipterm 000005.o, LibSwiptermKernel runtime.c.o, and LibSwipterm machine.c.o. The selection came from the completed immutable comparison report a3446808c4f9e0963e2d4fc9bef7e8c1e41063aa0528dd68f7102a48139c6783. All four exact original0804 containers and all six selected object payloads were SHA256-checked against that report before inspection; container device/inode/size/mtime/ctime and hashes remained unchanged afterward. Exact object/whole-ar/container hashes are retained in inputs-before.json and result.json.

## Observed attributes

| Object | Published compiler/SDK metadata | Local compiler/SDK metadata |
|---|---|---|
| LibSwiptermKernel runtime.c.o | Apple clang21.0.0 (clang-2100.1.1.101); Xcode_26.6.app / MacOSX26.5.sdk | Apple clang21.0.0 (clang-2100.3.34.2); Xcode.app / MacOSX27.0.sdk |
| LibSwipterm machine.c.o | Apple clang21.0.0 (clang-2100.1.1.101); Xcode_26.6.app / MacOSX26.5.sdk | Apple clang21.0.0 (clang-2100.3.34.2); Xcode.app / MacOSX27.0.sdk |
| LibSwipterm 000005.o | No producer attribute in the selected bounded DWARF query; embedded LLVM command line records target-sdk-version=26.5 | No producer attribute in the selected bounded DWARF query; embedded LLVM command line records target-sdk-version=27.0 |

For the two C object pairs, original compile-unit names are Kernel/runtime/runtime.c and VMM/board/machine.c, language DW_LANG_C11. Published comp_dir is /Users/runner/work/SwiptermKit/SwiptermKit; local is the exact private original source-build checkout. The corresponding raw DW_AT_producer, DW_AT_LLVM_sysroot, DW_AT_name and DW_AT_comp_dir lines remain in each tool stdout. These are object-specific observations, not a proof that any particular differing machine-code or relocation bytes were caused by a compiler/SDK difference. No semantic or byte equivalence is inferred.

For 000005.o, both embedded command-line records use arm64-apple-macosx14.0.0. The local518-byte record additionally includes a depfile SDKSettings.json path; the published record is386bytes. Full literal tokens are retained in result.json. Exact raw section bytes are preserved in embedded-command-line-bytes.json as base64 with original SHA256, without normalization. No compiler producer string was fabricated for these two objects and no further tool query or fallback was attempted. Overall status remains LIMITED_PRODUCER_NOT_PRESENT_IN_SELECTED_QUERY.

## Execution bounds and unchanged originals

The inspection ran17:32:03.675221–17:32:04.932230UTC (1.256858583seconds). The installed Apple LLVM21.0.0 dwarfdump executable SHA256 is a1cbe74582bcd0bb0bdb1e51663d79eceac2d229fa9041e3003245d7d7f4bb0b. Each object had exactly one nice19 invocation using --debug-info --recurse-depth=0, with a five-second deadline,1MiB stdout and64KiB stderr bounds. All six returned exit0; each output is retained verbatim, including the two empty debug-info sections. The parser used only the frozen reviewed BSD-ar/Mach-O readers to extract and authenticate the six fixed-name objects and two bounded LLVM command-line metadata sections. It did not repeat the full container comparison.

The raw terminal operation, executed inspection source, tool version, commands/start/end/return codes and original hashes are retained. All six extracted object files remain read-only at /Users/m1/builds/hanlin-linux-object-provenance-0804-ff770f81/inputs; no object, framework, executable or archive bytes are added to Git. The represented LLVM command-line metadata is text evidence, not an engine binary. No whole-archive DWARF dump, compiler build, native/guest runtime, package operation, network request, retry or archive upload occurred.

The earlier full comparison still records genuine byte/layout/header/relocation differences. This small addendum supplies observed producer metadata for two selected C pairs and literal SDK flags for the third pair; it does not close licensing, security, product, physical-device, distribution or reproducibility gates.
