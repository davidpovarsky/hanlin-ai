## Purpose

Advance the original SwiptermKit admission work for Hanlin AI and Hanlin MiniApps through the existing POC and upstream maintenance pipeline. This draft preserves all existing engines and runtime infrastructure. Product registration and distribution remain gated by the MASTER acceptance requirements.

[MASTER](https://app.asana.com/0/0/1221274717260888) · Execution conversation `conv-ff770f81be75451e8b0afb40f1d7e7da`

## Changes

- Retains the official `0.2.2026120804` candidate, package `12384d711b95fce50da5ec43acba78e3be45c0b6` and original producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, with source, kernel, rootfs, framework, signature and hash evidence. No engine rewrite or detached upstream fork is introduced.
- Extends the original standalone POC with bounded lifecycle, VMM, pairing, package compatibility and measurement fixtures. The ordinary package path uses original APK queries, strict transaction simulation, authenticated repository indexes, original payload verification and offline installation.
- Adds a finite R6 fetch identity guard for the original APK nonrecursive selector. Before emitting bare package names, it binds the actual solver's 40 selected packages to both complete authenticated indexes, unique direct candidates, exact versions, architecture, control checksums, URLs and sizes. It also captures repository and empty configuration bytes immediately before fetch. The sole alternate provided name is excluded according to the original selector source.
- Extends the existing `check-runtime-dependency-updates.yml` workflow with `linux-poc-controls`. The operation requires 183 controls across four existing commands and explicitly captures all 39 required inputs, including the new fetch binding. Missing inputs, skipped tests, insufficient counts, failed commands and source drift fail the receipt.

## Actual evidence

| Work | Observed result | Scope |
| --- | --- | --- |
| Published 0804 canonical native POC | 12 checks passed | Standalone private macOS workload |
| Original 0804 local producer and rebuilt consumer | Producer completed; consumer 12/12 passed | The separate hosted Apple job acquired no runner and remains failed |
| Original update and rollback fixture | 19 rows passed across 0801 → 0804 → 0801, with four boots | Prior snapshot restored offline; no full-product migration claim |
| Original VMM and pairing fixtures | VMM 12/12 and pairing 8/8 passed | Bounded macOS fixtures |
| Native/VMM measurements | 70 invocations passed with raw samples retained | Different kernels and harnesses; no energy, thermal or automatic-routing acceptance |
| Artifact comparison | All 340 members across six slices examined | Real code, data and relocation differences remain; binary and semantic equivalence are unproven |
| R6 source controls | 11 affected pure controls passed once; 44 methods now in the module | Independent source review closed without a blocking finding; native operation status is recorded separately |
| CI receipt controls | Three affected methods passed once | Synthetic receipt behavior only; the first full hosted 183-control run remains pending |

Historical Simulator, soak, Node coexistence, source-license and security-scan evidence stays bound to its actual source, host and execution. The [evidence index](https://github.com/davidpovarsky/hanlin-ai/blob/d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8/docs/runtime/linux/README.md) preserves those results and their limits.

### Ordinary compatibility

The five actual attempts remain immutable:

1. R1 built and booted, then rejected the original help command's exit 1 because of an incorrect harness expectation.
2. R2 passed CLI and index update, then correctly stopped on changed repository metadata before solving or fetching packages.
3. R3 passed CLI and index admission, then rejected discovery's exit 1 caused by requesting an installed-only field for new packages.
4. R4 built, then failed before guest construction because the phase contained 17 commands while its Swift guard required 16. The author and reviewer omission is retained explicitly.
5. R5 booted the original JIT-disabled guest, passed CLI and index admission, verified 16 installed packages, obtained 56 discovery records and completed strict original add simulation. Its 40-package fetch then returned 40 selection errors after 1.326 seconds. The original source supports a full `name=version` versus bare-name comparison mismatch, before the download loop. Verification, installation and all seven tool fixtures did not run. This is not an observed kernel or network defect.

The [R5 actual result](https://github.com/davidpovarsky/hanlin-ai/blob/d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8/docs/runtime/linux/functional-compatibility-run-r5-20261208/README.md) includes the exact independent review, command/admission bindings, absence of all 10 observed owned PIDs and unchanged original input proof. No automatic retry or pin substitution occurred.

[R6 source](https://github.com/davidpovarsky/hanlin-ai/blob/d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8/docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/README.md) addresses that selector use through the reviewed metadata guard. It preserves 17 fixed commands, five dynamic command identities, six admission gates, original strict simulation, payload verification and installation checks, 11 guest fixtures and existing budgets. Runtime acceptance requires its own actual receipt; earlier results are not transferred.

The one authorized R6 operation, `job_c81fb48d6e58`, completed at 20:04:07 UTC with exit 0 after 116.99 seconds. Its actual summary (SHA-256 `f56957342c9747aec6ec4d28dbeb5fa7621873baf4d08115fa1ef1d05a768716`) records all six gates, 40 downloaded and installed packages, 56 final installed records and all seven ordinary tool fixtures passing. No retry occurred. The complete raw-result closure and independent outcome review are in progress; product, device and distribution gates remain open.

## Current ownership and custody

The 19:42 UTC refresh confirms Kit 0804 and current App160 `b597867b`. MiniApps advanced to `3da0e66a`; its five latest paths have no overlap with this lane. The independent release integration `a1fd228f` has 24 changed paths and no overlap. Eight explicitly inspected original runtime and maintenance contracts remain identical to App160.

The 19:02 UTC Apple device listings contain 12 and 25 simulated devices on the two Macs, with zero physical or unknown-reality entries. Raw device identifiers remain private. No physical-device acceptance is claimed.

Thirteen pending evidence bundles have SHA-verified private copies on both Macs, totaling 2,064,274,939 bytes. The original cloud archive backend still returns quota-related 403 failures. Private replicas are not cloud restore evidence. This publication adds text, source and metadata; native executables and third-party package archives stay private.

## Remaining acceptance

G0 combined-work licensing and corresponding-source obligations; G1 complete source, security, device and ordinary-compatibility acceptance; G2/G3 product adapters and both app consumers; G4 the full engine, energy and device matrix; G5 protected upstream activation; and G6 signed distribution remain open. No Swipterm-enabled TestFlight release is claimed.

A fresh repository names-only check returned all 14 secret names and found neither original upstream activation credential name. Organization/environment inheritance and effective future token permissions were not inspected. No credentials or branch protections were changed.

The final original inventory under pinned Node 24.22.1 and the independent Git path/blob/hash parity check remain pending. The original inventory invokes its monitor loader once. Production provider registration, shipping dependency pins, default routing and unrelated release branches are unchanged.

[Admission ledger](https://github.com/davidpovarsky/hanlin-ai/blob/d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8/docs/runtime/linux/admission-status.json) · [CI183 source and focused evidence](https://github.com/davidpovarsky/hanlin-ai/blob/d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8/docs/runtime/linux/upstream-poc-controls-ci-20261208/compatibility44/README.md)
