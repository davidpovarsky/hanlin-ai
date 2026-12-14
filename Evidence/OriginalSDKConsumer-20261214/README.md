# Original Shortcuts SDK consumer: actual products and retained failure

## What this change integrates

Hanlin MiniApps consumes the independent iTorahShortcutsKit SDK at immutable commit `6f3f6cd0a4ce92a7694e714c9dc8045354a1880d`. The original installer supplies Bridge, Pickers, Native Data, Devices, Spotlight and Diagnostics host bindings. The existing project generator opts these bindings into the MiniApps executable, keeps the existing Snippet and Share owners, and uses the already entitled storage namespace.

The product change contains 16 paths: four replacements and twelve additions. Seven are actual outputs of the original installer and project wiring command: six Swift files and the PBX project. The other nine are the reviewed supporting sources present during that execution. English and Hebrew permission descriptions and Hebrew SDK strings are included. All 18 native targets, existing extension/signing inventory, root Package.swift, entitlements and unrelated project objects are preserved. No additional renderer, catalog, runtime or storage engine is introduced.

The receiving parent is `89e1be9428f9340864b6c5d82da456f4725aa75d`, root `d57413d23f0d948bc13ed9f37da41896bd6131f7`. PRODUCT-MAP.json carries every product preimage/output and the complete canonical tree pairs. Its product-only computed root is `283cd06ae464f99fdda7c4a29a339f20141f5bff`; the published root also includes this evidence directory and is therefore different.

## Actual result

**The original consumer run remains FAILED at its controller resource gate.** Its three original commands completed with exit status 0, and the original eight consumer tests passed. Those product results do not override the failed gate.

| Original command | Actual outcome |
|---|---|
| SDK HostIntegration installer with bridge/pickers/data/devices/spotlight/diagnostics | Exit 0; six Swift files |
| Original first-insertion wiring command | Exit 0; full PBX output and generation receipt |
| Scripts/SDK/tests/test_shortcuts_sdk_host.py -v | Exit 0; eight tests, zero failures/errors/skips |

The test log reports `Ran 8 tests in 0.451s` and `OK`. The unchanged fixture covers executable ownership, extension/signing inventory, original Snippet/Share ownership, immutable pin and generator idempotency, rejection of moving refs, MiniApps-only SDK linking, unrelated project preservation, and the existing storage group.

Execution was 2026-12-14 08:17:39.976323–08:17:47.537624 UTC. The original controller provider returned 1 after 7.87 seconds. ATTEMPT02-RAW.json is the exact 152,923-byte receipt, Git `e82c81a20ee7cbc7f7a5a6845d0f628db17865d8`. Its sole error is `controller high-water RSS exceeds64MiB allowance`: 72,924 KiB (74,674,176 bytes), against 67,108,864 bytes. The lower sampled resident values do not replace this lifetime high-water measurement. Inherited pre-exec high-water is a possible explanation, not an established cause. RESOURCE-DIAGNOSIS.json records that distinction.

The earlier attempt refused admission before creating its lock or running any product command. Its provider failure is retained in ATTEMPT01-PROVIDER.json. A separate fresh observation confirmed no generated products before the explicitly admitted second attempt. The populated namespace has not been replayed.

## Independent custody and return

The independent retained-failure reader ran once at 08:58:58.752145–08:59:00.309985 UTC, provider exit 0 / 1.66 seconds. FINAL-READER-RAW.json preserves all 127,017 bytes. It verified all 27 source files and three command streams, the complete 92-file/25-directory snapshot, four empty samples of the known 31 process births / 31 groups / 30 sessions, and both original lock releases. The reader explicitly retains `originalProducerAccepted: false`.

A separate finite reader observed the final reader's exact PID/birth/group/session scope absent twice, at 09:01:06.912444 and 09:01:07.164670 UTC; provider exit 0 / 0.56 seconds. This qualifies that known reader scope, not the observing carrier's own later return. It does not recheck locks or execute tests.

FINAL-ACTUAL-PEER.json is the independent whole-byte review `a9f0f5ff244fe0c5b94d6442099493c9985aa34e`. PRODUCT-PEER.json separately verifies the actual product oracle, PBX preservation and eight outcomes. Stage receipts, reader sources, providers, generation inputs and all three command logs remain available here. Raw JSON is retained byte-for-byte; nanosecond integers must not be rounded through a JavaScript parse/re-serialization.

## Acceptance boundary

The physical execution used the isolated source composition based on Hanlin `85d524c2ac297c19f0abe03bec764d4ec928e12a` plus the reviewed supporting files, and the immutable SDK above. It is not a whole-commit acceptance result for the receiving parent or the newly published PR head.

Native compilation, AppIntentsTesting, real Shortcuts execution, interactive Snippet, Share Extension-to-next-action flow, physical iPhone/iPad, signing, Archive, Apple Validation and TestFlight for this composition are **NOT_RUN**. Earlier Share19 portable acceptance and earlier SDK results retain their own source identities. No historical 51-test or 15-test cohort is credited to this candidate.

This is a reviewable Draft integration with actual product outputs and honest evidence. It grants no Main merge, native capacity, release ownership or failed-gate promotion. The existing Expo output-protection work and all previous Evidence subtrees are preserved.
