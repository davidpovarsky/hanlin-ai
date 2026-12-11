# Original 0804 Go source-call reachability

## Result

One actual invocation of the existing authenticated govulncheck v1.10.0 completed on the unchanged original producer 3e36254af48c34214e739f5b5a0c09ae220a49ca (package 12384d711b95fce50da5ec43acba78e3be45c0b6), using original Go1.26.8, Darwin arm64, the macos tag and CGo enabled. The only analysis root was github.com/swipt-automation/SwiptermKit/libswipterm. The exact recorded database modification time was 2026-12-04T21:12:45Z.

The scan produced **383 conservative source function-trace events across 11 advisory IDs**, plus **2 advisory IDs with imported-package evidence only** and **4 with module-version evidence only**. There are 17 distinct matched IDs in total. The 231 OSV records in the raw response include unmatched records and must not be counted as 231 applicable vulnerabilities. Duplicate module/package/function events total 429; they are not 429 separate issues.

This is positive static call-path evidence, not an exploit demonstration or a security clearance. Every function trace terminates at a library entry root selected by govulncheck. These roots include exported methods of internal types and initialization; they do not establish which Swift or Hanlin user action invokes the path. Interface/function-value analysis is conservative, while reflection, unsafe and dynamic behavior limit coverage. Swift, C, VMM, Linux, rootfs and physical devices are outside this scan.

The command's JSON exit status was zero and stderr was empty. In JSON mode, successful command completion does not mean the code is vulnerability-free. Security, product admission and distribution remain false.

## Observed advisory levels

The table shows the highest level reported for each ID. Standard-library fixed versions and x/net fixed versions are both retained where the advisory spans modules; their exact module-to-version mappings remain in the raw finding records.

| Advisory | Highest observed level | Function trace events | Fixed versions reported |
| --- | --- | ---: | --- |
| [GO-2026-6599](https://pkg.go.dev/vuln/GO-2026-6599) | Module version only | 0 | v1.26.9 |
| [GO-2026-6600](https://pkg.go.dev/vuln/GO-2026-6600) | Module version only | 0 | v1.26.9 |
| [GO-2026-6603](https://pkg.go.dev/vuln/GO-2026-6603) | Conservative Go call trace | 82 | v0.60.0, v1.26.9 |
| [GO-2026-6604](https://pkg.go.dev/vuln/GO-2026-6604) | Imported package only | 0 | v1.26.9 |
| [GO-2026-6605](https://pkg.go.dev/vuln/GO-2026-6605) | Conservative Go call trace | 1 | v1.26.9 |
| [GO-2026-6607](https://pkg.go.dev/vuln/GO-2026-6607) | Conservative Go call trace | 4 | v1.26.9 |
| [GO-2026-6608](https://pkg.go.dev/vuln/GO-2026-6608) | Conservative Go call trace | 1 | v1.26.9 |
| [GO-2026-6609](https://pkg.go.dev/vuln/GO-2026-6609) | Imported package only | 0 | v1.26.9 |
| [GO-2026-6610](https://pkg.go.dev/vuln/GO-2026-6610) | Conservative Go call trace | 2 | v0.60.0, v1.26.9 |
| [GO-2026-6611](https://pkg.go.dev/vuln/GO-2026-6611) | Conservative Go call trace | 82 | v0.60.0, v1.26.9 |
| [GO-2026-6612](https://pkg.go.dev/vuln/GO-2026-6612) | Conservative Go call trace | 82 | v0.60.0, v1.26.9 |
| [GO-2026-6613](https://pkg.go.dev/vuln/GO-2026-6613) | Conservative Go call trace | 23 | v1.26.9 |
| [GO-2026-6617](https://pkg.go.dev/vuln/GO-2026-6617) | Conservative Go call trace | 82 | v0.60.0, v1.26.9 |
| [GO-2026-6809](https://pkg.go.dev/vuln/GO-2026-6809) | Conservative Go call trace | 1 | v1.26.10 |
| [GO-2026-6859](https://pkg.go.dev/vuln/GO-2026-6859) | Conservative Go call trace | 23 | v1.26.11 |
| [GO-2026-6860](https://pkg.go.dev/vuln/GO-2026-6860) | Module version only | 0 | v0.62.0 |
| [GO-2026-6866](https://pkg.go.dev/vuln/GO-2026-6866) | Module version only | 0 | v0.62.0 |

Two short actual paths are HTTPRequest.Execute -> net/http.(*Client).Do for GO-2026-6605 and GO-2026-6610, and NewHTTPRequest -> net/http.NewRequestWithContext for GO-2026-6859. These are recorded scanner paths through advisory-listed symbols; the advisory preconditions and actual application exposure still require review. GO-2026-6604 is Windows-specific in the retained advisory summary and has imported-package evidence only in this Darwin analysis. No Darwin exploitation is inferred.

## Actual inputs and provenance

The scanner executable SHA-256 is b121fa7427827d022ae17df1968891a3afb165096fab99992c979ecea2a5cc15. It is the existing official golang.org/x/vuln v1.10.0 build already authenticated in the earlier security-review lane, not a newly compiled scanner. The Go toolchain used to load and analyze source is the original Go1.26.8, independently of the Go1.27.4 that compiled the scanner.

All tracked original source files remained byte-identical. A separate read-only closeout rehashed all 24 staged dependency archives and compared every actual extracted file from the seven modules in the scanner SBOM against authenticated ZIP members: 22,897,234 bytes. Their recomputed Go h1 values match the unchanged original go.sum and actual module-cache identities. The current sing-tun 8bea429 dependency is bound explicitly, not replaced with the older 0801 version. The source/notice binding reuses prior exact archive reviews and makes no new legal approval.

There was no standalone build/macosx/libvmm.a in the fresh source checkout, no CGo-off workaround, no generated stub, no VMM build and no retry. Actual source loading and call analysis nevertheless completed. This confirms that the missing native archive was not a source-loader blocker for this exact configuration; it does not establish that a final native link could succeed without its inputs. PLAN.md records the audited original Go/packages/CGo code path and header prerequisites.

Primary source: https://github.com/swipt-automation/SwiptermKit/tree/3e36254af48c34214e739f5b5a0c09ae220a49ca/libswipterm . Tool source: https://go.googlesource.com/vuln at ef4cb2f7cae47fe3e21fc596455f694951867b29. Advisory links in the table correspond to the exact records retained in run/matched-advisory-records.json.

## Bounds and measurements

The actual scanner command ran at 14:45:08.283–14:45:12.891 UTC on 2026-12-08, taking 4.61 seconds by the wrapper (4.52 real / 3.34 user / 0.73 system from /usr/bin/time). Maximum RSS reported by /usr/bin/time was 1,070,891,008 bytes; sampled aggregate owned RSS peaked at 1,056,473,088 bytes. Three samples showed 68% free memory, at least 14,157,135,872 bytes free disk and no resource-bound violation. The time receipt reported zero swaps. These are analyzer resource observations, not engine benchmarks.

The same-owner private Go1.26.8 caches were reused sequentially after the inspector evidence was closed. The command used nice19, one Go worker, a 360-second total budget, a 3 GiB owned RSS cap, a 2 GiB combined source/cache allocation cap and a 6 GiB live free-disk floor. The owned-process watchdog was reused from the reviewed original controller. No unrelated process was terminated. The subsequently owned original0804 producer began at 14:48:02.587 UTC, after this scan finished, so the actual execution windows did not overlap.

## Retention and remaining gate

run/govulncheck-source.stdout.json.gz preserves the full original JSON stream; decompression yields exactly 1,426,342 bytes with SHA-256 afe6304b1ede81ddeecd5348d19e8bcde39bdf8098976205fa5c1cf9184b9093. Raw configuration, SBOM, findings, call traces, source hashes, toolchain checks, environment, stdout/stderr, resource samples and the tool result are retained alongside the derived assessment. No scanner invocation was repeated during classification or source/notice binding.

The closed private bundle records its own member and container hashes. It includes original source, the selected dependency archives, the reused scanner executable and its original source/license, plus all raw receipts. The original Go toolchain archive is referenced by its existing authenticated hash instead of duplicated. This lane performed no archive upload.

The source call paths require upstream remediation or a documented advisory/precondition assessment before product security admission. The observation does not upgrade any licensing, application integration, physical-device, rollback or release gate.
