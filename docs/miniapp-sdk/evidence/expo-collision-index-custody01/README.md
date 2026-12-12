# Original collision-index export: actual custody

Status: **ACCEPTED_ACTUAL_EXPORT_AND_KNOWN_CLOSURE_ONLY**. This is evidence preservation, not a product-test, archive-retirement or device-acceptance claim.

The unchanged original bounded exporter reconstructed the complete historical row stream from the retained index. One corrected attempt, job `job_b730b82a9b8b`, ran at 2026-12-12 04:43:33–04:43:39 UTC, exited 0 in 5.91 seconds, and made one Git blob POST and one full GET. All 1,898,858 stdin bytes were delivered. Peak sampled inclusive RSS was 82,059,264 bytes within the original 128 MiB sampled limit; this is not a hard instantaneous memory quota.

`ROW-STREAM.jsonl.gz` is the exact verified gzip object `dba1e103deb75459e97ab166c2705c09339050d3`: 1,424,118 bytes, SHA-256 `fd81ff3cfbdbbae58655b089383f973d41ccb6e2cc4faa9943554a9cd5b3b614`. Its decompressed 5,106,811 bytes contain 28,872 file rows and 4,399 directory rows, SHA-256 `ab13e39e8f5832c25f5f95d1c858636b5a8cb0e8876837fd20d2dbe3493f2668`, matching the original comparison's terminal digest. The uncompressed Git identity was computed but was not separately published.

The original comparison's stdout remains truncated; this export supplies the missing complete durable row stream without replaying payload hashes. Earlier failed attempts and the earlier resource-entry refusal remain failures/refusal in the historical receipts.

The provider stdout matches the preserved JSONL exactly. Root independently checked the six complete evidence objects, their byte lengths, Git identities and SHA-256, the unchanged author-input inverse, actual command results, final index stat/hash preservation and the independent known-process closure. The exporter source and original author inputs are preserved here. Nanosecond identities are retained losslessly as decimal strings.

Two independent observations at 04:45:00.014626 and 04:45:00.269972 UTC found controller PID 1576096, POST PID 1576101, GET PID 1576107 and visible owned groups absent. Foreign-UID or arbitrary detached descendant absence is not claimed. Sentinel temporary control cleanup was requested, not independently observed.

All source indexes, payloads, recovery ZIPs and other owners' work remain retained. This evidence commit grants no deletion. Any separately admitted retirement must still use the original automatic sibling backup and fresh identity, ownership, handle and resource checks. No native build, physical test, Share/Snippet run, SDK repin, dependency-lock change or production deployment occurred here.

## Files

- `ROOT-ACCEPTANCE.json`: independent mechanical acceptance and precise boundaries.
- `ACTUAL-RECEIPT.json`, `AUTHOR-READBACK.json`: actual execution and complete source-owner readback.
- `PROVIDER.json`, `STDOUT.jsonl`, `KNOWN-CLOSURE.json`: raw provider, exact stdout and independent known-process observations.
- `exporter.py`, `AUTHOR-INPUTS.json`, `BOUND-INPUTS.json`: exact original source and separate execution binding.
- `ROW-STREAM.jsonl.gz`: complete compressed row custody, already full-GET/decompression verified by the actual exporter.
