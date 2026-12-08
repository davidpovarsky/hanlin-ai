# Original SwiptermKit 0804: immutable source and artifact audit

The selected current campaign is **0.2.2026120804**, package commit `12384d711b95fce50da5ec43acba78e3be45c0b6`, original producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`. The producer is the direct parent of the release package commit. The package tag and binary tag were observed as direct commit objects. No annotated-tag object was mistaken for a commit. The release was published 2026-12-08 at 13:08:39 UTC. Later upstream movement must be recorded separately; this campaign does not follow a mutable ref.

## Authoritative identities

| Input | Exact identity |
|---|---|
| Official release | [0.2.2026120804](https://github.com/swipt-automation/SwiptermKit/releases/tag/0.2.2026120804) |
| Package source | [12384d711b95fce50da5ec43acba78e3be45c0b6](https://github.com/swipt-automation/SwiptermKit/commit/12384d711b95fce50da5ec43acba78e3be45c0b6) |
| Producer source | [3e36254af48c34214e739f5b5a0c09ae220a49ca](https://github.com/swipt-automation/SwiptermKit/commit/3e36254af48c34214e739f5b5a0c09ae220a49ca) |
| Producer Git tree | `12ca369dac7053cf02a4e3cf8c4b7869a688b09f` |
| Package.swift SHA-256 | `442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf` |
| Binary release | [binary.b5c4478e10b3](https://github.com/swipt-automation/SwiptermKit/releases/tag/binary.b5c4478e10b3), release 473751631 |
| LibSwipterm ZIP | 24,422,555 bytes; `696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8` |
| Native kernel ZIP | 30,842,714 bytes; `b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b` |

The independent asset lane downloaded each ZIP once, matched manifest and GitHub API digests, read every member to CRC-checked EOF, and retained member hashes. Its closed receipt is bound by SHA-256 `7a3ba00d34c5f0f12ab663fa5e06186732ebb464736fae21fa54be7638ea34b2`; its closure manifest is `07c2c95e50f6d1cc234fb6701b9bc1b22dd1151618029501c1f3f5503e383c2a`. This audit reused those qualified bytes without downloading them again. Raw asset transport headers remain in that private artifact lane, not copied into this publication-safe source audit.

## Exact source delta

A direct two-commit Git diff from 0802 producer `7a52d5dc55677c5a41e33265e63a30bd2bd986d6` to 0804 producer changes only `internal/netstack/device_pairing.go` and `internal/netstack/handler.go`. Both producers are siblings of 05619; the retained GitHub triple-dot comparison uses their merge base and therefore shows additional baseline changes. The separately retained direct diff identifies the actual 0802-to-0804 delta.

The optional pairing inspector now attaches to TCP destinations at or above port 49152. The forward `RPPairing` signature remains. The reverse signature now requires the full XML prolog plus DOCTYPE; the earlier generic XML/binary-plist alternatives are removed. `blocksDevicePairing` remains disabled by default. This source observation does not establish security effectiveness or claim that known advisories were fixed. Enabled-inspector functional coverage is still a separate obligation.

All 15 inventoried unchanged inputs are bound byte-for-byte against 0802, including Swift runtime/root-image APIs, README/LICENSE, go.mod/go.sum, guest/kernel/native producers, release workflow and Arm table generator. Go remains 1.26.8; the native kernel remains `ace7923618bfcac92416d8a06b207040d9b4451b`; e2fsprogs remains 1.47.4; Arm input remains SHA-256`4dc5da62a5c856d7b1086b895075f54807f821ea21a333049cb0f40f9479cecc`; sing-tun remains `v0.9.7-0.20261208115507-8bea429fe24d`. Existing source/license reviews can be bound by exact unchanged bytes, but a new source build must retain and authenticate its own consumed inputs. Legal/distribution approval remains open. GitHub reports the producer commit signature as verified/valid; this audit does not claim a new independent GPG verification.

## Published binary payload delta

The new whole ZIP hashes differ from 0802. Decompressed ZIP payload comparison finds 4 changed members per ZIP: Info.plist and all 3 Apple static-library slices. The other 39 LibSwipterm members and 30 kernel members are byte-identical. This is a member-payload comparison only. It does not establish Mach-O section equivalence, semantic equivalence, or the cause of any kernel-binary difference.

## Existing source workflow extension

Commit `721fbe8ae797133bcff1d94e62ea88fabffb543b` extends the existing helper and workflow with explicit immutable profiles. `original-0801` remains the default; `original-0804` binds the audited source/package/artifact identities together. Profile selection is retained before upstream checkout; every later stage operation receives the same selection. New-profile stage receipts and local specifications must match the complete profile. Old 0801 receipts without this additive field remain subject to their existing strict source/run/container/payload checks. They cannot qualify 0804.

`source_native_executor=hosted ` preserves the original Ubuntu ARM to hosted macOS 26 execution route and original producer commands. Explicit `local` selects Linux stages only and records native `NOT_RUN`; an independent authenticated local receipt is required before claiming any local native execution. It never invents a GitHub job identity. The selected planned dispatch is one full hosted `original-0804` run after review; local continuation is reserved for actual failure to acquire/start the hosted native runner, with the new Linux origin rather than old CI3 inputs.

Portable validation covers 94 unique controller/routing controls. One new test initially used an incorrect expected call count 11 instead of 10; it was corrected and the affected test alone rerun successfully. The other 93 actual passes remain valid because the only subsequent control correction was that assertion, plus an EOF whitespace cleanup. `controls.json` preserves the failure and exact scopes; it does not claim a repeated full final run.

This source audit is separate from native runtime evidence produced by other lanes. It claims no new source-build execution, product integration, physical-device acceptance, legal clearance or distribution permission.

The retained raw `.diff` files intentionally preserve original Git diff context prefixes, including space-before-tab and blank-context whitespace. They are evidence bytes, not reformatted source edits.
