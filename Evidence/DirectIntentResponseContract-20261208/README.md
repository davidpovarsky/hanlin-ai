# Direct MiniApp response contracts

## Change and ownership

The existing Hanlin host now applies declared action output contracts to its direct compiled Swift and legacy JavaScript resume paths. This extends the original host integration; it adds no engine, catalog, request queue, storage, package dependency, or standalone SDK requirement.

Production owner: root of conversation `conv-3be487f363704f81bcec61339386b15f`. Independent source review and focused test author: `/root/shortcuts_source`, agent `agent-14daa35ad629433db81cee0c1ee427f6`.

The integration parent is `2fb0915d295824e765874d6875df5bb268e869ca`. The focused test handoff is `e0af27daa413faab2e78dd433e290a97efb310da`, based on `7cc4de6881202a865960fcb1533c9b1e48837e36`. The whole original 20,734-byte test file is retained, with additions only.

## Existing APIs reused

| Original source | Change | Consumers |
| --- | --- | --- |
| `AI_HLY/Downstream/MiniApps/HanlinMiniAppHost.swift` | Extract the existing offline schema-plan preparation and lossless canonical JSON validation into internal, nonisolated `prepareResponseValidation(outputSchema:)`. | Existing broker factory and direct resume adapter. |
| `Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinRichPresentation.swift` | Make the existing `HanlinNativePresentationSchemaBinding.outputSchema` API public; its matching algorithm is unchanged. | Existing rich/native presentations and the direct host adapter. |
| `AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift` | Bind and prepare each declared schema before invoking its direct handler, validate the result before successful completion, and recheck the installed generation before evaluating legacy JS. | Existing compiled-provider and legacy app-intent resume paths. |
| `AI_HLYTests/CanonicalMiniAppIntegrationTests.swift` | Add eight methods / fourteen expected cases using the actual APIs and original broker. | Original AI_Hanlin test target. |

The broker still prepares a plan after authorization and before its admitted handler. The host does not create a second schema implementation. The standalone iTorahShortcutsKit and its dependency pins are unchanged.

## Behavior and compatibility

A direct action uses its exact registered action name. The NativeScript-specific `::` suffix normalization is not introduced into legacy JavaScript. An unrelated action's schema cannot be borrowed.

The original binding policy rejects duplicate declarations, mismatched supplied exported symbols, and mismatched explicitly declared handlers. Older declarations may omit a handler. An undeclared legacy action, including the real compiled `ReadSwiftParityState` route, has no new output contract.

When no schema is declared, the helper returns before any JSON conversion. Existing optional legacy JS completion still maps nil to the original `.null` result. This does not change any separate serialization rules imposed by the existing broker or durable store.

A declared plan uses the original canonical JSON conversion, preserving native Int64 values. It does not reconstruct precision already lost by a JavaScript Binary64 producer. Unavailable or invalid plans fail before the handler starts. Invalid output cannot be returned as a successful value or trigger the successful-completion widget refresh.

The direct adapter maps binding errors to the original failed/invalidTarget category. Schema failures retain the existing executor's redacted actionFailed behavior. It never reports a handler as not started after user code has executed, and introduces no automatic replay.

## Generation and cancellation

After resolving the active artifact URL, legacy dispatch restores the persisted registry again and checks the installed and canonical identities, enabled state, generation, exact selected entrypoint, declared actions, and expected original generation directory. These checks occur before constructing the session, whose constructor evaluates JavaScript. There is no new store implementation or locking API.

This is a caller-side consistency fence. It does not provide an atomic generation lease across processes; an external writer after the final check remains a separate concurrency concern. No claim of reproducing or closing every cross-process race is made.

Cancellation is checked before direct user code and before and after output validation. Session disposal and the existing storage/file permissions are retained. These checks do not roll back effects already performed by package code.

## Validation and outstanding gates

| Scope | State |
| --- | --- |
| Independent review of all three production files | No blocking source finding, receipt `PEER-REVIEW.json`. |
| Whole previous test-file preservation | Byte-preserving additions only, checked at handoff and integration. |
| Git whitespace/error check | Passed for the integrated source and tests. |
| Eight new test methods / fourteen expanded cases | **NOT_RUN**. |
| Original whole AI_Hanlin host compilation and tests | **NOT_RUN for this change**. |
| Compiled and legacy direct end-to-end dispatch with a declared schema | **NOT_RUN for this change**. |
| Generation change at an artifact-resolution suspension and late cancellation | Additional original-host integration acceptance required. |
| Real Shortcuts, Share/Snippet, next-action output, physical device, distribution | Separate open acceptance gates. |

The new tests cover no-schema behavior, exact Int64 extremes and values outside Binary64's exact range, mismatched/extra output fields, unavailable plans before broker handler invocation, the real undeclared compiled intent, handlerless legacy declarations, exact names, and invalid action authority. The existing durable compiled-provider integration tests remain unchanged.

The contemporaneous Lower19 and Share11 fixtures remain pinned to their own earlier source commits. Their generation/build receipts and historical SDK or native25 results are not attributed to these new product edits.
