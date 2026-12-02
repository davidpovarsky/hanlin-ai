# H6 SDK remaining selection at3f84

Target: `3f84bb30383b1882b890b1a10031a68527a73c1c`
Original native source: `7a3fe96d773d51a5d6339699599942cc658f27e0`

## Exact partition

| Group | Methods | Declared cases | Status |
|---|---:|---:|---|
| Current scoped SDK cohort |55|67|Original54/66 plus one new regression|
| Unchanged individual raw passes reused |18|22|REUSED_VERIFIED_PASS, method scope only|
| Affected cohort |37|45|Requires current-source native qualification|
| Focused owner selection |12|18|Sole executor owns runtime result; none claimed here|
| Remaining after focused selection |25|27|NEEDS_TEST|

The original run exited124 after600.023 seconds, with43 individual PASS records /49 cases, one explicit failed method and10 pending methods. No final SDK suite PASS or XML was produced. This audit verified raw PASS lines against that log and joins only genuinely unchanged methods to current source.

## Why18/22 can be reused

- **dispatcher_only (9 methods/13 cases):** The test calls the original HanlinHostDispatcher directly using HanlinHostSession values; it never constructs or invokes HanlinAgentSession. Dispatcher, contracts and all fixtures are byte-unchanged from the actual PASS source.
- **engine_only (2 methods/2 cases):** Only the original HanlinAISDKAgentEngine/provider APIs are exercised. No HanlinAgentSession is constructed. The entire HanlinPlatform dependency tree, pins and the reused original model fixture definitions are unchanged.
- **local_provider_only (1 methods/1 cases):** Only provider identity/request conversion and fail-closed local provider validation are exercised; no HanlinAgentSession or admitted producer is created. The local provider, request builder/factory, engine, fixtures and pins are unchanged.
- **idle_session (1 methods/1 cases):** The test constructs an idle Session, invalidates/drains without installing any run or producer, then verifies model selection is denied. activeRun, producerTask, cancellationTask and terminatedObservationRun remain nil; changed requireActive/finishRun/stream completion code is never reached.
- **preparation_admission (1 methods/1 cases):** A deterministic host-context gate suspends the first start before store/catalog/provider preparation. The second start fails the unchanged isRunning reservation check. invalidate() occurs before the first context is released. Resumed requireCurrent rejects invalidated state and takes the unchanged outer preparation catch; no engine stream or observation is installed and terminatedObservationRun remains nil. The added requireActive condition is invariantly true and finishRun's new clear branch is not taken.
- **preparation_drain (1 methods/1 cases):** A deterministic host-context gate suspends initial preparation before any producer is installed. invalidateAndDrain retains the unchanged active preparation/unresolvedWrite check. After release, requireCurrent rejects the already invalidated Session and the unchanged outer preparation catch finishes it. The installed-producer catch that writes terminatedObservationRun is unreachable; new completion deduplication is unused.
- **host_only (3 methods/3 cases):** These exact workflow tests use executeHostOperation and original dispatcher/CAS, never an admitted model stream or cancelCurrentRun. The one attempted stream with engine=nil fails the unchanged first guard before reserving a run. Therefore terminatedObservationRun stays nil throughout host-only requireActive/finishRun, and their direct completion callbacks remain unchanged. Delivery loss occurs outside the completed host operation; persisted receipt/reconciliation code is unchanged.

The two preparation tests stop at their actual host-context gate before provider installation; they do not merely have names suggesting preparation. New observation state stays nil in both. The three workflow cases use the unchanged host-only dispatch/CAS path, and the only attempted model stream fails the unchanged engine-nil guard.

All18 reused test bodies plus attributes hash-identically. Their assertions and fixture definitions are unchanged. Full workflow, local-provider and drain-scope files are identical; the only AgentSessionTests hunks add the new regression and fix the separately focused model-selection fixture's incomplete empty response. Dispatcher, engine, run control, local provider, manifests, lockfiles and pinned dependencies remain unchanged.

## Remaining25 methods /27 cases

- `HanlinAgentCoreTests/AgentSessionTests/modelSelectionPreservesTheOriginalSessionDispatcherAndTranscript` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/stopPreservesPartialTranscriptAndNewRunWhileOldConsumerTerminates` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/stopBeforeProducerInstallationJoinsPreparationAndPreservesStoredConversation` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/stopWaitsForOriginalNativeWorkerAndKeepsAccountFence` — 2 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/stopDoesNotConvertUncertainReceiptIntoPermissionToRetry` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/stopAtEOFJoinsConfirmedReceiptWorkerBeforeReleasingRun` — 2 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDrainJoinsRetainedStopForAnInlineWriterAndItsCanonicalReceipt` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/hostOnlyStopPreservesProfileReceiptAndOriginalEngineSelection` — 1 case(s).
- `HanlinAgentCoreTests/HanlinLocalTextProviderTests/originalSessionSuppressesLocalToolsThenRetainsRemoteToolContinuation` — 1 case(s).
- `HanlinAgentCoreTests/HanlinLocalTextProviderTests/changedHostLeaseRefusesLateLocalOutputAndStillDrains` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDrainJoinsTheActualProducerAndFinalCanonicalWrite` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDrainPropagatesTheOriginalFinalPersistenceFailure` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/nativeSchemaPartsPersistBeforeDeliveryWithOriginalSessionIdentity` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/unsupportedOriginalNumericInputNeverCreatesPendingOrHostEffect` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDuringPostReceiptContextSuppressesCallbackButKeepsReceipt` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDuringCapturedEventContextSuppressesDelivery` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/existingEngineRunsHostToolOnceAndPersistsCorrelation` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/structuredChannelPreservesInterleavingAndDeduplicatesExactReplay` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/interruptedStructuredOutputIsDurableButCannotRestoreLiveAdmission` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/interactionAfterProducerEOFCreatesNewTurnAndReplayCannotRestoreAuthority` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/invalidationDuringInteractionPreparationRejectsCapturedAdmission` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/hostAssociationUsesOrderedSaveBeforeEffectAndOriginalReceiptIdentity` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/inlinePresentationUsesOriginalWriterAndCannotRestoreOrReuseAuthority` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/inlinePresentationFailedDurableAssociationPreventsHostEffect` — 1 case(s).
- `HanlinAgentCoreTests/AgentSessionTests/failedAssociationSaveNeverStartsExternalEffect` — 1 case(s).

`hostOnlyStopPreservesProfileReceiptAndOriginalEngineSelection` remains affected: it calls cancelCurrentRun and then starts/consumes an actual model stream. The25 remaining methods all enter changed Session stream/termination or related Stop/receipt paths; their earlier PASS records cannot qualify these changed inputs.

## Execution boundary

The JSON contains exact original discovered IDs, anchored filters, raw PASS lines, per-method hashes, source/fixture fingerprints and evidence-file SHA-256 values. Bind the remaining filter to actual target discovery before execution. The JSON's decoded regex contains ordinary single backslashes; it is not a doubly escaped shell pattern. No native job or source edit was performed by this reviewer. A later combined root needs an exact component-tree join; these findings do not qualify app, MCP, P1/P2 consumer, simulator, physical-device or release gates.
