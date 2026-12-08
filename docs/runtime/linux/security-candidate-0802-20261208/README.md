# Actual 0802 binary security scan — 8 December 2026

The actual SwiptermKit candidate **0.2.2026120802**, package revision **9b6bfa2dd81067757c0c2b771ced948a5cda1ec6**, was independently scanned as a binary. The scan completed with findings. **Security and distribution acceptance remain false.** This scan used the new executable; it did not inherit a result from 0801.

## Input and execution

The input is the exact 34,995,064-byte candidate executable with SHA256 **f6ffe64bdfcfffe370dde44a392b14484123f9b9cedd02eb86a91932dd8de5ff**. Its successful functional execution is documented separately in the candidate probe evidence. This analysis did not rebuild or execute it.

The already verified govulncheck v1.10.0 scanner was reused without recompilation. Its 15,205,426-byte executable has SHA256 **b121fa7427827d022ae17df1968891a3afb165096fab99992c979ecea2a5cc15**. The separate analysis Go metadata reader has SHA256 **d4f87582b3289f95d5913feeda16a0682e6ec9ac37b48a600b32b00fb58b1b81** and does not change the candidate's embedded Go version.

The retained commands ran at 12:46:34 UTC with private analysis storage and low scheduling priority. The actual embedded build metadata reports **Go 1.26.8** and **sing-tun v0.9.7-0.20261208115507-8bea429fe24d**. The binary scan took approximately 0.406 seconds and exited 0. In this JSON invocation, exit 0 is not security clearance; findings are reported in the message stream.

## Findings and limits

| Strongest scanner evidence | Distinct advisory identifiers |
|---|---:|
| Function symbol present | 11 |
| Package present | 1 |
| Module version only | 4 |
| Total | **16** |

The **841 finding messages** collapse to 16 identifiers. They are not 841 separate vulnerabilities. Symbol presence does not establish application call reachability, exploit preconditions, or exploitation.

The function-symbol identifiers are GO-2026-6603, GO-2026-6605, GO-2026-6607, GO-2026-6608, GO-2026-6610, GO-2026-6611, GO-2026-6612, GO-2026-6613, GO-2026-6617, GO-2026-6809 and GO-2026-6859. GO-2026-6609 is at package level. GO-2026-6599, GO-2026-6600, GO-2026-6860 and GO-2026-6866 are at module-version level. The exact traces and symbol examples are retained.

The scanner reports https://vuln.go.dev with database last-modified **2026-12-04T21:12:45Z**. The earlier advisory assessment separately queried current OSV records and compared affected semantics for these same identifiers. This scan preserves its actual database timestamp and does not claim a complete current vulnerability inventory. The rootfs, bootstrap tools, non-Go native code and complete application attack surface remain distinct review scopes.

## Retained evidence

- assessment.json records input and scanner identities, exact commands, timestamps, findings and false acceptance flags.
- govulncheck-binary.stdout.gz retains the original JSON stream: **991,163 uncompressed bytes**, SHA256 **bcec297993e64b6bcf426160bafc84c389ece7beef1d7e1f02c1d98a2aaba8b4**.
- The adjacent JSON command receipts, stdout and stderr retain actual execution results.
- go-build-info.stdout retains the candidate's embedded module metadata.
- retained-output-verification.json records an independent parse and hash check of the retained bytes, with no second scan or engine execution.
- manifest.json hashes all retained report payloads.

No production provider, existing runtime, rootfs, original dependency pin, routing policy or release configuration was changed.
