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

**Test files that did not compile**
- **Before:** four compiler errors in `HanlinApplicationDisplayedSourceTests`,
  `HanlinApplicationSourceAssociationTests` and `HanlinApplicationSaveObserverTests` stopped every application
  test from being built.
- **Now:** the missing `try` markers are added, and the off-main check uses `pthread_main_np()`. One combined
  expectation is split in two. The assertions are the same.
- **Why:** the tests that guard the read-delivery check and the save observer could not run.
- **Do not break:** the save observer test must still prove that the notification is posted off the main thread.

## 2026-12-27 — Opening the embedded assistant

- Repeated list scans, provider sorting, catalog decoding and duplicate startup publication could delay opening. Move list and compact credential probes, provider ordering and response decoding off main. Reuse startup work, defer trace I/O and measure opening with payload-free signposts.
- Observe saves before publication. Recheck handles after suspension, read committed data for asynchronous publication and preserve choices on failed reads. Wait for pending edits before applying list visibility. Keep main-queue delivery and request-time checks.
- Guard deleted rows, catalog replacements and unsafe indices. Keep the original seeding, transactions, cleanup targets and send behavior. The companion view edits are still pending.
- Protected search reads and compact Home resource checks could block opening. Finish seeding immediately, revalidate search rows after background reads and let explicit Home choices win. Send still checks readiness independently.
- Show live providers while sorting. Resolve toggles independently, retry unavailable handles while active and stop on dismissal. A cancelled picker refresh no longer costs five minutes of cooldown.
- Home used to drop early sends and treat an unreadable key as a completed check. Retry while active, respect explicit choices and run the original synchronous check on Send if needed. Never submit a placeholder or bypass authorization.
- An empty protected manual key could leave automatic search disabled. Keep manual priority immediately, even when locked. Restore automatic only if this check turned it off, confirms an empty or whitespace key and finds the choices unchanged.
- Regression coverage includes opening, first-launch seeding, save delivery and publication tests. The reported iPad failure remains unconfirmed.
