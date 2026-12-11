# Original Swipterm update and rollback: executed fixture proof

**EXECUTED_PASS for the exact 0801 → 0804 → 0801 fixture sequence.** A preceding original all-phase probe passed all 12 checks on the same already-built 0804 executable. The single attempt ran on Mac1 from 13:48:01.211 to 13:48:52.512 UTC on December 8, 2026: **51.301 seconds total**, including both consumer builds. There was no retry, second candidate build, automatic fallback or engine replay.

This is an internal original-runtime feasibility result. It does not admit Hanlin product integration, arbitrary application data migrations, production crash recovery, physical devices, source reproducibility, licensing, distribution or general security.

## Exactly what ran

| Step | Exact original package | Result | Measured command duration |
| --- | --- | --- | --- |
| Canonical all-phase workload | 0804, `12384d711b95fce50da5ec43acba78e3be45c0b6` | 12 / 12 checks passed | 2.829 s |
| Create generation-one fixture and export | 0801, `3ddefa0506f162e45c7191497f959726c9530334` | Passed | 1.384 s |
| Import, verify old data, update once and export | The same 0804 executable | Passed | 1.099 s |
| Import updated data with old engine; then offline prior restore | The same 0801 executable | Passed | 0.755 s |

**Boot accounting: one canonical 0804 boot + three rehearsal boots = four total.** The final prior-snapshot restore used the original builder/static read APIs without another runtime boot. Each boot had a new owned root. The 19 fixture-phase rows passed. Durations are raw execution observations, not a controlled performance comparison.

The fixture includes a Hebrew filename, multilingual UTF-8 text, binary bytes including NUL and 0xff, an explicit update counter `0` → `1`, changed file permissions, root ownership, directory mode 0750, and a symlink. The old engine read generation two after the new engine exported it. A separate offline import restored all generation-one bytes from the retained before-update snapshot. Read-only inspection of both archives independently matched the four fixture hashes, permissions/ownership and symlink target.

## Exact source and input binding

The executed controller source is commit `7d3fe2d8068a13476256ff5cb82277572e157d56`; the original tracked Package.swift pin is unchanged. The new explicit rehearsal branch was appended to the existing POC. Removing only its dispatch and extension reproduces the earlier all/prepare/benchmark/soak source hash exactly (`39578ad71a5603e96264c36c26ca596d4c8b2350adc5d34af952e45ac37c7ad9`). No upstream engine was edited.

Both original framework ZIP pairs were authenticated before either build. SwiftPM used the prequalified private cache for all four archives; the untouched official manifests enforced their checksums, and the existing identity validator compared every consumed archive member. The 0804 refs and release asset metadata were checked immediately before and after the canonical native run. Its independent input-qualification receipt is retained separately.

The builds used Xcode 27.0 / Swift 6.4 on macOS 27.0 arm64, private caches and two compiler jobs. Build deadlines were 180 seconds each, native phase deadlines 60 seconds each, and the outer deadline 900 seconds. Every native phase explicitly disabled JIT. The 18 focused controller controls passed before dispatch; the earlier 17-control 0802 planning receipt is preserved and has no native execution attached.

## Evidence and immutable snapshots

- [Existing-schema 0804 POC summary](candidate-0804-poc-summary.json): actual 12 checks, consumed package and binary identities, source hashes, and false full-admission flags. SHA256 `cdfdfbb083da172a4c1b927e59732f39ec031c4e5e8542f6d808a2e51270e554`.
- [Actual rehearsal summary](raw/phases/rehearsal-summary.json): three state phases, exact inputs, outputs and raw command receipts. SHA256 `ef1459a7d7e6b48098d4039c9e8b4906a41a4f6f97b77a9c8f5b947446bb719a`.
- [Raw evidence manifest](raw-evidence-manifest.json): all 68 text receipts/logs are explicitly tracked, including ignored log extensions.
- [Read-only snapshot inspection](snapshot-inspection.json): fixture bytes, permissions, ownership and symlink metadata from the original exported archives.
- [Execution design and limits](REHEARSAL.md), [active 0804 specification](rehearsal-spec-0804.json), and [18-control receipt](controller-tests-0804.json).

| Snapshot | Bytes | SHA256 |
| --- | ---: | --- |
| Before update | 4,068,453 | `b05d3983035736209205f3c967b9e792bd6018fc34922dc2b789d728917c3ec7` |
| After update | 4,068,570 | `d226c91dd133647e271dad9b964d1fdf0a44e431f9756152eb72559e7958e7ec` |

| Executed consumer | Bytes | SHA256 |
| --- | ---: | --- |
| 0801 | 35,107,080 | `15ca18779e566c2f235f58dbcf0148e0b1444a9a5a39c8366e1565024fec81e8` |
| 0804 | 35,142,200 | `31a00e9df8a1fee8b842acebdd2709930d4d3d0b10420211f7b750560470f75b` |

## Closed local archive

The metadata-preserving closed ZIP is documented in [archive-closure.json](archive-closure.json). It is **157,302,379 bytes**, SHA256 `7b27794c30330318b7c6a35963712b467aaa73f85fa23f7d1a33552542559e2a`. Full ZIP CRC validation and SHA checks for all 93 manifested payloads passed. It contains both actual executables, all four original ZIPs, source Git archives, the exact Alpine fixture, both snapshots and raw evidence. Its 117 members expand to 201,782,914 bytes.

Local path: `/Users/m1/builds/hanlin-linux-rollback-ff770f81/closed-update-rollback-7d3fe2d80.zip`. The workspace remains pinned. No upload or remote restore was performed by this lane. The final closure JSON and this index are later Git receipts; the archive already contains the full executed raw evidence and REHEARSAL.md.
