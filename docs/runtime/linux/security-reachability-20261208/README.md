# Actual R5 binary advisory assessment — 2026-12-08

Owner: `[SUBAGENT] /root/quality_upstream`; conversation
`conv-ff770f81be75451e8b0afb40f1d7e7da`.

**The actual binary scan completed and identified 16 unique advisory IDs: 11 with
function-symbol evidence, one with package evidence, and four with module-version
evidence only. Security acceptance remains false.** Symbol presence does not
establish caller reachability or exploitation. No original producer pin changed,
and the POC executable was inspected without being executed.

## Exact inspected input and method

The inspected file was the closed, previously restored R5 native macOS POC:

- Executable: `HanlinLinuxUpstreamPOC`, 34,875,528 bytes.
- SHA-256: `f73afd202aef70099c6f6dc18f90058ed0e75dfe5529a680cbb0083093ef563a`.
- Closed archive SHA-256:
  `22569f11eedce5ecd607a69763d99e2871c847d6b8ede364b6685e989fe8cb22`.
- Archive member:
  `closed-canonical-poc-414127e4b/bin/HanlinLinuxUpstreamPOC`.

`poc-go-build-info.stdout` recovered original **Go 1.26.8**, `-buildmode=c-archive`,
`-tags=macos`, `GOOS=darwin`, `GOARCH=arm64` and eight dependency modules from the
actual combined Swift/Go Mach-O. The main module is marked `(devel)`; its source
provenance is known separately, but the scanner cannot infer a released main-module
vulnerability version from that marker. This observation is specific to the R5
published-framework consumer. It is not evidence for differently rebuilt CI
executables or for another Apple slice.

The analysis used official
[`govulncheck v1.10.0`](https://github.com/golang/vuln/tree/ef4cb2f7cae47fe3e21fc596455f694951867b29),
immutable commit `ef4cb2f7cae47fe3e21fc596455f694951867b29`, built in a separate
private workspace using Go **1.27.4**. The latter archive's 68,231,011 bytes and
SHA-256 `91a44a2b8a716600ad94a4f143e156116620db8828086a6e3602291be9bd0bb4`
matched the retained official [Go download manifest](https://go.dev/dl/?mode=json).
The scanner's module proxy origin, Go checksums, archive hash, executable hash
and build information are retained. This analysis toolchain did not replace the
runtime's original Go 1.26.8.

The actual command was `govulncheck -mode=binary -format=json` against the verified
copy. Per the
[pinned tool's documentation](https://github.com/golang/vuln/blob/ef4cb2f7cae47fe3e21fc596455f694951867b29/cmd/govulncheck/doc.go),
binary mode examines symbols and cannot provide source call stacks. JSON mode
returns zero even when it reports vulnerabilities. Accordingly, command success
is recorded as completion of an analysis, never as a clean security result.

## Findings by strongest observed evidence

All IDs below are prefixed `GO-2026-`. Full details and exact symbol examples are
in `assessment.json`; original raw messages remain available verbatim.

| Evidence in this executable | Advisory IDs | Interpretation |
| --- | --- | --- |
| Function symbols | 6603, 6605, 6607, 6608, 6610, 6611, 6612, 6613, 6617, 6809, 6859 | Reported vulnerable-function symbols occur in the binary; caller reachability remains unproven |
| Package only | 6609 | `net/http` is represented, without a reported matching function symbol for this advisory |
| Module version only | 6599, 6600, 6860, 6866 | Affected standard-library or x/net version is represented; no affected package/function finding was emitted |

The raw stream contains 841 finding messages because the scanner emits multiple
levels and symbols for an advisory. There are **16 unique reported IDs**, not 841
separate vulnerabilities. Function examples include `net/http.Client.Do`,
`crypto/tls.Conn.Write`, `net/textproto.Reader.ReadMIMEHeader` and
`crypto/x509.Certificate.Verify`. These examples are symbols reported by the
scanner; they do not establish a specific attack path through Hanlin or the POC.

Sixteen IDs from the coordinator's broader 32-ID version lookup were not reported
by this runtime scan. Thirteen concern the original compiler/build toolchain;
two concern x/mod, which is absent from this runtime's eight-module metadata but
appears in the source and bootstrap graphs. Those build roles remain unassessed
by runtime inspection. The remaining ID, 6604, explicitly scopes its affected
imports to Windows; the inspected executable records Darwin. None of these
distinctions closes other platforms or source/build-tool obligations.

## Database snapshot comparison

The scanner reports its Go database snapshot as **2026-12-04 21:12:45 UTC**.
The coordinator's retained OSV records have newer per-record modification dates,
including December 8. Raw JSON is not byte-identical, and both timestamps are
preserved. An offline comparison verified that the relevant **package identities,
version ranges, imports, OS/architecture constraints and symbol lists are equal
for all 16 runtime-reported IDs**. Metadata fields such as modification timestamps
and additional attribution differ. No repeated OSV API lookup was performed.

The original input/summary hashes are retained in `execution.json` and
`assessment.json`. The original records remain under
`../security-advisory-20261208/`; this lane does not replace the coordinator's
broader advisory ledger.

## Exact fixed versions in the retained advisory ranges

These are upstream advisory fixes for the exact installed versions, not changes
to the original producer or a blanket recommendation to update it without the
existing source, license, compatibility and regression gates. The JSON mapping
contains one row for every one of the original 32 IDs, including applicable
module/version pairs and current-record hashes.

| Installed component | IDs (all `GO-2026-`) | Fixed version for that installed range |
| --- | --- | --- |
| Go standard library 1.26.8 | 6599, 6600, 6603, 6604, 6605, 6607, 6608, 6609, 6610, 6611, 6612, 6613, 6617 | 1.26.9 |
| Go standard library 1.26.8 | 6809 | 1.26.10 |
| Go standard library 1.26.8 | 6859 | 1.26.11 |
| Original Go build toolchain 1.26.8 | 6601, 6602 | 1.26.9 |
| Original Go build toolchain 1.26.8 | 6848–6858 inclusive | 1.26.11 |
| x/net 0.57.0 | 6603, 6610, 6611, 6612, 6617 | 0.60.0 |
| x/net 0.57.0 | 6860, 6866 | 0.62.0 |
| x/mod 0.31.0 and bootstrap x/mod 0.27.0 | 6179, 6180 | 0.40.0 |

## Raw evidence, failures and resource accounting

`execution.json` binds the input bytes, analysis tool provenance, actual command
receipts and non-acceptance flags. Each command has stdout, stderr, elapsed/resource
output and a JSON receipt. The 991,163-byte scanner stdout is delivered as
`govulncheck-binary.stdout.gz`; `raw-output-storage.json` verifies the exact
round trip and original SHA-256
`ef1a6b7b125ec82e2aeda800e46e9c3a8da5e54512a6451f84ad62abf509d5d2`.
`summarize-binary-review.py` can consume the raw or compressed file and the original
retained OSV records without network requests or executable execution.

The first attempt safely rejected the official Go tarball's root `go` directory.
Its error receipt and exact prior audit script are preserved. The correction
permits only that expected root directory while preserving the bounds and path/type
checks. The already hash-verified download was reused; no POC execution or producer
build occurred in that failed attempt.

The scanner compilation ran at nice priority 10 with `GOMAXPROCS=2` and `-p=2`:
**11:58:28.737572–11:58:39.455257 UTC**, 10.718 seconds, maximum recorded RSS
274,415,616 bytes and zero swaps. The binary scan ran
**11:58:40.177204–11:58:40.682564 UTC**, maximum recorded RSS 36,913,152 bytes.
These exact windows were sent to the owner of the simultaneous native stability
soak so its evidence can disclose concurrent host activity. No comparative
performance claim uses this audit.

No source call graph, exploit test, new functional POC run, product integration,
physical-device validation or distribution admission was performed here. Kernel,
rootfs, C/C++, Apple-platform, toolchain-exposure and application-permission
obligations remain separate. The next useful evidence is analysis of a separately
retained source-built executable and, when the exact generated original Go inputs
are available, target-correct source call-graph assessment through the existing
producer workflow.
