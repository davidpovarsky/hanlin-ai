# Original desktop Node Host functional results

Ten selected existing tests passed through the unchanged original process guard. This is a desktop fixture result; G0/G1/G4/G6 remain open.

| Original operation | Outcome | Command seconds | Guard samples |
|---|---:|---:|---:|
| g4-npm-install | exit 1 | 0.24680058299999996 | 1 |
| g4-npm-install-r2 | exit 0 | 1.999255959 | 2 |
| g4-node-lifecycle | 3 PASS | 1.6658708340000001 | 2 |
| g4-node-mcp-ordering | 5 PASS | 1.2069068330000001 | 1 |
| g4-node-typescript | 2 PASS | 0.7963847079999999 | 1 |

The first npm operation failed before configuration resolution because the same /dev/null file was selected as user and global config. Its original failure remains intact. The separate corrected attempt used two distinct empty owned config files and installed all166 locked dependency rows with scripts disabled. TypeScript6.0.3 and @types/node24.5.2 were observed.

Worker interruption/reopen, timeout and cancellation:3 PASS. Original real-Host MCP cancellation ordering:5 PASS. Actual TypeScript project compilation (>128 argv, emitted output/locked compiler identity) and expected failing diagnostics:2 PASS.

Actual desktop Node24.22.1 differs from declared24.5.0. The complete staged Host tree68c3114d is unchanged from the current MiniApps d691168f; all162 staged source files and the installed lock remain unchanged after all groups. Older root/Apple/release Host trees differ in four unrelated MiniApps files; only the explicitly reviewed consumed-input parity applies to those branches.

Original MCP90-file/147954-byte HTTP/IPC/journal/ownership evidence and token-bearing process records remain privately hash-bound. Public metadata never substitutes for those raw records. Source qualification was retained later from original saved observations; it is not backdated.

Command timings and sparse sampled RSS/allocation are descriptive fixture observations, with no CPU/energy/thermal measurement or performance ranking. No embedded Node Mobile, Swift Broker, Swipterm product, two-app, physical-device, automatic-routing or distribution acceptance follows. No test, collection or live process query was replayed for this closure.

Independent actual-result review is pending. Raw operation status and earlier source-only NOT_RUN documents are preserved without rewriting.
