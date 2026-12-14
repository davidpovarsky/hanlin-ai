# Current Darwin and iSH admission preparation — V5

This packet completes the technical handoff to the current Matan reporter. It is **not an admission and is not executable as an admitted operation**. The source-only handoff is based on Linux development commit `30dbbfbd750e5b6ef368148fc1c889e6b4d6f70a`, which already contains PR83 and its PR98/101 lifecycle fixes.

## Actual operator and source continuity

The prospective sole operator is `agent-b6562cca10d2470c9eb0cdc5f7869345`, conversation `conv-4b467304f2a443edb800c531ec62f34a`, run `chat-057b600ca1704d278b116df1055b4796`. Eyal prepared the packet under his distinct agent/run; the identities are recorded in `source-provenance.json`.

Each supervisor changes exactly one identity literal from the independently reviewed previous source. Inverse replacement restores every original byte; the normalized AST, including source locations, is identical. No bound, path, helper, payload identity, capacity formula, cleanup rule or acceptance condition changes.

| Component | Exact reviewed original | Successor SHA-256 |
| --- | --- | --- |
| Darwin | `caf8d52a8322a2dc3c3488b1152771a0aa33a37a`, `matan_darwin_supervisor.py` | `29917cb47e5cbee8a5f1096a25462a3340634272aacc428462690ba491c6a1d7` |
| iSH | `897dfb954a7687c14e4e510785201e835a5cf58a`, `supervisor.py` | `a39b352f0e797cb4f66ecaa190632d674a54c94a145418fa343a0507600458bd` |

Matan's distinct source review is retained byte-for-byte in `root-independent-source-review.json`, SHA-256 `c85372d7d32742daa9d6924eafdcc5997588151b07a11b48f5e6f43543277b0f`. The iSH `outer_source_review.peer_sha256` now binds this actual receipt. The review explicitly grants no native admission, capacity authority, peer join or HOLD activation.

## Completed technical fields

| Field or prerequisite | Actual evidence |
| --- | --- |
| Current owner, conversation and run | Current BIND and the independent review above; the former reporter is not a permission prerequisite. |
| Exact Mac2 identity | Host `host_a7a5c99a2800101b`, hostname `b9c3396a-d75c-4700-870e-9cb7387c97ae`, arm64, user m1 / UID 501. |
| Interpreter | `/Applications/Xcode.app/Contents/Developer/usr/bin/python3`, Python 3.9.6, optimization 0, regular resolved executable. |
| Original roots | All three fixed Darwin/iSH roots were absent at 17:56:10 UTC; the two iSH roots remained absent at 17:59:57. Their original paths are unchanged. |
| Filesystem | APFS on `disk3s5`, mounted at `/System/Volumes/Data`; direct existing `/Users/m1/builds` parent, UID 501. |
| iSH external upload | Exclusively created `/Users/m1/builds/hanlin-matan-v5-ish-upload-4b467304`, mode 0700, UID 501, only a 0600 ownership receipt, 4,096 allocated bytes. No composed script exists. |
| Native inputs | All 17 historical iSH input identities, the recorded Ninja alias/target, and the two additional SQLite inputs match their original hashes. Baseline HEAD is `0fd17a135e78b7a0cf08a4f5831217bbb76ed22f`, with no tracked changes. |
| Original payload | Original archive is retained at `docs/runtime/linux/prepared-continuations-recovery-20261213/prepared-continuations.zip`, blob `f02c5ce6fa36b183afa21d7377c34397f272106b`. All 9 Darwin and 8 iSH payload bodies retain their exact identities. |

The machine/input checks were read-only. The later upload preparation created only its own small directory and ownership receipt. No original source, baseline, native root, simulator or other owner's process was changed.

At 17:56:10 UTC, Mac2 had 26,529,038,336 free disk bytes, normal pressure (1), and a reported 53% free-memory estimate over 17,179,869,184 physical bytes. These are observations, not reservations or proof that all peer forecasts fit.

## Fields that remain genuinely unresolved

| Category | Remaining original gate |
| --- | --- |
| Explicit operation admission | `issued_at` and `valid_until` remain null. No Darwin/iSH operation window or HOLD activation was issued by this preparation. |
| Complete current ownership and capacity facts | `ownership_no_overlap`, `all_positive_peers_joined`, `unaccounted_positive_scopes` and `positive_peers` remain null. The owner snapshot rows are explicitly partial and scoped. No missing peer is assigned zero, and old Otzaria Run44 records are not claimed as current activity or release. |
| iSH capacity authority | `source_reference`, `base_ram_reserve_bytes`, `base_disk_reserve_bytes`, `minimum_available_ram_bytes` and `minimum_free_disk_bytes` remain null. The original request, template and entry interface defer these values and their provenance to Root; they do not supply the numeric policy. |
| Dispatch-time observations | The full original validator must check the then-current roots, host/interpreter, live capacity, all current owner commitments, and the composed-file/payload/admission hashes. Staging, the selected private TMPDIR and runtime closure are not preclaimed. |

The iSH formula remains `max(original minimum, original reserve + own forecast + all retained positive peer forecasts)`. Its own bounds remain 512 MiB RSS / 1 GiB NEW / 600 seconds total, with 540 seconds work and 60 seconds closure. No Darwin reserve, 40 GiB rule, cap change, redirect rule or new capacity authority was substituted.

Darwin retains its original 3 GiB RAM and 4 GiB disk reserves plus 512 MiB RSS / 32 MiB NEW and all positive peers, with the original 20/15-second bounds. This is a different original operation; its constants do not define iSH policy.

## Validation scope

`preparation-verification.json` records exact byte/AST checks and six selected pure predicates copied from the original admission code: schema/owner/host constants, original binder review and current outer source review. They passed against the prepared values.

**Neither original nor successor `prepare()`, supervisor, binder or operation was imported or executed.** The original files have no validate-only entry and their top-level code proceeds into staging and operation. This packet therefore claims source preparation only, not a full original-validator pass, any of the seven Darwin controls, any of the eight iSH checks, or native product acceptance.

`source-audit-program.txt` retains the exact preparation-audit program; it parses source and evaluates only the explicitly selected pure conditions. It is evidence tooling, not a new runtime validator or an alternative launch path. The original source inputs are recoverable by the immutable refs and blobs in `source-provenance.json`.

The packet is ready for the existing root operator to complete the remaining real admission inputs when supported by current evidence. It does not require the previous agent to return.
