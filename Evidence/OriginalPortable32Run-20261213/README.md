# Original portable32 terminal evidence

The two original Python unittest modules completed on source commit `940c6d3116b6f6fb1a335d32f705a45976969d8d` and tree `92e26ea70d5d1b57e19f3b3488314f7cee82d351`: **32 methods passed, with zero failures, errors or skips**. The paired-command module reported 10 tests in 1.609 seconds; the observer-control module reported 22 tests in 0.054 seconds. Both original commands returned zero. Root's completed acceptance is preserved in [ROOT-ACCEPTANCE.json](ROOT-ACCEPTANCE.json).

This folder is an evidence-only addition to that exact PR79 source cut. The original execution began at 2026-12-13T21:14:33.932326+00:00 and finished at 21:14:37.459035+00:00. Its selected closure is 12 original files, 652,696 bytes, with no overlays. The later commit that anchors this folder has a different repository tree. The recorded `sourceCommit` and `sourceTree` remain the tested source identities; this addition does not retroactively change them.

## Original commands and outcomes

Both commands used the observed original `/usr/bin/python3` 3.12.3 and ran from the isolated source directory:

```text
/usr/bin/python3 -B Scripts/ProductSplit/test_run_paired_acceptance.py -v
/usr/bin/python3 -B Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py -v
```

| Original module | Methods | Actual result | Complete log inside CAPSULE.zip |
|---|---:|---|---|
| Paired command evidence and source-selector tests | 10 | OK; exit 0 | `evidence/original-portable32-01-paired-command-tests.log` |
| Shortcut evidence and Widget recovery controls | 22 | OK; exit 0 | `evidence/original-portable32-01-observer-control-tests.log` |

[ROOT-LOG-REVIEW.json](ROOT-LOG-REVIEW.json) retains every actual method name and outcome. Its original external-return-pending field records when that review was made; subsequent return evidence closes that stage. The paired tests deliberately exercise child exit codes 65, 7 and 9, signals, launch failure and the original 0.2-second timeout. Their raw messages and retained case files remain complete. Those expected fixture-child results did not cause unittest failures and do not constitute native build results.

## Complete archive and independent readback

[CAPSULE.zip](CAPSULE.zip) is the exact published 571,674-byte binary object:

- Git blob: `086a976d39659eab3a3dd764204284382f09ce9e`
- SHA256: `f91b46eddcd05029e609406b1cc2aabf9084c367f20f1e2bdc951ea0a05377e7`
- Members: 125, comprising 95 regular files and 30 directory entries.
- File contents: 2,249,521 bytes, comprising 2,190,981 bytes from all 94 retained physical files plus the exact 58,540-byte `ROOT-CUSTODY.json` witness.
- Original case evidence: 42 files and 10 directories, 52 entries in total, with 35,651 logical file bytes.
- Original source: all 12 files and their original hashes. The five Swift files in this selected closure are source-text inputs to selector checks; no Swift compilation is claimed.

The archive contains the original sources, input records, inert runner template, 28 complete Git fetch streams, materialization and execution receipts, both independent return receipts, both test logs, original locks and all retained case files. It carries the complete physical namespace observed at publication. The file-by-file index is in [CAPSULE-READBACK.json](CAPSULE-READBACK.json); physical tuples are in the archive's `ROOT-CUSTODY.json`.

Root's original publisher read all 94 physical files with bounded stable reads, created the archive in memory, and verified every member and CRC before the Git POST. Root then performed a **separate binary Git GET**, followed by a complete in-memory CRC, hash, type and mode check of all 125 members at 2026-12-13T21:36:07.287680+00:00. That later actual proof is [CAPSULE-READBACK.json](CAPSULE-READBACK.json), produced by the exact [CAPSULE-READBACK-READER.py](CAPSULE-READBACK-READER.py).

The `wholeCapsuleGetReadback: PENDING_SEPARATE_BINARY_GET` field in the earlier Root acceptance is deliberately preserved. The later readback closes it without rewriting the earlier record. The anchor preparer independently read and hash-joined the full text receipts, both logs and the 125-row readback inventory; the whole binary-byte witness is Root's actual readback. The preparer did not repeat the binary download, extract the archive, run source files or execute tests.

ZIP dates are deterministic. File and directory modes are stored in the ZIP; original filesystem identities and nanosecond values remain in the unchanged custody records. These records make no ACL, extended-attribute or filesystem-identity restoration claim.

## Closed source and process scope

The stage, run, independent return and archive inventories preserve all 12 source-file content and physical identities. Both complete test logs and all 52 retained case entries join the corresponding execution and independent-return records. No source, assertion or selector changed during this execution.

The execution return checked 27 known PID/birth identities, 19 process groups and 19 sessions in two empty samples at 21:21:36.049272 and 21:21:36.301995 UTC. Both existing locks were checked without creation, were available, and were released by the reader. The archive publisher separately observed that reader's own PID/birth/group/session absent twice at 21:24:21.377672 and 21:24:21.629897 UTC.

These are observations of the recorded owned processes and resources. They do not establish global host idleness, a continuing resource reservation or a future admission. Retained source and evidence files remain retained. The historical resource measurements and the original observer-source correction are preserved in ROOT-ACCEPTANCE.json and the complete raw records.

## Why these loose files are retained

The archive is the sole carrier of its complete raw execution/source/case contents. Those files are not copied out a second time. The loose files below preserve the terminal review, the external executed control sources and the separate archive readback. In particular, the physical archive contains the inert `64bf07c3...` runner template; the Root-attributed bound materializer and runner and the two external return readers were outside that archived namespace, so their exact bodies and reader inputs are retained here.

| File | Bytes | Purpose |
|---|---:|---|
| [CAPSULE.zip](CAPSULE.zip) | 571,674 | Complete physical 94-file archive plus its ROOT-CUSTODY.json; original files, 28 fetch streams, all stage/run/return receipts, source12, inert runner, inputs and 52 case entries. |
| [ROOT-ACCEPTANCE.json](ROOT-ACCEPTANCE.json) | 7,265 | Root terminal 32-method acceptance and scope; its then-pending ZIP GET field is preserved as chronology. |
| [ROOT-LOG-REVIEW.json](ROOT-LOG-REVIEW.json) | 8,301 | Complete original names/statuses and expected inner-failure interpretation; its historical external-return-pending field remains unchanged. |
| [ROOT-STAGE-RETURN-REVIEW.json](ROOT-STAGE-RETURN-REVIEW.json) | 2,678 | Root source/syntax review of the actual-stage reader. |
| [ROOT-EXECUTION-RETURN-REVIEW.json](ROOT-EXECUTION-RETURN-REVIEW.json) | 2,605 | Root source/syntax review of the actual-execution reader. |
| [CAPSULE-PUBLISHER.py](CAPSULE-PUBLISHER.py) | 7,213 | Original whole-byte read, observer-return, archive/CRC and Git publication source. |
| [MATERIALIZE-BOUND.py](MATERIALIZE-BOUND.py) | 57,326 | Exact Root-attributed bound materializer, absent from the physical capsule because provider-side. |
| [RUN-BOUND.py](RUN-BOUND.py) | 34,310 | Exact Root-attributed bound execution controller; inert template is separately preserved inside capsule. |
| [READ-STAGE-RETURN.py](READ-STAGE-RETURN.py) | 23,442 | Original actual-stage independent reader source, absent from capsule. |
| [STAGE-RETURN-INPUTS.json](STAGE-RETURN-INPUTS.json) | 2,400 | Exact actual-stage reader input, embedded in the reader and separately addressable for review. |
| [READ-EXECUTION-RETURN.py](READ-EXECUTION-RETURN.py) | 33,302 | Original actual-execution independent reader source, absent from capsule. |
| [EXECUTION-RETURN-INPUTS.json](EXECUTION-RETURN-INPUTS.json) | 4,670 | Exact actual-execution reader input, embedded in the reader and separately addressable for review. |
| [CAPSULE-READBACK.json](CAPSULE-READBACK.json) | 44,823 | Root's separate actual fixed binary Git GET and all125 member CRC/hash/mode qualification; closes earlier PENDING_GET history. |
| [CAPSULE-READBACK-READER.py](CAPSULE-READBACK-READER.py) | 5,083 | Exact self-observed source of the complete binary GET/member readback. |

[MANIFEST.json](MANIFEST.json) records each payload's complete identity, the important archive member locators and the exact evidence-only boundary. Its member list covers the other 15 files; the separately supplied computed tree plan includes MANIFEST.json itself and reconstructs all three affected directory records. The Python files are historical evidence. They carry old bindings and forecasts and do not authorize another invocation.

## Acceptance boundary and preservation

This evidence accepts the original portable unittest outcomes and their selected source/log/process custody. It supplies no Apple, Swift build, simulator, physical-device, saved-Shortcut, Snippet confirmation, Share delivery, TextStudio UI, full-application, SDK ordinary15 or SDK runtime34/isolation1/System2 acceptance. Source-selector checks and typed observer fixtures remain portable checks.

Only `Evidence/OriginalPortable32Run-20261213/` is added. All original product, test, workflow, project, lock and instruction paths retain their existing Git modes and blob/subtree identities. The complete base root is `92e26ea70d5d1b57e19f3b3488314f7cee82d351`, and its existing Evidence child is `a61dfd8746e0375966808f7caa175f95ccc316b2`. The new directory was absent in that complete 18-entry Evidence tree. Preserving the other 52 root entries and all 18 existing Evidence children, and reversing the one directory insertion, restores the exact source tree. No tree, commit, ref or PR change was performed by the preparer; Root owns publication.
