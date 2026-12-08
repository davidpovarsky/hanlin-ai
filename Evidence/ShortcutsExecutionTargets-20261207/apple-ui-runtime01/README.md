# Original Apple Shortcuts UI / Prepare evidence

Product source remains 1900eb228f76fa6cb57753db1f5750c2ac55e558. This cut changes only the nonshipping XCTest driver to inspect the actually observed Apple ShortcutsUI process, leaving all 535 original product source inputs and all 420 live installed host/Share files byte-identical. Parent 429-file products remain unchanged. The separately selected 639-file qualification includes the new runner and must not be called the original 429-file candidate.

## Actual results

| Gate | Actual result |
| --- | --- |
| Original window05 | Driver PASS, 71.559 s; Play reached the picker. No Prepare/output proof from this window. |
| Original window06 | Driver FAIL, 13.240 s, code65: exact Button wait in com.apple.shortcuts. No tap. This is a driver surface/type mismatch, not proven product failure. |
| Driver-only original producer build | PASS, 199.221354 s, code0, no stop reason/monitor error; timer/observer drained, owned PGID absent. |
| Selected product qualification | 639 files verified; parent420 host/appex identical; new runner and embedded bundle strict codesign PASS. All420 live installed files matched. |
| Apple UI inspection | Driver PASS, 3.145 s; com.apple.ShortcutsUI actual state4 and a unique StaticText System Share Counter. No tap or launch. |
| Exact picker selection | Driver PASS, 6.039 s; one exact observed StaticText tap. Actual Prepare emitted the envelope below into the official system permission sheet. |
| AllowOnce admission01 | BLOCKED before native/UI, 00:08:52 UTC. Pressure2 with swap +134,416,957 bytes and +8004 swapouts over approximately3 s. No Allow Once tap occurred. Live420 and process-headroom guards passed; no run directory or matching controller remained. |
| Actual extension / exact Get / following arithmetic in Shortcuts | NOT_RUN at this cut. |
| Actual Snippet / physical iPhone or iPad | NOT_RUN. |

The actual Prepare invocation is 8F728DCE-0056-418F-931A-43131F56E7D7, created 2026-12-07 23:57:06.047666 UTC and expiring 2026-12-08 00:27:06.047666 UTC. It retains the original installed identity, action ID, inputText שלום from system Share, seed integer41, source share, expectedResult value and continueInForeground=false. The entire original envelope is preserved in proof/apple-ui-selection01/OBSERVED-PREPARE-ENVELOPE.json. Main-host checkpoints were suspended/background, never foreground, for these observed operations; this is not an entire-workflow foreground trace or completed roundtrip.

The observed permission is Apple's request to allow share to share one dictionary with other apps. Only the specific Allow Once interaction was authorized; no Always Allow, second Play, reseed, manual host install, private import or database mutation occurred.

## Source and ownership

The original driver0cb68d31 is retained in prior evidence. The new driver0d2878a6 adds the observed com.apple.ShortcutsUI identity and explicit read-only inspection of a running service; original exact-count/hittability/host-background assertions remain. Selected product recipe uses the original xctestrun and actual newly built runner. Native command uses jobs1 and task-local SWIFTC_MAXIMUM_DETERMINISM=1.

Controller02 uses Python time.monotonic(), whose actual Mac implementation is mach_absolute_time(). Its 240s absolute deadline, timer/observer drains and tri-state owned process-group handling are recorded. Allocation is sampled conservatively and is not claimed as an instantaneous physical bound. An earlier portable helper-probe wrapper timed out before aggregated completion; its failure is retained and is not claimed PASS. The first materialization invocation had an argument-shape assertion before workspace creation and is retained separately.

## Custody and limitations

All87 text payloads, bytes, modes and SHA256 values were authenticated through MCP and independently verified on GCP. GCP-TRANSFER.json and proof/manifest.json bind them. Twelve media payloads remain only in the protected Mac namespace, listed by hashes; all1219 raw xcresult files are inventoried and retained there. This commit does not claim that those media or full xcresults were restored from encrypted archive.

The original full compact is23,983,947 bytes, SHA25662e9b2bd789803e426c6a99e63bd39ef71bdf1b0548d5898c69820a89b42a684. A download-link attempt returnedHTTP403, and direct cross-account transfer returned agent_offline/no matching host. Both failures preceded the successful678,985-byte authenticated text transfer (SHA256d44557ffb82f71a8e93ec51f657b3a70528801061fea8f2e14b4422386e1bfd9). No account boundary or storage pin was bypassed.

All old failures remain evidence. Later continuation requires a fresh actual resource admission and must not reuse an expired invocation or relabel this intermediate result as a completed MiniApp roundtrip.
