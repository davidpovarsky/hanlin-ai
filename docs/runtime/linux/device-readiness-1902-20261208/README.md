# Physical device readiness observed at 19:02 UTC

One original Apple `devicectl list devices` observation was made on each Mac on 8 December 2026. Both used `/Applications/Xcode.app/Contents/Developer/usr/bin/devicectl`, version `651.32`, returned exit 0 with JSON outcome `success`, and emitted no stderr. No polling, device action, boot, installation, build, signing or trust change occurred.

| Host | Listing interval UTC | Listed | Physical | Simulated | Connected simulator tunnels |
|---|---|---:|---:|---:|---:|
| Mac1 | 19:02:14.440588–19:02:14.666404 | 12 | 0 | 12 | 1 |
| Mac2 | 19:02:18.688359–19:02:19.042263 | 25 | 0 | 25 | 9 |

Classification uses the original JSON `hardwareProperties.reality` field. Every listed row was explicitly `simulated`; none had unknown reality. Pairing and connected-tunnel metadata from those simulators does not establish physical availability. No physical connected, trusted or unlocked execution readiness was observed. The observation cannot establish that no physical hardware exists outside this tool's view.

`observation-summary.json` retains aggregate classification, exact tool/argv/version/times/return codes and raw-file SHA256/size/custody bindings. The two private manifest files and two capture sources are exact retained bytes. They contain no raw device names or identifiers. Full device JSON and raw list stdout remain only in the pinned private directory `/Users/m1/builds/hanlin-linux-device-readiness-20261208T190001Z-ff770f81` on each corresponding Mac. No raw device JSON or stdout is included in this Git supplement.

This supplement makes no physical-device, product or distribution acceptance claim. Final inventory and parity execution remain pending the parent-authorized final source; no CI count is guessed for the still-unfrozen R5 successor.
