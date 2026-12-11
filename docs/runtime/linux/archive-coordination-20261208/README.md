# Coordinated immutable archive retention

The single root-owned batch ran from2026-12-08 14:12:02 to14:15:05UTC. It used the original encrypted Development Archive helper sequentially: immutable put, remote readback hash, then an explicit get into a new owned destination. All five closed input identities were verified before the first remote operation.

## Observed results

| Closed object | Upload/readback | Explicit restore |
| --- | --- | --- |
| Original0801 soak,22,096,998 bytes | VERIFIED_OFFLOAD_OK | VERIFIED_RESTORE_OK |
| Published0802 candidate,77,035,186 bytes | VERIFIED_OFFLOAD_OK | VERIFIED_RESTORE_OK |
| Original Node+0802 coexistence,373,965,935 bytes | FAILED: first copy attempt returned quota403 | NOT_RUN |
| Local0801 source continuation,596,110,475 bytes | NOT_RUN after first failure | NOT_RUN |
| Published0804/update-rollback,157,302,379 bytes | NOT_RUN after first failure | NOT_RUN |

The third copy reported RATE_LIMIT_EXCEEDED for the existing shared OAuth project202264815644, quota defaultPerMinutePerProject, service drive.googleapis.com,840000 requests/minute. This is an API-request quota observation, not proof that the user's storage is full. A remote partial/unverified upload is not counted as a retained archive.

The supervisor terminated only its own process group after observing the403, preventing continuation into later objects. The original helper and backend configuration were unchanged. Its raw log says Attempt1/2 failed; no second completed attempt is claimed. The outer job returned normally after recording STOPPED_ON_FIRST_ERROR; that wrapper exit0 does not mean all archives succeeded.

Both successful restore files were independently hashed again during this closeout. All five original source ZIP sizes/hashes still match their closed receipts, and no owned archive descendant was observed. No original, restore or cache was deleted. The immutable original failure receipts remain preserved elsewhere; this report does not rewrite them as successes.

summary.json contains exact source/remote/destination paths, sizes, hashes, timing and original helper receipts. Each command's raw stdout/stderr is retained. executed-batch-driver.py is the actual supervisor source. closeout.json records the final verification. The evidence manifest hashes all text evidence and excludes itself. Binary payloads remain in their private pinned locations.
