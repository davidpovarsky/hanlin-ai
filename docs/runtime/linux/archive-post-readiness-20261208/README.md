# Archive write limit after a successful readiness observation

**The one later original-helper write attempt stopped on its first object with API quota403. Zero new offloads or explicit restores were accepted.** All seven objects remain as pinned private copies on both Macs; the inspector's earlier verified offload and restore remain accepted separately.

At16:31:42UTC, the original helper's status command returned READY after listing the encrypted categories. This established read readiness, not write capacity. The root owner then made one bounded sequential attempt at16:40:11UTC. The first object, source-reachability0804, failed at16:40:16 with return2 and quota403; the other six were not attempted. The authoritative internal summary is STOPPED_ON_FIRST_ERROR, even though the outer tool preserved that result and returned normally.

The seven-object preflight authenticated1,825,553,585 bytes before the first remote operation. The original helper remains SHA256 `349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe`; no credential, key, configuration, backend or source file was changed. Do not make another blind write attempt based solely on a readable status/listing.

## The additional pairing replica

The closed pairing r2 ZIP transferred once via the existing pinned GCP ubuntu SSH context at16:33:57–16:34:08UTC. Source-before, destination-after and source-after matched18,041,779 bytes and SHA256 `154d0977d39855a8e9a67264a02a7ef24bc07852f71eff0b0f4c0b3f0c486e88`. The exact transfer controller and raw receipt are retained under bridge/pairing-transfer. This is a private second-Mac replica, not archive acceptance.

## Exact pending set

| Object | Bytes | Current archive result |
| --- | ---: | --- |
| source-reachability0804 | 15,789,315 | First copy403 at16:40; no accepted upload |
| pairing0804 r2 | 18,041,779 | Not attempted after403 |
| VMM0804 | 112,801,585 | Not attempted after403 |
| update/rollback0804 | 157,302,379 | Not attempted after403 |
| Node/0802 coexistence | 373,965,935 | Not attempted after403; earlier failure retained |
| original source0804 local | 551,542,117 | Not attempted in this batch; earlier15:58 failure retained |
| original source0801 local | 596,110,475 | Not attempted after403 |

The summary retains full paths, hashes and remote subpaths. The16:52:05 read-only closeout independently rehashed the actually attempted15,789,315-byte source and checked all other six files' existence and unchanged sizes; it does not claim a second hash pass over them. Their earlier transfer and pre-remote full-hash proofs remain unchanged. No matching process for this exact batch path or conversation-owned archive helper was observed. This is a scoped ownership observation, not a statement that the host has no other jobs.

All original inputs remain pinned. No source deletion, credential rotation, alternate backend or archive retry occurred during closeout. The shared OAuth project's API request quota is an external retention blocker; independent development and measurement continue. The earlier accepted inspector and other historical archive proofs are unchanged.

Raw failure stderr is retained without reclassifying the HTTP403 as storage exhaustion. Every retained file is independently size/SHA-bound in manifest.json. Binary/archive payloads are excluded from Git.
