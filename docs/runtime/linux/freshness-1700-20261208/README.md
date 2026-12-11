# Current source, ownership and physical-device refresh

The three previously reviewed remote refs were rechecked at17:02:48UTC. App160 remained `b597867b63772a6bf8e691348466bafaf7fbe5b6`, MiniApps response remained `d3a0f11f2ba2a488aeda6e9c4477f9b22d875c51`, and Apple snapshot remained `4ddb6e7da458f265681043c8bdaeb6c837de94fd`.

The release owner's additional reviewed integration branch is `hanlin/main-reviewed-integration-20261208-8c41bf36` at `9fa65d7fae4a4bb421c61501a704d2f7d761ed3b`. Its merge base is the current App160 source. At17:03:37, all21 changed paths had zero overlap with this admission branch's changes. The eight original RuntimeCore/Broker/Registry/Planner/model contracts were independently compared as bytes and all matched. The changed project/chat/SDK/skill source paths remain under that owner's authority. No branch was merged, rebased, overwritten or used to relabel prior execution receipts. This is a scoped source comparison, not whole-application equivalence.

A short token168ed786 in the owner's heartbeat was queried as a possible Git commit; the API returned422/no commit. That failed lookup remains recorded. Only the separately authenticated full9fa65d7 branch commit supplies the source identity here.

## Devices and other work

Original devicectl listings succeeded at17:00:09UTC on Mac1 and17:00:00UTC on Mac2. They contained12 and23 simulator records respectively and zero physical records. Summary files retain exact raw-JSON SHA256; the full original commands/listings remain privately at `/Users/m1/builds/hanlin-linux-host-refresh-1700-ff770f81/` on their respective hosts. No device was booted, shut down, selected, reset or modified.

The17:02:20 heartbeat snapshot was63seconds old. Recomputed600-second self-report freshness included the release owner's conversation and this execution. Stale or terminal self-reports are not proof that any other chat is inactive. No owner or external session was stopped or reassigned.

## Preserved contracts and CI status

The root branch at a0154096 retained all eight checked production contract files byte-identical to App160. The listed nonstandard documentation case variants `Docs/runtime/...` and the existing `.renovaterc.json` update remain documentation/updater changes; the raw path list is preserved.

At16:58:57, PR48 was Draft, mergeStateCLEAN, and had an empty statusCheckRollup. This is an observed absence of attached checks at that head, not a green CI result. The original updater has workflow_call/schedule/workflow_dispatch triggers and no casual PR trigger was added. Lightweight coverage of the new pure POC controls is being implemented inside that existing pipeline, with no producer/native replay.
