# Original 0804 source-call reachability: frozen execution plan

This is one source-mode continuation of the existing pinned govulncheck security review, using its already authenticated v1.10.0 executable. It does not install or compile a second scanner, modify upstream, rebuild VMM, or create a new updater/service. The previous binary scans established symbol presence; this phase asks the same tool for conservative call traces rooted at the original Go library's public API.

The target is exactly producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, package `12384d711b95fce50da5ec43acba78e3be45c0b6`, pattern `./libswipterm`, Darwin arm64, tag `macos`, CGO_ENABLED=1 and original Go1.26.8 on PATH. Test packages and unrelated producer/guest programs are excluded. The original gomobile macos/arm64 flags are applied: installed macosx SDK, -fembed-bitcode, -mmacosx-version-min=14.0 and -arch arm64. Installed Xcode/clang/SDK identity is captured; no equivalence to the hosted producer's Apple SDK is asserted.

The source checkout is a new, owned detached worktree of the exact original commit. All tracked file hashes and clean status are recorded before and after. Original headers are used verbatim. The existing inspector's private Go1.26.8 module/build caches are reused by the same owner only after that component run and its independent source closeout were closed. Original go.mod/go.sum remain readonly in practice through -mod=readonly; dependency fetching and toolchain switching are disabled. Only the existing scanner's public vulnerability database queries are permitted.

## Source loading versus native linking

The audited govulncheck v1.10.0 adds NeedModule, NeedName, NeedDeps, NeedImports, NeedSyntax, NeedTypes and NeedTypesInfo. It does not request NeedExportFile. Its pinned x/tools v0.53.0 derives go list flags `-compiled=true -export=false -deps=true -test=false`. Go1.26.8 may run CGo, compile generated C files and try a dynamic-import link probe before returning compiled Go source paths. The dynamic-import probe explicitly records `dynimportfail` and returns no error when that probe's link fails. This is distinct from final executable linking.

Accordingly, the missing standalone build/macosx/libvmm.a is recorded as an input observation, not assumed to be a hard source-loader blocker. The original network.h includes original swipterm.h; their remaining includes are standard C/SDK headers. Neither header requires the generated Arm instruction tables or Linux kernel build output. An actual loading failure, if encountered, will be retained without stubs, fake CGo, CGo-off, an engine edit, a VMM rebuild or an automatic retry.

Audited primary source hashes:

| Source | SHA-256 |
| --- | --- |
| govulncheck internal/vulncheck/packages.go | e2f0e8abca3cd9166060af82118040c1870c1b4c530a8b2606cf6ad7ef38f33a |
| govulncheck internal/vulncheck/entries.go | 02b11336919ae6f876f3a6de974cd60d693a2083887163bb82921871acf707b9 |
| govulncheck internal/scan/source.go | 9ca1df91a24d5a609a5c13152f9a0674f32ddfff501a0f7579f2264bbd87b5a5 |
| x/tools v0.53.0 go/packages/packages.go | ee91efa0ce5dd10a41be961f9953088e5c57b73b8c489355d1a2fa82b2e41f42 |
| x/tools v0.53.0 go/packages/golist.go | 15d0e1a08a2f927818d2ad644e6b658d3d3919efa7d6dd5721d5631db7588e88 |
| Go1.26.8 cmd/go/internal/work/action.go | 7a5819d218710e08a059946c9b0888d15d38724188b705d56ab8118254bab60b |
| Go1.26.8 cmd/go/internal/work/exec.go | 30fe3b86e9281eeb360b0b9c8620d226c46b6ea8da63c7c62d49d23f42a1da8a |
| Original internal/vmm/network.go | 84b8cb31f24d5f9de04e1f68c2aab5cca4dbd50adc422d45ef9bedad96cf0dcf |
| Original VMM/host/network.h | a873598626a1c3ab41ca070299695d1980696396bb7a3241ba3f340f69dba163 |
| Original VMM/include/CSwiptermKit/swipterm.h | 24e6ed4aabdea14de41a9ed570c226478729698098a163766765fd33e1a090d0 |
| Original gomobile v0.1.13 cmd/gomobile/env.go | ab67b7034f5a63036a653e9e07a2132a49a54c216b434a54853c62dcfefd14f7 |

The scanner source is official golang.org/x/vuln v1.10.0, origin https://go.googlesource.com/vuln, commit ef4cb2f7cae47fe3e21fc596455f694951867b29. The original library source is https://github.com/swipt-automation/SwiptermKit/tree/3e36254af48c34214e739f5b5a0c09ae220a49ca/libswipterm.

## Bounds and interpretation

The existing reviewed descendant/process-group watchdog is reused, with nice19, one Go worker, a 360-second total execution budget, 3 GiB aggregate owned RSS cap, 2 GiB combined owned source and reused-cache allocation cap, and 6 GiB live free-disk floor. Fresh admission requires measured memory and room for the phase, the separately owned local native producer, and an OS margin. It does not require idle CPUs or absence of another compiler. Only owned process identities may be terminated on a bound violation.

The scanner's JSON exit status alone is not a security pass. Raw configuration, database date, SBOM, findings, traces, stderr and resource observations must be interpreted and retained. Library entry roots are exported functions/methods and initialization, so a reported trace is a possible Go call path. This does not establish actual application invocation, attacker control, exploitability, Swift/C/VMM/Linux coverage, device acceptance, or legal/distribution clearance. Dynamic, reflection and unsafe behavior limit static analysis. A missing trace is not proof of safety.
