# Motion Host and Tool raw input admission

## Original routes and demonstrated boundary

The native Motion request decoder now admits UTF-8 wire bytes before constructing
Data. Its original public single-argument API and required explicit-budget
overload share HanlinAppleMotionInputBudget. The original direct Host entry
already knows operationID before parsing parametersJSON, and the original
AppleNativeTool already knows its fixed motion kind before parsing argumentsJSON.

Before this leaf, both entries constructed generic Data and canonical JSON before
reaching the Motion decoder. A caller could therefore cause that earlier duplicate
and parse with oversized whitespace or malformed input even though the native
decoder would reject it later.

Exactly four paths belong to this leaf: the two original central files, a new
original App-target test file, and this document. The new native policy is a
separately owned dependency, 817148a5a03263a4e9760ad1eab25b0ec702a7b2.
No new decoder, policy type, service, router, sensor manager or producer is added.

## Change and preserved behavior

In executeApple, the existing registered Motion family checks its existing
capability and calls HanlinAppleMotionInputBudget.standard.validateWireByteCount
on parametersJSON.utf8.count before the generic Data allocation. Existing schema,
Apple operation scope, cancellation and typed-resource checks remain earlier.
The complete downstream Motion operation agreement, original request decoder,
service, progress and result encoding are byte-identical. Its existing later
capability check is retained.

In the built-in Motion Tool, the same shared policy admits the whole raw argument
envelope before its original generic Data allocation. Original envelope keys,
descriptor membership, operation parameters, native dispatch, progress, error
cards and response handling stay unchanged.

The standard is the native trusted Swift policy of 1,048,576 bytes, inclusive.
Its request_json_byte_limit error keeps the original MotionError prefix in
localized descriptions. No JSON field can select a policy or increase authority.
The native explicit Swift budget API still supports a different positive ceiling;
the existing Host and Tool entries use the shared standard. There is no added
sample-count, duration, history, result-size or sensor quota.

Within admitted bytes, original parsing, object-shape and operation agreement
errors remain authoritative. For oversized malformed input the earlier wire
error intentionally precedes parser diagnostics. UTF-8 transport bytes, including
whitespace and escapes, are counted rather than characters or normalized JSON.

The generic invokeApple(operation: apple.invoke, payloadJSON:) envelope still
must discover its selected family from JSON and retains its existing separate
parsing path. This leaf does not claim to guard that earlier generic envelope,
every runtime bridge allocation, arbitrary result bytes, or the entire Tool
pipeline. Direct native, direct typed Host and fixed built-in Tool boundaries are
distinct. Existing original generic bridge authority is not changed.

## Focused App tests

HanlinAppleMotionInputAdmissionHostTests.swift contains 13 methods and 22
expanded executions:

| Methods | Executions | Obligation |
|---|---:|---|
| All registered Motion operations | 4 | Oversized raw Host bytes reject before the generic parser or service. |
| Host UTF-8 | 3 | Two-byte accented/Hebrew and four-byte Unicode transport is charged as bytes. |
| Exact Host boundary | 2 | Existing object-shape and operation-agreement diagnostics remain reachable at the inclusive ceiling. |
| Admitted Host object | 1 | Original unknown-key validation remains authoritative. |
| Existing scope/revision/cancellation checks | 3 | Existing earlier gates retain precedence over wire admission. |
| Existing typed-resource check | 2 | Both primary and comparison resources reject before admission. |
| Tool raw envelope | 3 | Oversized whitespace/malformed envelopes use the shared policy; attachment lookup remains untouched. |
| Tool UTF-8 | 2 | Raw envelope bytes, not character count, select admission. |
| Exact/admitted Tool envelope | 2 | Original envelope and Motion-parameter validation remain reachable. |

These tests call the actual original Host/Tool paths. All requests terminate
before native sensor operations, history queries or permission UI. The one
attachment callback is an invocation counter and is not evidence of native I/O.
Each fixture is bounded near the standard wire ceiling; the suite is serialized.
The cancellation task is explicitly joined.

At this source checkpoint, all 22 App executions are AUTHORED_NOT_RUN. Actual Swift 6.4.3 frontend grammar passed for the three affected Swift files
at 23:15:43 UTC on 4 December 2026, with exit 0 and empty diagnostics. The
source-bound receipt is SOURCE-AND-GRAMMAR-02.json, SHA
74823c4162c693b36a14aeb8029a15f99deeb5e66b8a8425d0f9e6df263bd738.
This is a source-only gate. App graph membership, Apple typecheck, original full-App and
physical-device acceptance remain with the original integration owner. No old
MotionHostBridge or native cohort is replayed for this leaf.

## Ownership and evidence

The original central-file writer continues in isolated branch
hanlin/completion-motion-host-input-a88b616f from
b30eb67c200b3aefd2cb35d9da220ca31388f9b6 (the same complete tree as public a027a0a2).
Allocation c949ce9e2778619010fbf52ee70af88a3b7d68dad058d260c3b2dc0618bfb66c
follows fresh Asana, Heartbeat, 1,512 GCP roots, complete current refs and both
actual Macs. Four previously observed all-deleted component indexes were
independently confirmed empty and preserved; every inaccessible or unknown root
remains protected. Missing or stale evidence was not used as a source release.

Root alone owns this four-path leaf. Personal owns the new native Motion policy;
Media separately owns the existing Motion result-card helper optimization; Vision
owns the unrelated MiniApps SDK archive extractor. Original PRO03 keeps global
catalog/metadata/registration, App/SDK source graph, signing and release.
The shared Git configuration and every source path outside this exact leaf stay
unchanged. The full original two-file inverse, final source hashes, independent
source peer and actual grammar receipt are sealed under
evidence/hanlin-completion-a88b616f/motion-host-input.
