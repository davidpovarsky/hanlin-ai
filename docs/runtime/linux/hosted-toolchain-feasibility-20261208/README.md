# Hosted Xcode route: metadata feasibility only

The original `linux-source-native` job already selects `macos-26`. GitHub's official current image metadata maps that label to an ARM64 macOS 26 image and lists Xcode 26.6 (17F113) with the macOS 26.5 SDK. This is a documented route for investigating the published artifact's toolchain difference; no workflow change, hosted runner, build, binary download, or upload was performed in this assessment.

## Exact source and official metadata

The inspected Hanlin workflow is the immutable `fab64b47b19d7e1495eb3e3e02824f31a4dcd064` source. Its native job is byte-identical to the protected original job at base `3249fce8570743688401efe39b93789e90bd996c`. The retained job SHA-256 is `70b5b981b03ca1bca2937f5e534f93dc1fec12379e2bbcc354cb98f5c3657735`; it sets no explicit `DEVELOPER_DIR`.

A bounded public HTTPS read at 2026-12-08 17:48 UTC resolved the official `actions/runner-images` main branch to `fb760e6754e21454952fdfe402861e0d4ec54757`. All three metadata files and their MIT license were then read at that immutable revision. HTTP receipts retain request/final URLs, observation time, response date, status, ETag, sizes and SHA-256 values.

| Official metadata | Observed value |
| --- | --- |
| Image architecture / supported existing label | ARM64 / `macos-26` |
| Image version | `20261130.0538.1` |
| Image OS | macOS 26.7.2 (25G332) |
| Xcode default and build | 26.6 / 17F113 |
| Installed application path | `/Applications/Xcode_26.6.app` |
| macOS SDK listed for Xcode 26.6 | `macosx26.5` |
| Compiler detail in the image README | Clang/LLVM 21.0.0 |
| Toolset declaration for ARM64 Xcode | `Xcode_26.6_Universal`, `26.6+17F113` |
| Declared Xcode archive SHA-256 | `3f7e2985a080d6166f178034a76a7e7a24e5e64a31f36772f9a3f55e27c94591` |

The archive hash in this table is an upstream metadata declaration. The archive was not downloaded or independently authenticated here.

Primary sources at the retained revision:

- [Official ARM64 image contents](https://github.com/actions/runner-images/blob/fb760e6754e21454952fdfe402861e0d4ec54757/images/macos/macos-26-arm64-Readme.md).
- [Official image label map](https://github.com/actions/runner-images/blob/fb760e6754e21454952fdfe402861e0d4ec54757/README.md).
- [Official macOS 26 toolset declaration](https://github.com/actions/runner-images/blob/fb760e6754e21454952fdfe402861e0d4ec54757/images/macos/toolsets/toolset-26.json).

## Remaining uncertainties and custody gate

The official README does not report the full Apple clang identifier `2100.1.1.101` or an SDK build identifier. It therefore supports matching the documented Xcode/SDK versions, not a claim that a newly assigned runner has the exact compiler or SDK bytes from the published artifact. Image rollout, actual available capacity, the selected toolchain, and the actual runner's version/build outputs remain unobserved. No prior canceled or local execution receipt is transferred to this route.

Both inspected local Macs have Xcode 27.0 and 27.2 in the scoped application paths, as recorded separately in the committed CI evidence. No matching local Xcode 26.6 bundle was observed there.

The parent retained current metadata showing that Hanlin's repository is public. This assessment does not propose dispatching the unchanged producer or uploading any rebuilt third-party/native archive. The existing native job retains output through its artifact step; any future producer route requires a separate artifact-custody and licensing/distribution disposition first. Product, device, source-to-binary equivalence, and distribution acceptance remain false.

The assessment and raw official metadata are the only new deliverables. The original workflow and all measured sources remain unchanged.
