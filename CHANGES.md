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

## 2026-12-27: An embedded chat leaves the host's tab bar alone

- **Before:** on an iPad the chat asked for the tab bar to be shown, also inside a host app. A host that hides its
  tabs behind an open book then had two answers for one bar, and the layout could change back and forth.
- **Now:** the chat sets the tab bar only in Hanlin's own app. With a conversation lifetime, so in a host, it sets nothing.
- **Why:** the tab bar belongs to the host.
- **Do not break:** do not answer with `.automatic` in a host: it still counts as a preference.

## 2026-12-27: The composer no longer rereads every tool while it is drawn

- **Before:** each drawing pass of the message field built the list of tools, skills, mini apps and agents again,
  and read every tool's on/off setting several times. During an animation or a layout change this kept the main
  thread busy, and on a slow device the whole app stopped responding while the chat was open.
- **Now:** the views use `HanlinComposerCapabilities.mountedCatalog` and `eligibility`, which keep the result until
  a registry, a setting, the models or the language changes.
- **Why:** the lists almost never change while a chat is open.
- **Do not break:** sending a message still resolves a fresh `catalog(in:)`. A new source of capabilities must be
  observable, or the kept list will not follow it. Guarded by `HanlinComposerCapabilityIntegrationTests`.

## 2026-12-27: Closing a chat inside a host app

- **Before:** when the host closed its panel, the chat view tried to save as it disappeared. The panel was already
  closed, so the save was refused, and the refusal also shut down the writer that the final save needs. The final
  save failed and the host could not open a chat again.
- **Now:** a view whose panel has closed leaves the save to the retirement of its `HanlinConversationLifetime`.
- **Why:** closing and opening the chat again must work, and the last draft must be kept.
- **Do not break:** a refused save still retires the writer everywhere else. The host must still retire the lifetime.
  Guarded by `HanlinConversationLifetimeTests.viewDisappearingAfterItsSurfaceClosedLeavesTheFinalSaveToRetirement`.

## 2026-12-27: Searching the model picker

- **Before:** after scrolling "All Models", a search kept the old scroll position, so its first results were
  hidden above the list.
- **Now:** each change of the search text starts the list at the top.
- **Why:** it looked as if the search had missed the model.
- **Do not break:** the search field stays outside the list, or it loses the keyboard on every letter. Guarded by
  `test_model_search_starts_at_the_top`.

## 2026-12-27: Opening the embedded assistant

**The app stopped when embedded Node started**
- **Before:** Node starts for the first tool server, shortly after the assistant opens. This Node build reserves a
  4 GiB block of address space. In a host app without the Extended Virtual Addressing entitlement an iPad can refuse
  it, and the engine then stopped the whole app. The simulator does not have that limit.
- **Now:** `HanlinNodeStart` tries the same reservation first. Without room, tools that need Node report an error and
  the rest of the app continues.
- **Why:** an optional engine must not close the app that hosts it.
- **Do not break:** keep the check before the engine thread starts, with the size V8 reserves including its
  alignment. It does not replace the entitlement: every host app needs it for Node to work. Guarded by
  `Scripts/SDK/tests/test_node_address_space.py`.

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

**Message after saving the user details**
- **Before:** the success and failure messages shared one flag. A successful save showed "Save Failed", and a
  real failure showed nothing.
- **Now:** the failure message uses `showToastError`, which the save already set.
- **Why:** the details were stored, but the reader was told they were not.
- **Do not break:** every alert in a view needs its own flag. Guarded by `test_alert_bindings.py`.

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

**Freezes while the chat, models and providers open**
- Repeated list scans, provider sorting and catalog decoding could delay opening. Move list credential checks, provider ordering and response decoding off main. Defer trace I/O and measure opening with payload-free signposts.
- Observe saves before publication. Recheck list handles after suspension and preserve choices on failed reads. Wait for pending edits before applying list visibility. Keep main-queue delivery and request-time checks.
- Guard deleted rows, catalog replacements and unsafe indices. Keep the original seeding, transactions, cleanup targets and send behavior.
- Show live providers while sorting. Resolve toggles independently, retry unavailable handles while active and stop on dismissal. A cancelled picker refresh no longer costs five minutes of cooldown.
- Measure synchronous search credential selection and Home model readiness separately. Preserve active manual priority and resolve the Home default before Send.
- Regression coverage includes opening, first-launch seeding, save delivery and publication tests. Possible causes of the iPad freezes and crash are addressed; the crash in the models window was not reproduced.
- The views use this work: `ModelsView` hides models without a key in one background task per list instead of once per visible row, `APISettingView` and `SettingsView` read key presence off main, and `ChatView` no longer fetches models and user details twice. Before, every row that appeared repeated the scan of all models with a Keychain read for each.
- **Do not break:** a Keychain read that fails must not hide a model or close a provider's switch for good, and searching the model list must not take text ranges from a lowercased copy of the name.

**SDK installation with the published NodeMobile host**
- **Before** — Background compact publication changed two fingerprinted scripting files. The installer rejected the published MiniApp SDK.
- **Now** — Restore the original runtime. The host publishes synchronously from a fresh committed context. Startup can publish twice and credential reads can block. Route editor and platform setup calls through the same service.
- **Why** — The locked NodeMobile support ZIP contains RuntimeHostResources.zip. Its MiniApp SDK manifest records the exact source fingerprint, including four prepared documents. Test that value against installation inputs and bind the offline receipt to the ZIP checksum.
- **Do not break** — Keep archive validation, locks and source coverage intact. Reject obsolete queued publishers, keep draft endpoints out of published settings and export only handles for protected keys.

**Save notifications in the embedded assistant**
- **Before** — Every SwiftData save in the process scheduled agent work and compact configuration publication.
- **Now** — On OS 27 and later, check the store and entity of inserted, updated and deleted identifiers.
  Below OS 27 every save is still delivered because the store lookup is unavailable.
- **Why** — Saving unrelated host or conversation data does not change these settings.
- **Do not break** — Deliver uncertain notifications, including invalidations. Keep credential removals,
  hidden models and changes to ordering, prompts and agent queues visible from any context of the store.
  Keep main-queue delivery and synchronous publication from committed rows. The exact-count test uses a
  private notification center so concurrent saves cannot affect it.

**Preload during chat creation and application preparation**
- **Before** — Checking for the native model and any provider skipped repairs after individual deletions
  and missed pending edits. Warm scene changes also read the store again.
- **Now** — First preparation and each chat creation run the full synchronous pass, including the original
  pending-edit checkpoints. Only changed fields are assigned and clean contexts skip saving. Warm scene
  changes reuse the existing preparation task without extra preload reads.
- **Why** — Neither two surviving rows nor save notifications prove that all catalogs and credentials are
  current. Opening the first chat can still scan the catalogs twice.
- **Do not break** — Restore missing built-in providers and independently emptied search, tool, prompt
  and user data. Retry incomplete passes at the next preload. Keep search reconciliation, cleanup and
  Home selection synchronous and in order.
