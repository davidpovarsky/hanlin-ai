# Archive recovery through the existing second-Mac path

**One new closed object was offloaded and explicitly restored successfully. The later five-object batch stopped at its first copy on shared API quota403; none of those five objects has accepted new offload/restore evidence.** All transferred copies, including the new VMM closure, remain pinned and hash-verified on both Macs.

This extends the original archive helper and approved pinned SSH bridge. No credentials, host keys, backend configuration or archive implementation were changed. The parent execution owner performed every archive operation; the implementation/review agents performed none.

## Verified operations

| Operation | Actual result |
| --- | --- |
| Known closed0801 soak object restore on Mac2,15:28UTC | Original helper explicitly restored22,096,998 bytes with the recorded SHA; a readiness proof for that exact remote object. It was not a new upload. |
| Closed0804 inspector transfer | Mac1 source and Mac2 destination matched15,243,289 bytes and SHA256 `be15df8a78dc6ca1e64d7c9536d67c17e91caf72d94c461cd1a269af8dcde526`. |
| Closed0804 inspector put and explicit get,15:34UTC | Original helper returned VERIFIED_OFFLOAD_OK then VERIFIED_RESTORE_OK; the restored file was independently rehashed again during final closeout. |
| Five remaining closed objects transfer,15:38–15:41UTC | All1,694,710,221 bytes matched source-before, destination-after and source-after hashes through the approved bridge. This is private cross-host replication, not remote archive acceptance. |
| Five-object put/get batch,15:58:11–15:58:16UTC | First source0804 copy returned quota403. The controller stopped immediately; zero new accepted uploads/restores. The remaining four objects were not attempted. |
| Closed VMM0804 transfer,15:59UTC | Source-before, destination-after and source-after matched112,801,585 bytes and SHA256 `5f9d0c37ce93c9834abe6104ec456eb4679a0cc6d44a48613293fc0363338337`. No archive put was attempted after the quota failure. |
| Read-only closeout,16:06UTC | All eight specified files, including the independently restored inspector, matched exact sizes/SHA256; no owned archive helper/rclone process observed. No deletion or archive retry occurred. |

The accepted inspector object is:
`dev_archive_crypt:evidence/hanlin-linux/conv-ff770f81/inspector0804-20261208T142925Z/closed-original0804-inspector-20261208T142925Z.zip`.

Both Macs used the original `archive-object.py`, SHA256 `349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe`. Every put was followed by an explicit get only after its own success receipt. The five-object batch's Sentinel wrapper returned0 after preserving its internal error; **the authoritative batch outcome remains STOPPED_ON_FIRST_ERROR, not success**.

## Pending retention

The exact source paths, byte sizes, subpaths and full digests are retained in [the transfer summary](bridge/remaining-transfer-20261208/summary.json) and [the post-failure closeout](mac2/recovery-closeout.json).

| Closed object | Private verified replicas | Current remote archive state |
| --- | --- | --- |
| Original source-built0804,551,542,117B | Mac1 + Mac2 | First copy403; no accepted upload or restore |
| Original0804 update/rollback fixture,157,302,379B | Mac1 + Mac2 | Not attempted after403 |
| Original0804 source reachability,15,789,315B | Mac1 + Mac2 | Not attempted after403 |
| Node/0802 coexistence,373,965,935B | Mac1 + Mac2 | Earlier Mac1 copy403; no attempt in this Mac2 batch |
| Original source-built0801,596,110,475B | Mac1 + Mac2 | Not attempted after403 |
| Original VMM0804,112,801,585B | Mac1 + Mac2 | Not attempted after403 |
| Original0804 inspector,15,243,289B | Mac1 + Mac2 + explicit archive restore | Verified offload and explicit restore |

The earlier canonical native, Simulator, CI1, CI2,0801 soak and published0802 retention proofs remain unchanged. Earlier failed commands remain failures. The successful inspector operation does not establish global quota recovery or available remote storage.

## Bridge and ownership evidence

The direct Sentinel cross-host transfer failed because the Mac2 agent is not in the Mac1 connector's account scope; the error does not establish that Mac2 was offline. The initial GCP service account also lacked the approved host-key context. The existing `ubuntu` SSH context then verified both exact expected hostnames and used `scp -3` with BatchMode and StrictHostKeyChecking. No key was added or verification disabled.

The bridge is the existing GCP host. All transfer destinations were new and exclusively reserved in the root-owned Mac2 recovery directory. Source objects were never moved or deleted. Raw helper stdout/stderr, source/destination receipts, the exact transfer controllers and account-scope failures are retained below. No binary/archive payload or credential is included in this Git evidence directory.

The failure names the shared OAuth project's API request quota. It is not a measurement of storage capacity, and rotating credentials or creating a parallel archive backend is outside this recovery. Continue independent integration/measurement work while retaining these closed objects locally; a later archive attempt needs fresh evidence that the service constraint is resolved.
