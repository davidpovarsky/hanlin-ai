# Handoff: opening the assistant and the model pages (2026-12-27)

**Do not merge this branch.** It exists only to pass on unfinished work. Its product code is `codex/asufot-models-20261227` at `3be0e3dcdb14b52f252a10fc3d439f5c2baae517`, unchanged. Only this file and `handoff/` are added.

## Files

- `handoff/ui-handoff.patch`: view edits in five files. Fits `3be0e3dc`. The branch must not ship without it.
- `handoff/ui-handoff.md`: what each view edit does and why.

## State

- The branch contains `fix/asufot-ipad-20261227` at `12b298f4`. That branch belongs to other work; do not change it.
- The last independent review of `3be0e3dc` and the patch found no open blocker. It was a review by reading.
- Only 10 checks of the source text ran. The Swift tests never ran and nothing was compiled with the Apple SDK.
- Possible causes of the freezes and the crash are addressed. **The crash in the models window was not reproduced.** Do not record it as fixed.
- Two attempts to move key checks to the background (search reconciliation and the Home model) were withdrawn, because every correction opened another gap. Both reads are synchronous again and have signposts. Measure them on a device before trying again.
- Do not put another `NavigationStack` around the settings pages. Two nested ones merge, and the pages then read the host's store.

## Remaining, in order

1. Compile and test with the Apple SDK, with the patch applied.
2. Run `HanlinApplicationToolContributionTests`, `HanlinOriginalToolExecutionTests` and `HanlinApplicationSaveObserverTests`. Their compile errors were fixed in `9fe988d6`, which was never compiled. The same fix is in `12b298f4`.
3. Measure the two signposts while the chat and the model pages open.
4. Merge only with the owner's approval.
