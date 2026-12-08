# Actual Shortcuts Allow Once and file lifetime failure

## Scope and outcome

Product source: 1900eb228f76fa6cb57753db1f5750c2ac55e558. The separately
qualified Apple-service driver has SHA-256
0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32.
This is the original signed Share workflow, not the generic UIKit host proof.

The single allowed continuation used the already-prepared invocation
8F728DCE-0056-418F-931A-43131F56E7D7. It verified the whole unchanged envelope,
then tapped the observed **Allow Once** button exactly once. There was no
second Play, reseed, installation, persistent permission grant or main-app
foreground fallback.

The diagnostic method passed in 7.224 seconds. Native Xcode returned 0;
the controller completed in 36.018790 seconds at 2026-12-08 00:22:26.330 UTC.
Both owned producer/recording groups were absent and the timer drained.
All 535 source inputs and 639 selected product files remained unchanged.
This proves the observed one-time permission step only.

**The actual Shortcuts roundtrip is NOT_COMPLETED.** No MiniApps Share
interaction, durable result, Get action or following-action output was observed.

## Observed failure before MiniApps ingress

The original Apple OS log records this sequence for ShortcutsUI PID 21045:

| UTC on 2026-12-08 | Actual event |
| --- | --- |
| 00:22:22.100412 | WFShareAction dialog queued |
| 00:22:23.078222 | WFFileRepresentation dealloc deletes MiniApp Request.hanlin-share.json from Apple's BackgroundShortcutRunner temporary directory |
| 00:22:23.080150 | Security-scoped URL revoked |
| 00:22:23.228999 | File read fails: Cocoa 260 / POSIX 2, no such file |
| 00:22:23.254856 | Share prewarm XPC invocation throws "data parameter is nil"; stack includes NSJSONSerialization and WFDictionaryContentItem |
| 00:22:23.329871 | Uncaught NSInvalidArgumentException terminates PID 21045 |
| 00:22:27.072335 | New ShortcutsUI PID 22903 starts |

The later screenshot shows the editable workflow rather than the system Share
chooser. A bounded crash-file search did not find an IPS file; the actual
structured OS log is retained without inventing an IPS artifact.

At 00:27:02 UTC the exact original App Group roots were inspected read-only.
The invocation-specific queue file and receipt file were absent. All 167 files,
127,822 bytes, were inspected with no skips; no filename or text occurrence of
the exact invocation UUID existed. This was not a lookup of the latest batch,
and the audit did not execute Get or mutate the store.

The supported file-lifetime correction is a separate source candidate.
The observed missing temporary file motivates returning a verified original
store-backed URL. Whether that correction resolves Apple's Share prewarm
requires a new actual workflow run. Changing JSON to a generic file type is
a separate hypothesis and is not claimed by these results.

## Shutdown and handoff

The invocation expired at 00:27:06.047666 UTC. After checking that no owned
native or recorder process remained, the original simulator was officially
shut down at 00:28:06.859679 UTC. Device state was verified Shutdown.
There was no erase, reset, uninstall or App Group/workflow mutation.

Device 1BD85C21-37D8-42FB-85A8-369C6D01FE63 was explicitly handed to
/root/presentation_sdk for its separate lower19 qualification host, contingent
on its own source, build, linking and resource checks. Existing ActionsLab,
App Group and Shortcuts data must be preserved.

## Evidence custody

manifest.json binds 28 exact text payloads, including the original run,
guards, OS log, whole invocation-state audit and shutdown/handoff receipts.
TRANSFER.json records their authenticated Mac-to-GCP transfer and verifies
all sizes, modes and hashes. The transferred gzip is 103,517 bytes, SHA-256
d74a3cfeb619794727b64ac404446f3e026b8417c00d1ffaed53ed004084a42e.

Six original media files and 44 raw xcresult files remain on Mac2 and are
individually inventoried. They were not copied into this text package.
No encrypted Archive restoration or remote custody is claimed.

Physical-device acceptance, a real Snippet roundtrip and a successful
Share-to-Get-to-next-action Shortcuts chain remain open.
