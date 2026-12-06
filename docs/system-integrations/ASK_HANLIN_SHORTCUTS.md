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
existing ID must resolve to the original current conversation. The selected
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
model ID, model record ID, schema version and versioned JSON. There is no result
database.

| Mode or choice | Result |
| --- | --- |
| Return Only | Returns the actual answer with status `success`, without a response choice panel. |
| Show Response → Ask More | Returns the same answer and ID with status `success`; the Shortcut owns any next prompt/loop. |
| Show Response → Finish | Returns the same answer and ID with status `finish`; normal successful return. |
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

Security-scoped URLs are held during input reading. Images keep their original
bytes and are decoded by the existing controller. Documents are copied, using
file coordination for URL inputs, into the existing `SharedChatAttachments`
location before the OS can release the Shortcut input. Filenames use only the
last component and each file has its own owned directory.

Before the original controller accepts a request, rejected input storage is
removed. Once it accepts the request, documents remain available even if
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

- The original headless controller currently owns durable conversations only.
  Temporary chat is not exposed as a pretend delete-after-save option. It needs
  coordinated support through the original row owner, namespace, projection,
  attachment lifetime and cancellation boundaries.
- Attached Capabilities use the same existing per-message selection as chat.
  They are not a selected-only execution allowlist. That mode requires an
  immutable restriction through original schemas, execution, refresh, Skills
  and child requests; it cannot be implemented only in the picker.
- Knowledge, temperature, topP and maximum output tokens are now forwarded to
  the original conversation request. An omitted override preserves its existing
  saved/default policy; provider validation and provider-specific omission remain
  in the original engine. Selected-only tools and temporary conversations remain
  separate authority/lifetime work.
- Versioned JSON preserves the actual retained native-UI and presentation
  payloads. Original citation projection is now connected in the preview; its
  system presentation and host support for every native/OpenUI/A2UI block still
  need further acceptance.
- Actual AppIntent metadata extraction and Shortcuts indexing, real model/tool
  execution, chained conversation continuity, both choice branches, system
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

The localization generator projects117 original/current keys, retaining all
previous entries and en/he/zh-Hans translations. The new selected preview test
and all10 original Ask cases are authored; the upcoming isolated original
native unit-host gate will execute exactly those11 previously unexecuted
invocations. The earlier attempt03 compiler evidence applies to the foundation
source only; this continuation does not relabel it as a fresh compile pass.
