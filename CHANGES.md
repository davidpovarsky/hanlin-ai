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

**Protect host transactions and user choices**
- Preload checkpointed host changes, chat insertion saved the shared context, and even rejected metadata could save unrelated edits. Production preload now uses a private writer and defers when the host is dirty. Direct preload helpers and catalog application also defer on pending changes. Chat creation in that case reads committed configuration, saves separately and attaches the new record back to the caller.
- Duplicate cleanup could touch a discarded user. The substring migration could erase legitimate names on the retained user. Keep the earliest user and clear only retired IDs absent from the live catalog. Preserve live custom models, test fixture bootstraps, original associations, normal orphan cleanup and the host's pending transaction on success and failure.
- Search reconciliation could reread credentials and inspect deleted rows. Partition rows before deletion and check each manual provider at most once. Preserve active manual choices and automatic fallback. Diagnostics now defer directory creation to the first queued write. Keep persistence errors, credentials and deleted fields out of logs.

**Model and provider lists**
- Appearance could persist hidden models on Keychain failure. Provider redraws resolved secrets and repeatedly transformed names. The new workers probe each distinct handle once per snapshot and transform each first company label once off main. Reconciliation retries when protected handles rotate, checks committed provider state, and writes at most one batch in a clean context.
- Keep unavailable reads distinct from confirmed empty values. Preserve original whitespace rules, store and credential-kind boundaries, duplicate companies, local and native eligibility and request-time verification. Never retain resolved values for list state. The view integration is pending.

**Compact configuration and lifecycle**
- Startup duplicated publication and installed the save observer after runtime preparation. A save during preparation could be missed. Register before the first publication, preserve main-queue delivery and coalesce overlapping publications. Fixed-name signposts cover lifecycle, bootstrap, readiness, publication, presence, ordering and visibility.
- Publication could pair an unconfirmed URL with an old credential or include a disabled provider. Synchronous and asynchronous publication now use fresh committed rows and exclude disabled providers. Recheck generation and handles after suspension. Keep URL edits in the credential draft until explicit Save, fail closed on unrelated pending edits and keep publication retry separate from credential mutation. Explicit test and discovery can use the draft once the editor is connected.
- Preserve locked references, reference-only export for protected records, legacy compatibility and revocation. No row values in signposts.

**Catalog, selection and first send**
- Startup built the catalog twice, sorted it for one result, checked unrelated resource folders and forced a directory URL. Number rows in place, use a stable minimum, restrict explicit resource checks to the requested identity and use Foundation's application support URL. Decode OpenRouter metadata off main and index live targets by exact and legacy names. Preserve response provenance and capability checks.
- A deleted row could be read from cache and a repeated UUID could select the wrong provider. Reject ambiguous automatic and explicit selections, match legacy rows by live object identity and expose persistent identity alongside UUID for observation. Keep the original indices for compatibility.
- A reorder between submission and registration could change the first send. Carry the chosen UUID through creation, registration, input confirmation and dispatch. Recheck the mounted selection before transferring payload. Never overwrite a conflicting persisted selection. Preserve draft recovery, imported repair ownership and single-send behavior.

**Integration and regression tests**
- The list, settings, endpoint editor, catalog observer, imported first-turn and chat selection call sites still need the companion view edits. The existing view paths remain active until integration.
- The rotation fixture previously changed only a pending handle. It now commits the replacement during the generation recheck so publication must read the new handle. The oldest-user fixture now uses two real retired defaults. Separate tests protect unconfirmed edits and custom names. Keep the reread, secret exclusion and retained-user assertions intact.
- Behavioral coverage is in `HanlinAssistantOpeningTests`, `HanlinApplicationSaveObserverTests`, `HanlinComposerInputCommitTests` and `HanlinScriptingPlatformCompositionTests`. The Python source checks cover structural constraints only. Apple compilation, simulator timing and device diagnosis remain outstanding.
