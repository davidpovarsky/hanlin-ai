# Direct Shortcut pre-cancellation source proposal

The retained `HanlinScriptingPlatform.executeShortcutCommand` adapter can enqueue a valid command before PR53's executor rejects an already-cancelled caller. Its error then leaves a queued, unclaimed invocation. This packet adds the existing-style cancellation check immediately before enqueue, after the original preparation and store/executor availability guards.

## Exact source scope

Base: `87a53f1d74dc774ef6893898abfa64e360f235c8` (PR53). Two existing files only. The platform change is exactly 37 bytes; all other production bytes reverse exactly to `524b03a0e61a7a887a7c2a9d086de36352e0dfd1`. The test retains the complete 38,004-byte original as its prefix and appends one XCTest method. Five old methods remain; six are now declared. The existing Fixture, installed package generator, NativeScript factory and all old assertions are unchanged.

The current OS Run MiniApp Action uses `executeClaimedShortcutCommand`, which already checks cancellation after preparation. That route and PR53's executor/queue are unchanged. This is a correction to the retained direct API; it is not a claim of a newly reproduced OS intent failure.

## Regression intent

The new method uses the original app-hosted concurrency fixture. A separate Task cancels itself before entry. It first checks the original foreground-envelope rejection, then tries the valid command. The test verifies selected command/receipt/file absence, no native callback/window and unchanged unrelated record bytes. An uncancelled retry of the same command uses the factory's existing immediate mode, records success at attempt 1, and preserves the exact result/terminal bytes on duplicate delivery. There is no timing sleep or replacement executor.

The intended baseline is old platform `524b03a0e61a7a887a7c2a9d086de36352e0dfd1` with the new test and current PR53 executor `979bc9fde3703a9813044b83195caf1ddfc08496`. Queue mutation is an inference from source until that exact baseline actually runs. No baseline assertion count or pass is fabricated.

## Validation and limits

Whole-source forward/reverse, original byte preservation, two strict patch hunks and all immutable Git readbacks are metadata/source checks only. Compiler, baseline, candidate, native, physical Shortcuts and system following-action acceptance are **NOT_RUN**. The selected test requires the real MiniApps app host and original NativeScript resources; the package-only PR53/Platform route cannot replace it. The existing paired/native fixed selector lists do not name this suite, so actual focused route binding remains a Root-owned prerequisite.

The guard preserves original preparation checks and the uncancelled validation/execution path. A pre-cancelled caller no longer reaches later queue validation or persistence. No atomic cancellation guarantee, rollback, new queue, foreground fallback, renderer, runtime or controller is introduced.

Root authorized this isolated source proposal and coordinates external owner composition. No workspace, host, ref, tree, commit, release or test operation occurred. Asana's broader Shortcuts/Share and Long Running gates remain open.
