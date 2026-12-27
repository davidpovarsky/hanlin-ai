# Changes

Every fix, addition or adjustment is recorded here in the same commit. Read the entries about an area before
changing it. Do not undo what is recorded here without the owner's approval.

## 2026-12-26: One revision that Asufot can build from

**Final check before a contributed read is delivered**
- **Before:** Asufot pinned a revision without `HanlinApplicationReadDeliveryAuthority`. Its build needed a patch
  pasted in by hand.
- **Now:** the check is merged together with the main-queue delivery of SwiftData save notifications.
- **Why:** a host must build from its lock file alone, and a read must not be delivered after its permission or
  source changed.
- **Do not break:** the check stays synchronous until the result returns. Save notifications reach the main queue
  before the main-actor callback, or every Asufot reader crashes. Guarded by
  `HanlinApplicationToolContributionTests` and `HanlinApplicationSaveObserverTests`.

**Documents the published Node host depends on**
- **Before:** the repository cleanup on the fix branch had removed 11 files from `docs/miniapp-sdk`.
- **Now:** they are back, unchanged.
- **Why:** the published package fingerprints them, and the installer rejects it when one is missing.
- **Do not break:** do not edit or remove them until a new package is published. Guarded by
  `Scripts/SDK/tests/test_published_documentation_inputs.py`.

## 2026-12-27 — Opening the embedded assistant

**Model and provider data for the lists**
- Previously, appearance could turn an unreadable handle into a persisted hidden model. Provider redraws resolved keys and transformed both names for each comparison.
- Added an asynchronous presence check per distinct protected handle, scoped by store and credential kind. Only the handle and presence classification survive the read. Model reconciliation rechecks live rows and writes at most one batch in a clean context. Provider ordering transforms each first company label once off the main actor and returns store identities. Claude still needs to connect these helpers to the views.
- Keep locked or delayed references selected, empty values distinct from read errors, original whitespace rules, duplicate-company handling, local and native eligibility, and request-time verification. Never save another owner's pending edits during reconciliation.
- Covered by `HanlinAssistantOpeningTests` and `test_assistant_opening.py`.

**Compact publication and opening measurements**
- Startup scheduled and explicitly performed the same publication. Activation and saves also resolved handles on the main actor.
- Explicit bootstrap publication supersedes the queued copy. Overlapping publications share preparation. Protected reads run off the main actor, then current service generation, handles and rows are checked before synchronous publication. Added fixed-name signposts for preparation, foreground handling, preload, chat model readiness, compact publication, presence, ordering and visibility.
- Preserve main-queue save notification delivery, revocation during suspension, protected reference-only export, legacy compatibility and the editor's synchronous retry path. No credentials or row payloads in logs or signposts.
- Covered by `HanlinScriptingPlatformCompositionTests`, `HanlinAssistantOpeningTests` and `test_assistant_opening.py`.

**Catalog, selection and picker**
- Startup built the entire model catalog twice. Default selection sorted all rows for one result, explicit selection checked unrelated model folders, and the local directory lookup forced the first URL. A legacy cache could read a deleted row's UUID. Ambiguous IDs could select the first match.
- Number fresh catalog rows in place, find the stable minimum, limit explicit resource checks to the requested identity and use Foundation's application support URL. Remap legacy selections by live object identity and reject ambiguous UUID selections. Reject invalidated models before reading their fields, including on error paths.
- The picker held rows across a network request and compared every catalog entry with every target. Decode and bind provenance off the main actor, then index still-live original targets by exact name and legacy suffix. Preserve provider and response provenance checks, ordering, original indices, UUID authority and all resource admission checks.
- Covered by `HanlinAssistantOpeningTests` and `test_assistant_opening.py`.

**Preload and diagnostics**
- Duplicate user cleanup could mutate a discarded row. Search reconciliation reread active credentials and inspected rows after deletion. Diagnostics initialized a directory synchronously, and preload logs could read deleted fields or print raw persistence errors.
- Clean only the earliest retained user, partition live search rows before deleting duplicates and inspect each manual row at most once. Defer directory work to the first queued log write and omit deleted fields and error payloads.
- Preserve manual search choices, automatic fallback rules, orphan cleanup and protected trace writes. Covered by `HanlinAssistantOpeningTests` and `test_assistant_opening.py`.

**Very short voice messages**
- **Before:** the waveform of an expanded voice message with fewer than 64 audio frames used a range that ended
  before it began. Opening that chat stopped the app.
- **Now:** `HanlinWaveform.peaks` gives a flat bar where there is no audio.
- **Why:** the number of bars is fixed, the length of a clip is not.
- **Do not break:** always return one value per bar. Guarded by `HanlinWaveformTests`.

**One background for the assistant panel**
- **Before:** the panel's top row had no background of its own, so it showed the inspector's grey above the
  conversation's system background.
- **Now:** a host can set `panelBackground`, which is drawn behind the row and the content.
- **Why:** the row looked like part of another screen.
- **Do not break:** nil keeps the system material, as existing hosts expect.

**Identifiers for the provider list**
- **Before:** the provider link and its rows had no accessibility identifiers.
- **Now:** `hanlin-providers-link`, and `hanlin-provider-` followed by the company on each row.
- **Why:** a host can check, in any language, that a page opened from settings reads this SDK's store. SwiftUI
  merges a `NavigationStack` nested in the host's own stack, and pushed pages then read the host's store.
- **Do not break:** Asufot's interface tests use both identifiers. `HanlinSettingsView` brings its own
  `NavigationStack`, so present it without another one around it.

**Test files that did not compile**
- **Before:** four compiler errors in `HanlinApplicationDisplayedSourceTests`,
  `HanlinApplicationSourceAssociationTests` and `HanlinApplicationSaveObserverTests` stopped every application
  test from being built.
- **Now:** the missing `try` markers are added, and the off-main check uses `pthread_main_np()`. One combined
  expectation is split in two. The assertions are the same.
- **Why:** the tests that guard the read-delivery check and the save observer could not run.
- **Do not break:** the save observer test must still prove that the notification is posted off the main thread.
