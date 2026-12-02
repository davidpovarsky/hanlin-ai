# Original H6 cancellation prerequisite intake

## Source and scope

This source candidate closes the missing reusable-cancellation prerequisite of the original H6 local-provider adapter. Its existing test called `HanlinAgentSession.cancelCurrentRun()`, while the combined current source contained only terminal invalidation.

- Base: `59e9236d192bb6a1b4dbcf0851edc00fae28cd35`.
- Earlier composed W2/P1/P2/P3 source: `9e659e5d62454f35a2f296012ba4e80e4678c50d`.
- Actual implementation worker: **[SUBAGENT] /root/requirements**, exclusive writer in `hanlin-unified-program-integration-20261202` on `development-server`.
- Original source provenance is the four ordered donor commits recorded in [source-intake.json](source-intake.json). The first introduces the reusable Stop contract; the next three preserve producer/worker ownership, terminal drain, and late receipt reconciliation.
- Five production files are affected: AgentSession, HostDispatcher, HostIntegration, AgentEngine, and the original new RunControl file. Tests extend the existing AgentSessionTests file.

The UI changes from the first donor are outside this bounded prerequisite. The current APIManager, settings UI, manifests/pins, native artifacts, source guards and other owners' worktrees remain outside this change.

## Forward-port decisions

The current Session retains its optional engine, original host/dispatcher/store identity, profile snapshots, lineage, scoped catalog, interaction source, actual Task-backed tool writers, and ordered CAS implementation. Reusable Stop fences the captured run before suspending, requests its original producer and Host cancellation, joins original workers, retains only correlated metadata, and records cancellation through that same writer. An uncertain or missing receipt still requires reconciliation and does not authorize replay.

The donor used per-run integer counts for tool execution. The current source already owns actual Tasks through receipt persistence. Those Tasks are retained and associated with exact run IDs; they are joined without replacing the current writer with a counter. The terminal drain also joins any retained reusable Stop before declaring the old owner retired.

The current engine's all-provider abort signal and inherited cancellation signal remain. All three existing public stream signatures are preserved verbatim; one additional overload accepts the original RunControl. The original engine Task, including the already integrated local-provider drain, is the completion boundary.

The current host-only operation path did not exist in the older donor. It now observes the same reusable Stop fence and original dispatcher drain while keeping its profile and receipt semantics. A stopped run cannot re-admit presentation controls from its retained historical receipt. A later explicit engine selection uses the same Session after the original work and final writer have drained.

Late worker receipts retain the current output-admission limits. A malformed or oversized receipt cannot be used to manufacture successful reconciliation.

## Test source retained

The final donor's **403-line cancellation tail is included verbatim**. Its SHA-256 is `c320055d1d69aaa43a499ae2cb10d87d8808bbe5973116e8203c0dad3ae86418`. It adds six original methods with eight declared cases. The controlled-text helper gains the donor's argument while preserving its previous default.

Every previous test/assertion remains, including current late-receipt/CAS/invalidation tests and the three original model-selection tests. Two new integration methods add two declared cases. The first covers a host-only operation: Stop waits for the original worker, preserves the account/profile/receipt, refuses stopped controls, and permits explicit adoption of the original engine afterward. The second references the original five-label injected-engine initializer as a function, constructs an engine through that callable and through the ordinary old call, and checks their original provider descriptors. It performs no network request. These are source declarations, not execution results.

The new local-provider tests and all affected existing Session/Dispatcher/engine obligations still need the native owner's actual qualification. No prior test run has been relabeled as a run of this source.

## Verification performed

The recorded source checks verify:

- all three prior stream callable signatures and the existing initializer prefix;
- the current scoped-catalog function and ordered CAS function;
- the optional engine and exact idle-selection setter;
- current Task-backed tool writers and inherited all-provider cancellation;
- the original RunControl bytes;
- the literal donor cancellation test tail and preservation of prior test/assertion bytes;
- protected APIManager equivalence to the composed source.

The new cancellation delta's `git diff --cached --check 59e9236…` returns **0**. The complete H6 delta from `9e659e…` returns **2** because it retains three pre-existing donor trailing-whitespace lines:

- `AI_HLY/Downstream/ChatCore/HanlinSystemPromptSections.swift`, line 30;
- `AI_HLY/Downstream/Compatibility/LocalLLMStreamingAdapter.swift`, lines 86 and 111.

These are Git whitespace observations; no Swift compiler warning result is claimed.

## Remaining gates

**Swift compilation, native tests, physical-device acceptance and release acceptance are NOT_RUN for this source.** Immutable MCP evidence from the separate `9e659e…` candidate remains evidence of that candidate only.

An actual native Host whose `execute` returns before its worker lease ends must supply its original `HanlinHostCancellationDrainSource` boundary. The protocol/SDK implementation and controlled regression fixtures do not prove adoption by every downstream app.

The original SDK owner coordination route remains task `1220542419128390`; PRO-03 integration remains task `1221075810967698`. Git provenance is verified. An exact Asana author task for the older cancellation producer and a new canonical owner intake acknowledgment are not claimed. No native job, queue, Asana update, signing or release action was performed by this worker.
