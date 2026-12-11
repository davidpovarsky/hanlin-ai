# Wintun source-selection scope — 2026-12-08

**The exact original sources support excluding Wintun's Windows implementation and DLL embed directives from the original Apple build targets.** This is a source-selection finding. Independent absence of Wintun bytes or symbols in every shipped framework slice has not been established, and redistribution of the complete source/module ZIP remains a separate question.

Conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`. This commit retains an already completed read-only review. It does not rerun the Go-module license audit, compiler, native runtime, benchmark, or package selector.

## Exact source chain

The [root-24 license inventory](../go-license-review-20261208.md) authenticated the retained source archives against the producer pins, independently recomputing the Go module content hashes. This report reuses that evidence at commit `2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374`, manifest SHA-256 `d3f753e15b8bada0f54eef28135f5d9cbd313c3a120b68364f591e7265e10548`.

| Source | Exact identity | Retained evidence |
| --- | --- | --- |
| sing-tun | `v0.9.7-0.20261204115249-8b7d7d5de8e8`; ZIP SHA-256 `feea87266a66f16ca177d95760113dc8b272dfd72be87953824ae30707944ced`; 1,370,913 bytes | 17 Wintun Go files, direct importer, and original README under `sing-tun/` |
| gomobile | `v0.1.13`; ZIP SHA-256 `7f188ea14db951a0fb68db1d727248cc7bf9e705689cedebaa916a4880029b6e`; 295,211 bytes | Original platform environment, build flags, bind configuration and Apple archive builder under `gomobile/cmd/gomobile/` |
| Swipterm producer | Commit `05619decd1b7af167232d589cbd9081931d2ad51`; source archive SHA-256 `edf7f4400c08f1c0c7d0c1719057ee2dc0d4d5a48ec18d77997e1032d251f02c` | `producer/main.go`, SHA-256 `afd68996621dba1ac11a09b74a2a88194ad83e66297fb8f9e50c631856f95d9d` |
| Actual CI2 producer log | Run `48047989349`, artifact `16164075534` | `producer/producer.log`, SHA-256 `9f33360ad3f1d434f88b99e2032cfb24a07c31f7863db7a3826f8d7a48bfdd41` |
| Existing R5 binary metadata | Go `1.26.8`, darwin/arm64, c-archive, `-tags=macos` | `poc-go-build-info.stdout`, SHA-256 `fa8743dee305808bc0cc45a70349442613d25f4414c386bf78250ebf91792509` |

The CI2 artifacts remain in `/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native`. Copies retained here preserve the original source bytes and attribution. The DLL binaries themselves were not copied again; their four exact hashes and unresolved provenance/license status remain in the earlier root-24 inventory.

## Selection evidence

The only direct import of `github.com/sagernet/sing-tun/internal/wintun` observed across the module's 239 Go source files is in `tun_windows.go`, SHA-256 `cafca8fa9183ec4cbfce271555721ca2649348cce1eca78829aee191caeeb301`. All 17 Go files beneath `internal/wintun` require Windows: thirteen through recognized `_windows.go` or `_windows_GOARCH.go` filenames, and four through explicit Boolean constraints combining `windows` with the supported architecture pairs. The `*_windows_32.go` and `*_windows_64.go` files rely on those explicit constraints; `32` and `64` are not Go architecture names.

All four `go:embed` directives found in the complete module are in `dll_windows_386.go`, `dll_windows_amd64.go`, `dll_windows_arm.go`, and `dll_windows_arm64.go`. Each embeds only its corresponding DLL. No cross-platform wildcard embed was observed. The enclosing loader and memory-module code also require Windows and use Windows APIs.

The [official Go build documentation](https://pkg.go.dev/cmd/go#hdr-Build_constraints) defines the implicit operating-system/architecture filename constraints, additional explicit tags, and the iOS-to-Darwin compatibility rule. The [official embed documentation](https://pkg.go.dev/embed) explains how a selected source file declares embedded content. Applying those rules to the original sources yields the following inference:

| Original gomobile target | GOOS / GOARCH | Platform tags | Wintun source selection |
| --- | --- | --- | --- |
| `ios/arm64` | `ios` / `arm64` | `ios` | Windows constraints unsatisfied |
| `iossimulator/arm64` | `ios` / `arm64` | `ios`, `iossimulator` | Windows constraints unsatisfied |
| `macos/arm64` | `darwin` / `arm64` | `macos` | Windows constraints unsatisfied |

The producer binds `./libswipterm` with exactly those three targets and does not request additional Windows tags. Original gomobile `env.go`, SHA-256 `ab67b7034f5a63036a653e9e07a2132a49a54c216b434a54853c62dcfefd14f7`, supplies the GOOS/GOARCH and platform-tag values. `bind_iosapp.go` builds the selected generated package as a c-archive. This reasoning depends on the original source, target settings and normal Go selection rules; it is not a claim about arbitrary alternate build commands or modified sources.

## Binary evidence and distribution limits

The actual R5 metadata confirms a Darwin/arm64 c-archive with the macOS tag and shows that the **sing-tun module is present**. Module presence does not mean every file in the module is linked. Conversely, module metadata is not a per-file selection list or proof that particular DLL bytes or symbols are absent. The retained CI log includes Darwin-specific package compilation and the three Apple output paths, but a verbose compilation log is not an exhaustive independent binary-content proof. No all-slice binary-absence result is claimed.

The exact module ZIP still contains four Wintun DLLs. Its README declares version 0.14.1; this review did not independently match those binaries to the official Wintun distribution, authenticate their signatures, reconstruct them, or determine the applicable binary redistribution terms. MIT headers in the Go wrapper files are not treated as proof that those headers license the DLLs. Excluding the Windows code from an Apple build does not remove the DLLs from a corresponding-source or complete-module archive that may later be distributed.

The remaining evidence must follow the intended deliverable: target-selected files/embeds or a suitable binary inspection for each actual distributed slice, and a separately reviewed source-bundle manifest plus DLL provenance/notices if the full ZIP is redistributed. This report does not mark the overall license, security, source-bundle, physical-device or product-distribution gates as passed.

`assessment.json` contains the exact source identities and scope flags. `manifest.json` binds each retained file and this report. Final retention verification compares the manifest to committed Git blobs; no existing runtime, workflow, source archive, or other agent's file is modified.
