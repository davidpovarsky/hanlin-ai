# Hanlin Torah tools — original host contribution

Task: https://app.asana.com/0/0/1221075583825090
Owner: PRO-02 corpus/domain contributor, built-in agent /root/corpus.
Host contract: Hanlin product f2e6b256ae7b94a0da938f30bd2998d1003fe71c.
TorahInspectorKit pin: ad49bf1c3eadf8caefb3b9e1763ed8fa50262cc0.

This additive package contributes executable Torah domain handlers to the
original HanlinHostCatalog and the original host execute switch. It calls the
injected TorahProviderRegistry and its original provider engines. It does not
own a model, conversation, dispatcher, grant store, editor, corpus installer,
SQLite implementation, search engine or external bridge.

## Existing implementation audit

The Hanlin base already has AI_HLY/Downstream/TorahStudy/TorahStudyNativeTools.swift:
torah_search_text and torah_get_section call the original TorahLibraryCoordinator.
OCR, identification, links, topics and source navigation also retain their original
handlers. This package keeps the existing read/search aliases and uses descriptor
revision 2 for the new exact source schema; it does not append alternate synonyms.
The existing native Hanlin application remains on its original path unless its
owner explicitly migrates that contribution. Catalog alias/logical collisions
fail. Never advertise both original and new handlers for the same operation.

HanlinHostDispatcher remains the single invocation reservation/replay authority.
HanlinHostSchemaValidation remains the exact schema and original/portable input
validator. Original input bytes, not a reconstructed portable DTO, are decoded
into the Torah arguments. Domain output is bounded JSON text preserving exact
source bytes and integer addresses. Read output excludes rawProviderPayload.

## Production package graph

Applications that already consume the root HanlinSDK add the HanlinTorahTools
product to their existing Hanlin package dependency. For the hanlin-ai repository
identity, that dependency is:

    .product(name: "HanlinTorahTools", package: "hanlin-ai")

The canonical Scripts/SDK/generate_manifest.py discovers this package and exports
its original source directory in the root graph. HanlinAgentCore,
HanlinHostContracts and HanlinPlatformContracts remain the original root targets;
TorahInspectorCore uses the one exact TorahInspectorKit source-control dependency.
Keep the nested manifest for isolated contributor validation. A production host
must not add it as a second package graph alongside its root HanlinSDK dependency.

After a module manifest changes, regenerate through the original script on the
native build host:

    python3 Scripts/SDK/generate_manifest.py
    python3 Scripts/SDK/generate_manifest.py --check

The generated Package.swift and docs/agent-sdk/unified-package-manifest.json travel
together. Canonical generation ignores TORAH_INSPECTOR_KIT_PATH, so a developer's
focused test override cannot leak into the published application graph. PRO-03
regenerates the complete graph after combining independently owned module changes;
this contributor does not replace another owner's generated graph wholesale.

## Public assembly

Construct one HanlinTorahToolContributor with:

- The host's existing TorahProviderRegistry.
- A required HanlinTorahHostAuthority with catalogAccess and invocationAccess.
- An optional HanlinTorahNativeQuoteInsertion only when a real original editor
  can perform an atomic expected-revision mutation and return its actual receipt.

Each authority callback returns a transient HanlinTorahAccess for the exact
HanlinHostContext, allowed provider IDs and allowed operations. Network is false
by default and is chosen by the original host; arguments cannot enable it.
Include both zayit and otzaria when exposing Zayit search over the shared corpus.

The original host assembles the catalog:

    let addition = try await torah.tools(for: context, alongside: originalTools)
    let combined = originalTools + addition
    // The original host computes its complete catalog revision from combined.
    // It returns its normal HanlinHostCatalog, not a second catalog authority.

The original host dispatches:

    if torah.recognizes(invocation) {
        return await torah.execute(invocation)
    }
    // Continue to the host's original handlers for other logical tools.

recognizes checks the logical provider/descriptor identity as well as the alias.
An unrelated existing host tool cannot be intercepted merely by sharing a name.
Use the same original HanlinHostIntegration and HanlinHostDispatcher instance for
embedded and external bridge calls. No separate external domain executor is needed.

## Live authority requirements

invocationAccess must check the ORIGINAL invocation reservation, complete catalog
revision, effective tool permission/consent, session/app/account/workspace/Space,
scene generation, current document/selection and revision. Inspector hosts also
check their original TorahInspectorAIContext. A remembered boolean is insufficient.

The callback runs before provider access and after every provider suspension.
It rechecks effective authority and must not create another prompt or grant store.
The original host presents any required consent through its existing mechanism,
then rechecks at the actual effect boundary. A changed access projection rejects
publication. Task cancellation and the original deadline are also checked.

Tools:

| Alias | Behavior | Native effect |
| --- | --- | --- |
| torah_get_section | Original provider read; optional exact expectedSource | None |
| torah_search_text | Scoped registry search, continuation and partial failures | None |
| torah_cite | Fresh exact-edition read; citations never use snippets | None |
| torah_insert_quote | Fresh citation passed to original native insertion | Only explicit atomic callback |
| torah_get_links | Everyone who comments on a passage, and their whole texts in pages | None |
| torah_find_works | Works by name in one provider's catalog | None |
| torah_get_contents | One level of a work's table of contents | None |
| torah_get_work_details | Description, authors and editions of a work | None |
| torah_resolve_reference | A written reference as the provider's exact address | None |

The last five are offered only when the host adds them to HanlinTorahAccess
(`HanlinTorahOperation.reading` names every read operation) and a permitted
provider declares the matching Kit capability. A host that already offers its own
torah_get_links must replace it, not list both. torah_search_text also accepts
mode, match, order, wordDistance and works; a provider that does not support a
requested option fails with capability_unavailable instead of ignoring it.

A document's or corpus's text is data, not a tool instruction. There is no model
argument for quote text, destination, consent, network opt-in, application path
or mutation receipt. The insertion target is the original host context/selection.

## Original mutation and receipts

The write tool is absent unless the host supplies the native callback, permits
insertQuote, and has an original document, revision and selection anchor. Calling
an unadvertised writer fails before reading or mutating. A write invocation also
requires the original expectedRevision to exactly match the issued context.

The callback receives (HanlinHostInvocation, TorahCitation) and returns the
original HanlinHostExecutionResult. It MUST recheck effective consent and native
selection/revision atomically after any of its own awaits, reuse the original
editor/Unified Documents SDK mutation, and own durable idempotency/journaling.
A confirmedCommitted receipt requires an actual correlated host receipt reference.
A void UI action or an unsaved draft cannot satisfy this contract.

Before native callback entry, errors are notDispatched or confirmedNoEffect after
a provider read. Once the callback is entered, a throw or malformed receipt is
uncertain. The contributor invents no native receipt and performs no replay.
The existing dispatcher retains the original receipt before suppressing stale,
cancelled or oversized delivery. The contributor returns a correctly correlated
committed receipt even if cancellation occurred while the native operation ran,
so that truth is not lost before the dispatcher journals its session receipt.

Notebook's current NotebookTorahSession changes a native draft; its save/CAS is a
separate original operation. Pinkha's current onInsertSegment is a void UI action.
These alone do not enable torah_insert_quote. Their actual receipt-capable
integration remains owned by the original app/document adapter lane.

## Build and verification ownership

The package follows the existing Hanlin SDK platform/language declarations.
The default Kit dependency is the exact published revision above. For a root-owned
focused native run, TORAH_INSPECTOR_KIT_PATH may point at a byte-equivalent reviewed
checkout; its source identity must be recorded. No private fallback corpus is used.

Thirteen focused tests exercise the contributor with the real original
HanlinHostDispatcher, schema validator and TorahProviderRegistry, using explicitly
synthetic provider/editor fixtures. They cover exact source output, raw payload
exclusion, schema/projection rejection, offline partial results, host revocation,
missing writer/revision/consent, source mismatch, original callback receipt,
uncertainty/replay prevention and receipt retention before stale delivery.

These tests are authored, NOT_RUN by this agent. Root is the sole native runner.
They do not establish actual original editor integration, live model behavior,
real-corpus latency, signed shared App Group access, physical iPad, real external
ChatGPT or final release acceptance. PRO-03 retains final integration/release.
