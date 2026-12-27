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

## 2026-12-27 · External host catalogs and iTorah account credentials

The integrated bridge had fixed discovery and dispatch cutoffs. Reuse the scoped cov05 catalog,
registration and cursor work (6245871c0 through 1767b8a1b) and add a native credential provider
for the enrolled account. It exchanges only the current account session for the exact device
audience. Keep original dispatcher, live revocation, pagination and session/scene checks intact.

## 2026-12-27 · SDK pin verification

The integration base recorded an obsolete PresentationSDK manifest digest and source count.
Regenerate the canonical receipt with Scripts/SDK/generate_manifest.py so consumers can verify the
bridge pin. Test every recorded input against the checkout. Keep provenance rejection intact.

## 2026-12-27 · Product routes on the existing gateway

The server exposed only /mcp, used opaque names and assumed a local namespace account equalled
the iTorah identity. Expose registered product routes and aliases, match exact account-authorized
device grants and use collision-safe catalog names. Keep per-request introspection, authorization
before dispatch and result delivery, original action IDs, pagination and legacy Lorvex Cloud.

## 2026-12-27 · Live device enrollment
Introspection already guarded dispatch and result delivery, but a caching intermediary
could return an earlier enrollment. Explicitly bypass caching on every check. Preserve
the live authority lookup on queued and in-flight calls and the existing grant checks.
