# SDK580 consumer: actual original Mac integration

## Outcome

The original iTorahShortcutsKit modular installer, the existing Hanlin scoped project-graph function, and all eight unchanged SDK host tests ran successfully on Mac2 on 2026-12-11, 02:28:05.160225–02:28:09.751355 UTC.

Product commit: `7e9605655f7ecbf7aaa63c6a91e96c030e734302`.
Hanlin source: `a8248fa73d38faabc5b5d02cd4ba569c20823a2d`.
SDK source: `580beb56669020ad9771ee669d3dd78df8c791a9`.

This evidence establishes modular installation, exact source generation and Python graph regression acceptance. Swift compilation, SwiftPM resolution for this consumer, Apple Shortcuts execution, Share Extension, interactive Snippet, physical devices, signing, Archive and TestFlight remain **NOT_RUN** for this candidate.

## Product change

The actual four changed outputs were read from the Mac and published without synthesizing replacement output:

| Path | Actual Git blob |
| --- | --- |
| AI_HLY.xcodeproj/project.pbxproj | 5c8241616dc2e74f223537818196c88b46fc508c |
| Scripts/SDK/miniapps_shortcuts.json | 54eb018dc1236b251e9a78725667f6294a4d6b95 |
| HanlinMiniAppsApp/ShortcutsSDK/Devices.swift | 1b3c5eca205824b52f02c450ff603a97637eaad5 |
| HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift | a6fd096d7c9ef132394c3c496ac69518cd7e0e39 |

The manifest and the existing XCRemoteSwiftPackageReference both change only the SDK revision from b4c9891 to 580beb5. The PBX revision reversal reproduces the entire original PBX byte for byte; no other graph object changes.

The installer retains the existing bridge, pickers, data, devices, spotlight and diagnostics module selection. It physically writes the six original template bindings; only Devices and Pickers change content. Devices checks cancellation before collecting and before saving its snapshot. Pickers requires the canonical session UUID and ordinal representation, preserving exact selection identity. The original Bridge contract and Hanlin's existing Share/Snippet owners remain intact.

All ten materialized Package.resolved files remain byte-identical. The main existing lock has no iTorahShortcutsKit entry; no manual lock entry was invented. All other 21 Hanlin inputs and all seven SDK inputs are unchanged. The SDK stays independently consumable; this change introduces no Hanlin dependency into it.

## Original operation

Working directory: `/Users/m1/builds/hanlin-sdk580-consumer-a824-3be487f3/Hanlin`.
Python: `/opt/homebrew/opt/python@3.12/libexec/bin/python3`.
The exact argv, original 20/60/60-second limits and environment are recorded in COMMANDS.json and CONTROLLER.py.

1. Original SDK HostIntegration/install.py, same six --modules.
2. Reviewed APPLY-ORIGINAL-PIN.py, calling only the original wire_miniapps_shortcuts function.
3. Original Scripts/SDK/tests/test_shortcuts_sdk_host.py -v.

Every child exited naturally with code 0 and was reaped; none timed out or received a signal. The actual original stderr lists all eight methods exactly once, followed by `Ran 8 tests in 0.917s` and `OK`. The three parent-observed child durations were approximately 0.500, 1.828 and 1.480 seconds; these include process startup and are distinct from unittest's test duration.

The complete 32-file manifest records 25 Hanlin inputs and seven SDK inputs. BEFORE.json is the physical pre-install snapshot. BASELINE.json is freshly captured **after** the original installer and before generation. AFTER.json is the post-test snapshot. This ordering preserves legitimate binding changes while validating all other inputs.

## Provenance and independent verification

The existing coordinated Mac scope was notice msg-84f791455b2d441589c1d017c6c68eb3. The operation remained inside the Root ordinary small-Python scope, with fresh original resource gates before each child, an exclusive new namespace and a 16 MiB namespace limit. Actual allocation at completion was 892,928 bytes. Reported Darwin maximum RSS values are individual controller/child maxima, not a simultaneous aggregate measurement.

Independent inspection at 02:33:56.716950 and 02:33:57.194743 UTC found controller PID6459/PG6455 and original children PID/PG6991, 6995 and 7043 absent in both samples. It independently rehashed all 32 output/input paths and checked modes, owner and link count against AFTER.json. See INDEPENDENT-CLOSURE-PROVIDER.json. Only this operation's recorded IDs were checked; no foreign process was signalled.

The actual PBX was retrieved completely in eleven bounded read-only chunks, with stable inode, modification time, complete SHA256 and Git identity. PBX-READBACK.json records that read and full Git byte readback. The other three outputs were read completely from their original files and published under their actual Git identities. Git comparison of product commit against a824 confirms exactly four changed product paths.

A separate internal reviewer fetched the full RESULT-PROVIDER.json, independently verified all embedded byte/hash claims, the exact original argv and the original eight-test stderr, and confirmed the receipt's limited acceptance scope.

## Preserved limitations and failed observations

Earlier GCP resource-gate refusals are not converted into successes by this distinct Mac route. No original Linux recorder or fake Git checkout was used.

The first follow-up read raced the operation's initial staging and saw an empty evidence directory. Subsequent reads recovered the completed original run without replaying it. Two oversized read requests exceeded the output capture limit; the successful readback used bounded files/chunks.

The first independent closure inspector assumed a list where AFTER.json contains the original Hanlin/SDK mapping, and exited with TypeError after its process samples. That failed inspector is preserved in FIRST-CLOSURE-INSPECTOR-FAILURE.json. The corrected read-only inspector completed and provides the actual independent closure proof. This observation failure did not execute or change product code.

No earlier 51-test RC result, 15-test source result, or any other candidate's Apple evidence is attributed to this new consumer.
