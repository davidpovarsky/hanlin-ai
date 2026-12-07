# MiniApp OpenUI Share adapter

Status: source-only adapter awaiting integrated native qualification. The original renderer and Platform value bridge exist; this adapter has not passed an integrated native or system Share gate. Shortcuts routing, metadata extraction, actual form input and the following Shortcuts action require separate measured acceptance.

## Source ownership

The optional original HanlinMiniAppShareUI product consumes HanlinRichUI/OpenUIBlock, HanlinPresentationKit/MessageOpenUIStateStore and OpenUICommitScope. It does not create a renderer, parser, task store, catalog, AI dispatcher or outcome coordinator. HanlinMiniAppShareSession and the NativePresentation executor continue to own the invocation, durable revision, confirmation and cancellation. Root owns the lower metadata/descriptor/program publication and package graph; this lane adds only the narrow upper files and tests.

## Declared form result

The OpenUI program and its original profile are pinned by the installed package. A declaration uses contentType openUI, a sourcePath, an exact profileID/profileVersion and a required resultStateKey. The installed descriptor also pins the program reference/hash and permits the share surface explicitly. A metadata declaration does not prove a profile or catalog is installed; the upper host resolves the exact original reference with ProfileResolver and .swiftui availability.

Original OpenUI variables are raw top-level state keys including their dollar sign. For example, declaring $result uses resultStateKey `$result`. Matching uses exact UTF-8 bytes, without Unicode aliasing, path interpretation or implicit state export. A missing key cannot confirm. A present null, false or empty string is a value. The result can be an explicitly assigned object for multiple fields. Original date wire objects remain JSON objects; this surface does not claim native Date/AppEntity output conversion.

The lower original state seeds `$input` from request.parameters and `$inputText` from request.inputText only when creating the invocation. Inputs can be JSON scalars, arrays or objects. Remounting or resuming never overwrites edited variables with the original input. Binary and other values without a lossless plain-JSON representation must use a supported different input path; they are not silently flattened. The original bounded Platform/Presentation conversion rejects unsafe integer coercion and colliding destination keys.

## Done and cancellation

The upper presentation retains one original MessageOpenUIStateStore and one original OpenUICommitScope. A view mount gets a fresh lease. An older callback cannot regain authority when that same presentation object is mounted again.

The existing Share session calls acknowledgedValues(endingInput:) during explicit Done. Its input closure ends native/marked text only in this extension's mounted view. The original transport then waits for the exact renderer's input acknowledgement. The upper host checks the original live catalog, artifact, session revision, identity, profile and mount before accepting the snapshot. It validates the aggregate plain-JSON state budget and requires the exact declared output key.

Returning acknowledged values does not complete an invocation. The existing session must call stageRich with the prepared revision, then confirm the returned revision. Both operations retain the original locking and terminal winner rules. Cancellation uses the existing cancel operation; an already committed success remains success. Failures keep the editable state available and do not open the main app. After a successful stage changes the lower revision, callers must use that returned prepared revision for confirmation or an explicit refresh; they must not reuse the superseded upper owner.

## Capabilities and limits

This first adapter uses the original native OpenUI controls and their existing local interpreter. The live .swiftui implementation still uses a hidden WKWebView for original parsing/evaluation. It is not a widget engine, arbitrary JavaScript runtime or Snippet capability claim. Original native support remains the subset listed by the bundled catalog metadata and NativeOpenUINode; an available profile does not imply every React component has a native mapping.

The adapter rejects host ToAssistant/default-button, URL, Query and Mutation callbacks. It does not translate them into MiniApp actions or AI calls. Original local Set/Reset expressions remain local. Direct native links are also discarded by the host environment. Existing renderer asset/media behavior is not replaced by the adapter.

An input acknowledgement does not run the original Form submit validators. Required/minimum and other form rules retain the original edit/submit behavior. Set/Reset are intentionally available without a submit, and this first explicit-Done path makes no automatic Form-submit validation promise. In live policy, a mixed action plan may make local changes before a later unsupported host action fails; there is no whole-plan atomicity claim. The original native runtime has a reusable validation loop, but its public bridge currently has no separate no-effect validation endpoint.

## Acceptance scope

New focused tests cover declared-key isolation, absent versus null, Unicode key identity, original date/negative-zero output, resumed values, original numeric/collision checks, aggregate JSON limits and exact profile admission. Original-store cases also exercise remount leases, invalidation before mount, revision replacement, cancellation and rejected host actions. The new mounted component test uses the actual bundled OpenUIBlock, UIKit Input and original commit operation; it holds the real acknowledgement reply, then checks successful confirmation, cancellation, a newer durable revision and failed reply delivery. All 22 authored methods / 31 expanded cases remain NOT_RUN until compiled and executed against the frozen lower contract and real original resources. These authored mounted cases still require actual native execution; physical marked-text composition and independent concurrent invocations remain separate acceptance work. Actual Share and Shortcuts execution, final receipt/Get output, the next action and absence of foreground app launch remain separate gates.
