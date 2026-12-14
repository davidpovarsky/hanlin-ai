# Saved Simulator R3/R4/R5 readiness diagnosis

R3 and R5 reached their original readiness timeouts. R4 was stopped earlier by a measurement callback error. None reached the original target/library build or XCTest; none establishes current0804 Simulator acceptance.

| Attempt | Readiness cap, seconds | Actual wait, seconds | timed_out | Guard reason | Last observed migration reason |
|---|---:|---:|---|---|---|
| R3 | 120 | 120.120582875 | True | none | Running plugin com.apple.addressbook.migrator (AddressBookLegacy.migrator) |
| R4 | 240 | 22.017631125 | False | caller_cancellation_callback_error | Running plugin com.apple.-0LaunchServicesMigrator (00LaunchServicesMigrator.migrator, user-agnostic) |
| R5 | 240 | 240.131416583 | True | none | Running plugin com.apple.addressbook.migrator (AddressBookLegacy.migrator) |

## What the records support

R3 and R5 ended on the original readiness phase deadlines of120 and240 seconds; R4 ended earlier because the original owned-device measurement callback timed out at3 seconds.

R5 did not reproduce R4's callback error. Its39 recorded device measurements and closed reason-null observer establish only that this attempt reached the240-second readiness timeout without that recorded callback failure.

R3 and R5 last reported nonterminal Data Migration with AddressBookLegacy.migrator. This is the state visible to the poller, not a demonstrated causal fault, deadlock, engine problem, or evidence that another timeout increase would succeed.

Booted in the pre-cleanup device-state record is distinct from readiness completion. All three devices remained nonterminal in bootstatus and ended Shutdown through their owned cleanup.

All three used the same original0804 package, manifest, generated lock identity, originHash, Simulator-slice hashes, original fixture and shared guard. Their own UDIDs and execution times were different, so this is not a controlled performance comparison.

R5 sampled resource values remained inside recorded caps and no guard reason was recorded. These samples do not establish all-system peak usage, causality, or absence of contention in unobserved intervals.

No target/library build, XCTest,11 fixture rows, or guest engine execution was reached in these attempts. Current0804 Simulator acceptance remains unestablished.

## Limits and next decision

No new device/process/service/cache/du/help/job/API/native/archive or physical-device action was used.

No R6 source change, timeout increase, simulator reuse/reset/delete, service restart, or next operation is implemented or authorized by this diagnosis.

No unified system-service logs, migration-process stacks, internal migrator diagnostics or completion record were captured here; the cause cannot be resolved from the saved bootstatus labels alone.

Runtime device-probe durations were not retained; successful allocation rows do not prove exact latency or a future five-second completion guarantee.

The shared observer's16-second join is not proved by summing nominal subprocess limits because its filesystem walk has no separate hard sub-deadline.

Guard-summary default runtime_deadline_seconds metadata is not substituted for the actual command receipt's120/240-second readiness timeout.

The analysis reads only exact Git-retained text from frozen outcome9f034323 and original controller revisions. Input identities, selected source excerpts and the one-off projector are retained for review. It does not read original binary/archive bodies or repeat their hashes. Original evidence and all historical failure/PENDING statuses remain unchanged.

No causal repair is prescribed. Any additional diagnostic capture would require a separate root decision that identifies the smallest necessary evidence and preserves other owners' devices and services. This artifact does not authorize or implement such capture.

## Narrow saved-text projection correction

The first projection counted all six R4 resource rows and five successful samples, but its generic error list inspected only the literal error key. The canonical analysis additionally retains the original telemetry_error row: the earlier three-second ps observation timeout recovered before the separate later du callback failure. The original private projection and its hashes remain unchanged. This one-field correction reads only that frozen resource record; it repeats no workload or capture, changes no acceptance and establishes no causal link between the two observed errors.
