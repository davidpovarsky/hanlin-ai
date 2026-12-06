# Ask Hanlin — original conversation adapter

Task: https://app.asana.com/0/0/1220085834918274/f
Continuation: `conv-8c41bf36fbf9486abf72060e38d617e3`
Source base: `e414788966becca0d0f5565b7ac23aac7a473cf0`
Owner: `/root/backlog_product`

## Product implementation

`AskHanlinIntent` is an actual AppIntent registered in the original
`ChavrusaChatShortcuts` AppShortcutsProvider. It invokes the existing
`HanlinApplicationContextRegistry`, `HanlinApplicationContext` and
`HanlinConversationController`; it does not enqueue a text-only substitute,
create another conversation database, load separate credentials, or implement a
second provider/tool engine.

A prompt, multiple `IntentFile` inputs and URLs use the same original request.
Model/agent entities come from the original model catalog. A blank conversation
ID creates a conversation with the original readiness/selection policy; an
existing ID must resolve to the original current conversation in the selected
Conversation Storage mode. Saved Conversation remains the default; Temporary
Conversation uses the same application's detached conversation owner. The selected
model, capability revisions and model support are checked before send; actual
provider/tool authority and consent remain in the original execution path.

The original controller's accepted stream must finish successfully. Output is
built only from assistant rows in the actually admitted turn, retaining the
actual conversation ID, model routing name, model record ID and agent ID.
Previous answers, tool output, private reasoning, an enqueued request and a
failed/cancelled partial response cannot become a successful output.

## Apple output contract

The supported return type is `ReturnsValue<HanlinAskResponseEntity>`, a
`TransientAppEntity` with typed properties for response, conversation ID, status,
model ID, model record ID, conversation storage, schema version and versioned
JSON. There is no result database.

| Mode or choice | Result |
| --- | --- |
| Return Only | Returns the actual answer with status `success`, without a response choice panel. |
| Show Response → Ask More | Returns the same answer and ID with status `success`; the Shortcut owns any next prompt/loop. |
| Show Response → Finish | Returns the same answer and ID with status `finish`; a temporary conversation closes after its explicitly returned documents have been retained. |
| System dismissal, cancellation or real failure | Propagates the actual cancellation/error; never converted to `success` or `finish`. |

The response panel uses Apple's
[`requestChoice(between:dialog:view:)`](https://developer.apple.com/documentation/appintents/appintent/requestchoice(between:dialog:view:))
with two ordinary `IntentChoiceOption` values. There is no `.cancel` option and
no hidden request loop. Choice buttons belong to the Apple host, outside the
SwiftUI content. Their actual layout requires device acceptance.

SwiftUI response content uses Hanlin's original `applogo` asset and
`ChatMarkdownView` over the public `HanlinMessageMarkdownView`, preserving the
original paragraph, code, math, link and citation implementation. The preview
receives only immutable assistant snapshots from the admitted turn. Citation
provenance comes from the original `HanlinMessageCitations` adapter; raw agent
transcripts are not added to the public response JSON. Remote Markdown images
are disabled in the system preview. Apple controls the primary response panel;
original optional source/link presentation still requires actual host acceptance.
Tool approval, when required by the original policy, uses
the actual pending approval ID and original `answerApproval`; Return Only
throws an actionable interaction-required error instead of granting permission.

`openAppWhenRun` is false. This does not claim successful cold, locked or
background execution before device verification; absence of the original
application context is an actionable error.

## Input and cancellation ownership

Security-scoped URLs are held during input reading. For saved conversations,
images keep their original
bytes and are decoded by the existing controller. Documents are copied, using
file coordination for URL inputs, into the existing `SharedChatAttachments`
location before the OS can release the Shortcut input. Filenames use only the
last component and each file has its own owned directory.

In the saved path, before the original controller accepts a request, rejected
input storage is removed. Once it accepts the request, documents remain available even if
generation fails before provider admission: the original pipeline can retain
an error/history row during preparation. Cancellation cleanup never removes
those retained attachments.

When a host approval callback fails, cancellation applies only if the original
controller is still streaming the captured admitted UI run. A stale callback
cannot stop a later run on the same conversation.

Capability entities include the exact original reference revision in their
serialized selection ID. Re-querying a saved selection cannot silently grant
a newer Skill revision. The original catalog validates the resulting attachment;
no permission, global preference or tool installation is changed by selection.

## Current limits requiring continuation

- The temporary continuation uses the original detached row owner, namespace,
  projection, attachment lifetime and cancellation boundaries described below.
  Its source review and partial core runtime evidence do not establish the new
  front-door cases or seventeenth AppIntent parameter; their native acceptance
  remains pending until separately recorded.
- The isolated selected-only continuation is implemented through the original
  request, canonical authority and child factory. Its eighteen new focused cases
  passed the focused native gate below; system/device and release acceptance remain separate.
- Knowledge, temperature, topP and maximum output tokens are now forwarded to
  the original conversation request. An omitted override preserves its existing
  saved/default policy; provider validation and provider-specific omission remain
  in the original engine. Temporary requests use the same model policy.
- Versioned JSON preserves the actual retained native-UI and presentation
  payloads. Original citation projection is now connected in the preview; its
  system presentation and host support for every native/OpenUI/A2UI block still
  need further acceptance.
- Actual application metadata extraction now passes as recorded below. Shortcuts
  indexing, real model/tool execution, chained conversation continuity, both choice branches, system
  cancellation, approval, attachment-only/multi-file/PDF/image input,
  background/locked behavior and Hebrew/English accessibility need native
  system/device evidence. The task stays open until those gates pass.

## Verification and preserved evidence

Eight focused Swift Testing methods / eleven cases are authored in
`AI_HLYTests/HanlinAskShortcutsTests.swift`. They cover admitted-turn identity,
all non-completed states, missing routing identity, Finish and versioned JSON,
revision-bound entity IDs, actual file copying/cleanup and retained preview
identity without previous/tool/private-transcript leakage. They are not counted
as runtime passes before execution.

The original AppIntent resource generator, unified package generator and Xcode
project generator have run and their checks pass. The package delta was verified
to be exactly the three new production Swift source members; removing those
three entries restores the original Package.swift byte for byte. Canonical
localizations and the generated AppIntent catalog retain English, Hebrew and
Simplified Chinese.

Native compiler boundary attempts use Xcode 27.2 / 27B52 and the immutable
original e414 simulator modules. Original C/C++/Expo/Python module maps and
package/compiler settings are used; outputs and caches are separate. Each
attempt records its exact source bytes, adapted import prefix, compiler
command, toolchain, module hashes, diagnostics and owned process-group closure.
This is a compiler boundary check, not a full application build or runtime test.

Evidence roots:

- Mac1 `/Users/m1/builds/hanlin-ask-shortcuts-8c41bf36/evidence/`
- Mac2 `/Users/m1/builds/hanlin-ask-shortcuts-8c41bf36/native-boundary-attempt01/`
- Mac2 `/Users/m1/builds/hanlin-ask-shortcuts-8c41bf36/native-boundary-attempt02/`
- Mac2 `/Users/m1/builds/hanlin-ask-shortcuts-8c41bf36/native-boundary-attempt03/`

Attempt01 resolved the complete original application module and found two
missing throwing-call markers in this new adapter; both product errors were
corrected. Attempt02 stopped before source checking because a cloned Clang PCM
retained its original module-cache path. Both failed attempts and their logs are
preserved; later attempts use a fresh isolated cache. No runtime or metadata
success is inferred from these attempts.

Attempt03 passed both native compiler stages on 6 December 2026 at 07:58 UTC:
37.288 seconds to emit the three original Ask source files and the existing
AppShortcutsProvider registration, then 3.038 seconds to typecheck all seven
methods / ten authored cases. The original full application module and C/C++
headers were resolved with the real iOS 27.2 SDK; both owned process groups
closed. RESULT.json SHA256:
`07a0a4a087a3d33e85334549d2497b8069d9973923031022909c927a82f966cc`.
PREPARATION.json SHA256:
`c20f315a9ce14352c815ebf3cd60d0d528a93b8dde1fcccee70516ae28b248a9`.
This evidence is a native source/typecheck pass. Runtime tests executed: zero;
AppIntent metadata extraction and system/device acceptance remain pending.

## Advanced request and citation continuation

After the foundation commit `5d915aa170bed84f5c248bda60116268768bbed3`, the same
AppIntent exposes Knowledge and optional temperature/topP/maxTokens. It passes
these values into existing `HanlinConversationRequest` fields without a second
provider adapter or new model preferences. Knowledge uses the original model
support check used by the controller. No session/controller/permission source
has changed in this continuation.

The response view keeps the actual per-message snapshots instead of flattening
every answer into one presentation identity. Existing source references,
transcript anchors, URL validation and Hanlin Markdown/citation presentation
are reused directly. The versioned output contract and the two ordinary Apple
choices remain unchanged. Full interactive rich blocks are not claimed.

The advanced source localization generator projected 117 keys, retaining all
previous entries and en/he/zh-Hans translations. The earlier attempt03 compiler
evidence applies to the foundation source only.

## Original native Ask acceptance

Source `84b8d5702c1f18b498ffbe981e65c2680ee52903` combines the published Ask
foundation/advanced source with the independently accepted AGENT10/Apple source.
The original full App unit host built successfully in 381.42 seconds. Its eight
Ask methods / eleven invocations all passed on 6 December 2026 at 09:12 UTC;
runtime took 70.29 seconds, all owned groups closed, and the simulator shut down.
No previously accepted 179 invocations were replayed.

The original strict verifier rejected the four enum argument URLs because
Swift Testing emitted exact UTF-8 hex of each enum spelling instead of a fixed
64-hex digest. The original failed receipt and verifier remain unchanged. A
separate qualification retained the exact verifier body and checked each of the
four declared source values against its complete URL identity; count, status,
duplicate, method, descendants and skip/failure checks remain intact. No tests
were executed again. Qualification SHA256:
`a11e63e7e090f8ddad124eb68a27ed345bdd4b8d9819b8ddfb1f57cab79586e5`.
Closed Products, descriptor, receipts and source custody SHA256:
`457c67f269ef09cb24cf82e1b02b0cc4a9da92dca7d534166d19eb54410e3de2`,
at Mac2 `hanlin-integration-unit-host-7d404929/closed-ask-shortcuts-custody-84b8d570/`.
This is native unit acceptance; it does not establish real Shortcuts UI,
AppIntent metadata/indexing, real provider execution or locked-device behavior.

## Selected-only original request restriction

Tool Mode offers Off, App Defaults and Selected Only. App Defaults preserves the
original request policy and additive per-message attachments. Selected Only
binds the exact selected references/configurations as an immutable request upper
bound. An explicit empty selection grants no tools or Skills, including meta
tool publication. Off passes that empty bound with tool use disabled. The public
conversation request defaults the optional restriction to nil, preserving
existing callers.

The original canonical resolver supplies actual tool aliases and logical tool
identities. Selected Skills use their original preferred tools and invocation
policy. Publication, search, original canonical dispatch, Skill loading/resource
access, refresh and MCP reconciliation all retain the same restriction. Refresh
can remove logical identities, never add them; reusing a model-facing alias for
another identity does not transfer permission. Selection itself runs no tool
and changes no global preference.

The original delegated factory binds each restricted child to its original
parent and passes the parent's effective logical-tool/Skill ceiling. The child
also remains subject to its own original agent profile and Host admission.
Parent revocation or expiration fails closed. Existing retained-agent, current
Host identity, cancellation and saved-profile validation remain in place.

Direct workflow Apple API steps are outside the current selectable canonical
tool schema. A restricted request therefore rejects that raw free-API route;
selecting a workflow does not grant every Apple operation its profile permits.
The same Apple capabilities remain available through explicitly selected native
tool wrappers. Default nil requests keep their original profile and Host policy.
The direct workflow path revalidates its original data owner, parent run, profile
and request restriction after receipt lookup, immediately before Host dispatch.

Skill policy and instruction loading can suspend. The same current request and
selected Skill are checked again after each suspension, before resource access
and before instruction publication. A source resource resolver can also revoke
its owner synchronously; its returned URL is revalidated before file access.
Cancelling one suspended child does not revoke the current parent.

The eighteen new singleton cases in `HanlinAskRestrictedCapabilityTests` exercise
the original canonical catalog and recording executor boundary: default versus
empty, chosen versus unchosen dispatch, missing/foreign sessions, unknown/stale
selections, refresh widening, logical alias reassignment, child ceilings and
expired parent, child cancellation, reset, MCP reconciliation, original Skill resolution and denied
Skill instructions/resources, the raw workflow Apple API ceiling, a revoked or
cancelled asynchronous instruction loader, explicit-selection preparation after
parent revocation and resource-resolver revocation.
All eighteen passed the original native gate below. The previous eight Ask
methods / eleven invocations remain preserved for impact qualification and
were not executed again.


## Native selected-only and real host shortcut acceptance

The selected request restriction was independently reviewed and published at
ce9db16f50c3e6eac8e64b2144da02f26ff7bea0. The complete original App unit host at
1a92fc5b9779c5bc20b2f9fd0642a67daacb047b built successfully with Xcode 27.2 / 27B52.
All eighteen new singleton cases then passed on the original iOS 27.0 runtime;
the unchanged verifier matched every exact method/URL, with no skips,
duplicates or unexpected descendants. All six owned process groups closed
normally and the owned simulator shut down. The previous 196 accepted
invocations were not replayed. Their historical evidence remains separately
bound to its original sources.

The first combined attempt at df19f23f preserved a real Apple metadata failure:
an application provider returning the SDK shortcut array is rejected because
AppShortcutsBuilder syntax is required. The correction retains
ChavrusaChatShortcuts as the one authored definition. The existing resource
generator now also projects its exact builder declaration into the actual
application target and checks that the generated region remains identical.
No intent implementation, phrase, title or action was re-authored.

Actual application metadata now contains AskHanlinIntent,
ScheduleChavrusaAlarmIntent and EnableChavrusaNotificationsIntent, with entries
equal to the original package metadata. Ask exposes sixteen parameters,
including Tool Mode, and the same typed HanlinAskResponseEntity return.
openAppWhenRun remains false. This is compiler/extractor evidence; system
indexing, physical Shortcuts UI, provider execution and locked/background
behavior remain separate open acceptance gates.

The final host source is published as the two-path leaf
da8a35705564b9da3b962942432cb41566291eff, directly after the selected-only
feature, without requiring the failed forwarding commit in a future intake.
Its host and generator postimages match the accepted native source exactly.

The complete small receipt is
[evidence/ASK_SELECTED_NATIVE_20261206.json](evidence/ASK_SELECTED_NATIVE_20261206.json).
Raw xcresults, exact identity output, all prior failures, the generated
descriptor, native Products, source delta and peer/metadata proofs are retained
under the closed 1a92fc5b custody. The task remains open for complete temporary
front-door and system/device acceptance described below.

## Temporary conversation ownership and the public Ask entry

Conversation Storage adds Saved Conversation and Temporary Conversation.
Saved is the default for existing Shortcut configurations and public callers.
The typed response reports the selected storage. Versioned JSON stays at schema
version 1: `conversationStorage` is an additive optional field, and older JSON
without that field retains the saved interpretation. A temporary ID is meaningful
only while its original Hanlin application context and owner remain alive.

An empty ID creates a conversation in the selected storage through the original
model readiness/selection policy. A supplied ID must resolve in that exact
storage and application context. An unknown, closed or cross-storage ID fails;
it never silently creates a replacement conversation or changes storage.
Return Only and Ask More keep the original temporary owner available for the
Shortcut's next invocation. Finish closes it. Saved conversation behavior is
unchanged.

The SDK entry points are `createTemporaryConversation`,
`temporaryConversation`, `temporaryConversationController`,
`selectedModel(forTemporaryConversation:)` and the asynchronous
`closeTemporaryConversation`. They use the original context, current model
catalog, selected tool restriction and conversation request. Temporary storage
does not supply a separate model, credentials, capability engine or persistence
store.

### Never-inserted rows and exact owner lifetime

The original conversation record starts detached and is never inserted into
SwiftData. Its temporary owner retains the original session owner, namespace,
scene identity, model selection and projection. Each message admission binds
both its exact object and UUID to that owner. A same-ID replacement object or
reparented row cannot adopt the lease. Controller recreation keeps the same
original history and owner rather than creating a new transient engine.

The normal plain-text path retains prior turns in the detached original message
rows. The Agent path also keeps its original temporary canonical history.
Choosing a model without tool support therefore does not discard conversation
history. Temporary projection still uses the original text, citations, rich
presentation, cancellation and failure paths; an unrelated real model-context
save must not insert those rows.

Close synchronously revokes the original run lease before awaiting the actual
engine producer, consumer and diagnostic tails, session invalidation and queued
rich writes. Only then does it clear the original canonical history, detached
message relationship and owned input directories. A cancellation does not make
close return before its retained producer has drained. Initial, no-op and
already-queued rich writes validate the captured exact owner before access;
a closed or replaced owner cannot be revived by a late writer.

This is logical lifetime cleanup, not secure memory erasure. A caller retaining
an already-returned immutable value, a controller snapshot or an external
document still owns that value after close.

### Input copies, result identity and returned documents

Temporary file inputs use fresh directories reserved by their exact original
owner. The original security-scope and coordinated file-copy implementation
still reads the input. The owner records the directory's actual filesystem
identity and requires that same directory before deletion. An unrelated file,
a replaced directory at the same path or a symlink escaping the owned root is
not removable under that reservation. Rejected pre-admission copies are removed;
accepted copies remain readable until the original producer has drained.

The request lifetime captures the exact original controller begin token before
the first suspension. It also checks the owner's latest token, so an older
result cannot close a newer request even if that request has not reached
provider admission. Failure/cancellation cleanup applies only to its current
original request.

Before Finish can close a temporary conversation, the response must still match
the actual completed admission and response-row identity. Only files explicitly
present in that response are retained. Owned files are identified by their
resolved physical path after validating the original directory identity.
An external alias to an owned file is therefore retained correctly, while an
inside alias to an outside file does not acquire ownership.

Original response order is preserved. Multiple aliases to the same owned file
produce one retained copy, and every alias is revalidated after copying. The
returned envelope points at those retained copies; unrelated output files are
left untouched. Finish then awaits the original close. Failed or cancelled
export removes only its newly copied, unreturned output. It does not delete the
caller's input or an independently owned output.

### Bounded acceptance and remaining gates

The core production source was independently reviewed before native intake.
At source `74d4037f`, the actual first fourteen native cases produced ten
passes and four failures. The ten passes remain preserved. The failures exposed
test assumptions about an optional SwiftData relationship representing empty
as `[]`, and a canonical-Agent expectation while the fixture selected a normal
plain-text model. The original failure receipts remain unchanged.

The test-only correction at `729bfd5c` retains every original production byte,
separates secret/late-output assertions from empty-relationship representation,
explicitly selects the Agent route for its canonical-history assertion, and
adds one real two-turn plain-text HTTP/history case. The combined native host at
`9b9abdd2` built successfully on 6 December 2026 at 12:30 UTC. Its runtime plan
executes only the four previously failed cases and that one new case; it does
not replay the ten passes or any of the preceding 214 source-bound invocations.
The first attempt executed zero cases: after creating and booting its owned
simulator, the unchanged storage guard rejected native execution because only
6.07 GiB remained against its 7 GiB requirement. All six process groups closed
and the owned simulator shut down. The successful build and this infrastructure
failure remain separate preserved receipts. A second infrastructure attempt used
the same 9b9abdd2 source and original successful Products, with an additional
pre-boot reserve while retaining the unchanged 7 GiB native guard. All five
selected cases passed at 13:12 UTC; all six owned groups closed and the owned
simulator shut down. The core has fifteen unique accepted cases: those five
current native passes and ten prior passes qualified against unchanged product
source, exact method bodies and shared helpers. No old passes were replayed.

The eight additional front-door cases all passed on native source
`572c5e0408b739797a0ea66a71c4239c69489f92` at 13:40 UTC after the original full
App build-for-testing passed in 394.55 seconds. They cover backward-compatible
response values, original current-model policy, cross-storage/closed IDs,
rejected copies, producer-joined input lifetime, replaced filesystem identities,
stale pre-admission request tokens and retained returned-file aliases. The
unchanged strict verifier matched all eight singleton identities with no
failure, skip or extra case. All six owned groups closed, and the original
simulator was independently read back as Shutdown.

No external provider endpoint was called; original engine cases use local HTTP
bytes through the actual request pipeline. The fifteen core cases and preceding
214 source-bound results were not replayed. The separate core source-impact
record retains all fifteen exact test methods/helpers, three byte-identical
core production files, and the two additive Context/Controller differences.
It does not represent 237 executions on a single binary.

The original AppIntent resource generator projects 125 keys in English, Hebrew
and Simplified Chinese, including the four storage labels/description. Both
generation and its check pass, and all previous translations remain unchanged.
The actual host and package metadata produced by this same successful BFT now
contain seventeen Ask parameters. All sixteen original parameter definitions
remain exactly equal, and Conversation Storage exports saved/temporary with
saved as its default. The three original shortcut definitions and both
original providers are unchanged. Host/package Ask action and storage-enum
metadata are identical; no extra extractor or old runtime test was executed.

The compact source-bound receipt is
[evidence/ASK_TEMPORARY_NATIVE_20261206.json](evidence/ASK_TEMPORARY_NATIVE_20261206.json).
Products, generated descriptor, xcresult, exact outcomes, metadata copies,
source delta and qualification scripts are preserved under the closed 572c5e04
custody. The feature branch has the same Ask production and test postimages;
the unit host additionally contains the separately accepted Share presentation
source/tests and lacks one documentation-only selected proof. Therefore the
whole native BFT is attributed to 572c5e04, not to another feature-tree hash.

Successful end-to-end public Return Only execution through AskHanlinIntent,
files-only input and public two-turn continuation receive a separate test-only
follow-up. Physical Shortcuts indexing, the Apple choice UI, locked/background
behavior and real-device chained execution remain open acceptance gates.
