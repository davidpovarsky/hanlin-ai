# npm source archive: preserved first failure

The one original npm archive operation failed with the message "aggregate notice retention cap exceeded". It adds **zero** source-custody rows. The saved authorization and canonical source intake bind 222 accepted rows out of 266, with 44 unresolved; those counts are unchanged by this failure.

The original operation received one HTTP 200 body of 3,072,353 bytes. Its recorded SHA256 is fa0711dd513fa1386bbad3962a292cb813461cb57dedf07d6eb7efe76dffe897, and it matched the exact SHA512 declared in the retained npm recipe. These identities are inherited from the original receipt and root capture manifest. This retention did not reopen, hash or parse the archive.

The controller recorded a successful gzip CRC/length check, 13,999,104 expanded bytes and 1,943 physical tar headers. The subsequent logical inspection stopped at the notice-retention gate. The saved logical inventory is only 35 rows; exactly 32 notice texts totaling 90,266 bytes were retained. This is an incomplete prefix, not a full member or notice inventory.

The package/LICENSE member appears in those partial records, and its 9,742-byte notice is retained exactly as capture/notice-text/0000.txt. The separate required root-LICENSE guard runs after successful inspection and was **not reached**. The receipt's field named qualifiedArchive reflects checksum verification and does not change sourceCustodyQualified=false.

## What this directory contains

The 32 notice files and 35-row capture/members.jsonl are exact saved text copies. The partial-inventory-and-notices JSON connects those bytes to their saved archive-member paths and labels the set incomplete. Receipt, authorization, outer, terminal and cleanup files are explicit safe projections. The projection correspondence records each copied field, exact text identity and excluded private-record digest.

The archive body, raw HTTP metadata, request marker, host versions, observed process identifiers, argv/environment, raw terminal/streams and private reader history remain private. Canonical source, plan, recipe/API, independent source review and prior two local npm inputs are referenced by fixed Git or saved digest identities; they are not re-executed or recounted.

## Failure and cleanup scope

The terminal and original outer both returned exit 1. No retry, redirect or cap relaxation occurred. The saved closeout records normal leader reap, a later numeric-PID absence and an empty owned temporary directory. This is not arbitrary-descendant clearance or a new process observation.

Original archive and notice limits remain unchanged, including 32 notice files, 256 KiB per notice and 4 MiB aggregate notice bytes. Receipt of a matching body, partial notices or the root LICENSE does not establish complete corresponding source, complete notices, legal or security clearance, distribution permission, G0/G1 or product acceptance.

Source-time 204 and pre-dispatch pending labels remain historical. The independent result review of this new safe retained bundle is pending; no acceptance is inferred from its creation.
