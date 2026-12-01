# Reusable Agent Testing

Task: AGENT-EXPANSION-10 (1221038457230235).

The public API lives in the existing HanlinAgentCore product. It composes the
original HanlinAgentSession, provider engine, Host dispatcher and conversation
store. It introduces neither a model loop nor a production permission adapter.

## Definitions and version matrix

HanlinAgentTestSuite is a Codable, revisioned collection of cases. A case records
its prompt, caller-owned fixture inputs, deterministic expectations and optional
manual review criteria. Export/import uses ordinary JSONEncoder/JSONDecoder;
call validate() after importing. Unknown schema versions, contradictory required
and forbidden expectations, invalid hashes and invalid JSON Schema fail before
any factory or Host is entered.

HanlinAgentTestVariant contains a complete value snapshot of HanlinAgentProfile
and a caller-defined configurationID. The snapshot includes the model identity,
instructions, tool scope, runtime settings and version. configurationID names a
configuration held by the host; it must not contain a key, token or credentials.
The original Session records the same profile snapshot for the actual run.

A suite run crosses every variant, case and explicitly requested repetition.
There is no implicit retry or generated pass for an unexecuted matrix row.
Each row gets a distinct Session ID, conversation ID, scene and generation.
The caller supplies an already approved isolated test namespace.

## Host factory and isolation

Create HanlinAgentTestRunner and call run(suite:variants:namespace:repetitions:factory:).
The factory receives HanlinAgentTestRunRequest and returns
HanlinAgentTestPreparedSession with:

- An original HanlinAgentSession using the exact requested identity.
- The same original HanlinConversationStore used by that Session.
- The configured model and configuration identity matching the matrix row.
- Explicit execution evidence: fixture, realModel, nativeEffect or physicalDevice,
  source revision, environment description and evidence references.
- Optional fixture messages imported through the host's original attachment
  service. The runner appends the case prompt; fixture messages do not replace it.
- Optional artifact inspection through the original scoped registry.

The factory must create an unused Session and must not enter effects while
preparing it. A foreign/running/invalidated Session or existing conversation is
rejected before execution. A rejected foreign Session is never invalidated,
deleted or otherwise appropriated.

The runner is an evaluator, not a sandbox. The host must supply a truly isolated
workspace and enforce its usual OS/account/Host permissions. A test definition,
fixture handle or evidence label grants no permission. To test a real native
effect, use a host-owned disposable fixture environment and retain the actual
native receipt. The SDK does not replace the Host with an always-allow adapter.

The evidence kind is a host declaration, retained as such. The SDK cannot infer
that a mocked provider became a real provider. Non-fixture declarations require
an evidence reference. These references are review metadata, not proof that an
external artifact was verified by this runner.

## Events, receipts and deterministic checks

The runner observes the original correlated Session stream and chains the
Session's existing result/completion callbacks. It verifies Session/run identity,
stream sequence, completed terminal event, original persisted terminal entry and
the exact saved profile. It restores callbacks after joining the writer.

Checks support:

- Exact UTF-8 final-step response text.
- Original JSON response bytes against the existing exact JSON Schema validator.
  Large integers and scalar spelling are not reconstructed through Double.
- Required stable logical tools with completed, certain original Host receipts.
- Forbidden stable tools, including denied receipts.
- Forbidden requested tool names for attempts that did not reach a known Host.
- Required and forbidden original stream event kinds.
- Artifact media type, minimum actual/declared byte count, exact observed SHA-256
  and minimum distinct reference count.

Tool expectations are assertions, not execution policy. The profile and original
Host remain responsible for preventing effects. A forbidden requested name can
be asserted even when the Host rejected the request before making a receipt.

Provider file event bytes are hashed directly. Host attachment/resource receipts
retain metadata. The optional host inspector can supply actual retained-byte
hashes after the writer drains, subject to the original scope. Missing hashes do
not satisfy a hash requirement. The inspector cannot recover revoked authority.
Observations from another run or malformed byte/hash metadata are rejected.

Reports retain final response text and metadata, not raw reasoning, tool
arguments, provider error bodies or credentials. Failure codes are sanitized.
Receipts use the original metadataReceipt projection. Token usage stays optional
when the provider did not report it; missing usage is never filled with zero.

Manual review criteria produce needsReview after deterministic checks pass.
passed means only the declared deterministic checks passed for this execution.
It is not an absolute model-quality or physical-device acceptance claim.
allDeterministicAssertionsPassed is false for failed, blocked, cancelled and
unexecuted rows; it does not erase needsReview.

## Cancellation and failures

cancel() cancels preparation and the active original Session, then prevents every
unstarted row. Cancelling the caller Task uses the same path. Batch identity
guards keep delayed cancellation callbacks from retiring a later batch.

run() joins invalidateAndDrain() before returning the current row. An entered
effect may finish after cancellation; its original persisted receipt is retained
without replay. Uncooperative host I/O/preparation can delay return until the
original operation returns. The runner does not claim bounded shutdown for an
uncooperative dependency.

An unresolved write, missing receipt or failed persistence drain fails the row
and stops admission of the rest of the matrix. An ordinary assertion failure
allows later independent rows to run. No uncertain effect is automatically
repeated to obtain a successful receipt.

The current runner is sequential. Hosts may use separate runners for parallel
tests with independently scoped workspaces; do not share one active Session or
mutable engine options. Parallel agent behavior remains exercised through the
existing delegation/teams API inside a test.

## Comparing versions

HanlinAgentTestRunner.compare(before, after) retains both statuses and returns
observed latency/token deltas only when the case fingerprint, configuration
identity and declared environment/evidence scope match. The case fingerprint
covers prompt, fixture inputs and expectations. Changed fixtures, missing
evidence and unexecuted observations remain explicitly incomparable.

These comparisons are observations, not statistical significance or quality
scores. Repeatability depends on the actual provider/model configuration.
Profile snapshots and model identities remain present in each observation.

## Acceptance and integration

HanlinAgentTestingTests uses the real public runner, original Session/provider
engine, existing in-memory store and explicitly labelled synthetic Host/provider
fixtures. The authored cases exercise matrix isolation, original receipt/CAS
paths, exact schema numbers, forbidden tools, manual review, foreign identities,
actual fixture-file hashes, cancellation after an entered write, uncertain-write
admission stop and cancellation during held preparation.

These tests are controlled-fixture tests even when compiled and executed on a
Mac. They do not prove live-provider/native-effect/device acceptance. Native
execution and exact case counts are recorded separately in PRO-02 evidence.

PRO-01 owns the profile quick-test/suite presentation and review UI. PRO-03 owns
canonical root manifest/project memberships and integrated consumer verification.
Existing persistence/profile schemas are unchanged; a host can store test
definitions/reports through its existing artifact storage with its own retention
policy.
