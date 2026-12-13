# Optional Agent Testing UI

This optional PresentationSDK consumer presents the original agent-testing runner.
It does not add an agent engine, Host, conversation store, dispatcher, permission
policy, app-wide namespace or provider configuration.

## Source and graph contract

The implementation consumes the public definitions at producer commit
66a78f9d5429931f208cfd3f755353349b84f265 and the additive original application
preparation contract at e7ead6624448f6527a93237f3d3d15d4189bfe10:

- HanlinAgentTestSuite, HanlinAgentTestCase and their original validate() methods.
- HanlinAgentTestVariant, including its immutable profile and configurationID.
- HanlinAgentTestRunner, SessionFactory, progress, reports and static compare.
- The original approved HanlinConversationNamespace and prepared Session identity.
- HanlinAgentTestHostPreparation and the actual runner hostPreparation overload.
- Optional original report.unpreparedObservations without fabricated Sessions.

PRO03 owns the optional product/target/test membership and generated project graph.
The requested module is HanlinAgentTestingUI, with direct products:

| Dependency | Existing owner |
| --- | --- |
| HanlinChatUI | HanlinPresentationSDK |
| HanlinLocalization | HanlinPresentationSDK |
| HanlinAgentCore | HanlinAgentSDK |
| HanlinHostContracts | HanlinAgentSDK |
| HanlinPlatformContracts | HanlinPlatform |

Foundation, Observation, SwiftUI, CoreTransferable and UniformTypeIdentifiers are
Apple framework imports. No full AI_Hanlin dependency is introduced. Existing
HanlinChatUI closure, other product minimums and package pins are unchanged.
The new HanlinAgentTestingUITests target needs the new UI module plus the same
original AgentCore/HostContracts/PlatformContracts types; it creates no replacement
Host/store/engine. This source unit does not edit manifests.

## Public presentation surface

HanlinAgentTestingWorkspace is MainActor and Observable. Its original fixed-namespace SDK initializer is:

    init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        namespace: HanlinConversationNamespace,
        factory: @escaping HanlinAgentTestRunner.SessionFactory
    )

That caller supplies its actual preparation factory and an already approved,
isolated namespace. Applications can instead use the additive initializer:

    init(
        suite: HanlinAgentTestSuite,
        variants: [HanlinAgentTestVariant],
        hostPreparation: HanlinAgentTestHostPreparation
    )

The original app's actual adapter now exists at the source revision above. Its
editor uses HanlinApplicationAgentTesting.makeHostPreparation(modelContext:evidence:);
embedded application consumers use application.makeAgentTestHostPreparation(evidence:).
Pass the returned preparation and genuine immutable variants to the workspace,
then present the view below. The adapter allocates each actual conversation and
resolves current credentials, admission and tools through original app ownership.
The UI creates no production Session, Host, store or substitute namespace.

Evidence kind, source, environment and references remain genuine caller-supplied
declarations. Merely opening the workspace cannot generate an acceptance claim.
The app adapter accepts null or the documented version 1 inline-attachment
envelope (see APP_AGENT_TESTING.md). The existing fixture JSON editor and suite
import/export retain those exact bytes. Unknown fields, raw paths, URLs and
foreign handles remain blocked by the original preparation; editing a suite
never grants access or enables a tool.
The exact app menu/editor hook and native graph are separate owner changes.

Place HanlinAgentTestingView(workspace: workspace) in the caller's original
NavigationStack. The workspace has an editable suite draft, selectedVariantIDs
and positive repetitions. The supplied variants are immutable value snapshots.
The host owns and retains the workspace; opening a results screen does not stop
the original runner.

The workspace exposes:

- start(localeIdentifier:), returning the same Task<Void, Never> owned by the UI.
- stop(), which requests cancellation but does not declare completion.
- cancelAndWait() and waitForCompletion(), which join a captured current task.
- phase, isBusy, activeSnapshot, activeRequest and completedObservations.
- completedRuns, each retaining the exact Snapshot and actual original report.
- CompletedRun.rows, merging actual admitted/unprepared observation identities in
  captured variant/case/repetition order. MatrixRow keeps those original types
  separate; it provides no placeholder Session, evidence, receipts or usage.
- reports, an ordinary projection of those completed original reports.
- importSuite(data:), replaceSuite(_:) and saveCase(_:).
- comparison(before:after:), resolving actual observation IDs and calling the
  original HanlinAgentTestRunner.compare(before, after).

The host may retain completedRuns/reports through its original approved durable
storage. The UI itself maintains only presentation state and exports documents
when explicitly asked. It does not write the live conversation or profile.

## Run, Stop and observation lifetime

Start validates the original suite and selected profiles before admitting the
factory. It captures suite, chosen version order, configuration identities,
repetitions and locale before the first await. Later draft or selection edits
cannot change that run.

One task stays owned until original run() returns. Stop cancels that actual task,
which enters the original runner cancellation handler. The UI stays in stopping
state while uncooperative preparation, effects or receipt persistence finish.
A competing run/import remains rejected. The UI does not treat cancel() returning,
a cancellation request or a progress event as proof of drain.

Immediate Stop before task scheduling still reaches the original cancelled run
path: no preparation factory is entered, and the original report retains notRun
rows (unpreparedObservations on the Host preparation route). Final reports are not discarded merely because the caller requested Stop.
An identity guard retires old progress callbacks before another run can update
the presentation. The task retains its owner until it returns, so losing a View
cannot silently abandon the original lifetime.

A host dismissing the entire testing workspace should await cancelAndWait()
before disposing its namespace or storage. This does not claim bounded shutdown
for an uncooperative original dependency.

## Definition editing and documents

Native Form, TextField, TextEditor, Toggle, Picker, List and navigation controls
edit suite name/revision, case names/prompts, exact-text expectations, original
JSON schema bytes, fixture inputs and independent manual-review criteria.
Other tool/event/artifact requirements remain intact during case edits.

The native suite JSON editor exposes the complete original Codable definition,
including stable logical tool identifiers and all original expectations.
Schema Data uses the original base64 Codable representation in full-suite JSON;
the dedicated case schema editor accepts readable JSON and stores its exact
UTF-8 bytes. No schema is reconstructed through floating point numbers.

HanlinAgentTestingDocument is a Sendable Transferable using a JSON
DataRepresentation. It supports:

- init(suite:), validating and exporting the original suite schema.
- init(report:), exporting an actual original report.
- decodeSuite(_:), importing and validating an original suite.
- encode(_:) and jsonText(_:) for original Codable values.
- readSuite(from:), joining a background read while retaining the original
  security-scoped picker URL for the complete operation.

File import uses the system picker; file export uses the current native
Transferable fileExporter API. No file path is injected into a production
factory. Cancellation or invalid JSON leaves the current suite unchanged.
A changed draft is also kept if a file read completes after it was replaced.
Reports are export only: importing a report cannot create execution evidence
or replace the suite.

Fixture inputs remain data/identifiers for the original Host. They grant no
permission to reopen files or execute tools. Artifact references in reports are
displayed as metadata with text selection; no arbitrary URL is promoted to a
file preview or new authority.

## Results and comparisons

The UI preserves all six original statuses: passed, failed, needsReview,
cancelled, blocked and notRun. A report summary counts those actual statuses;
it never turns an empty or cancelled matrix into a success claim.

The new Host route's optional unpreparedObservations are retained, exported and
merged by original observation ID for the displayed matrix. Blocked, cancelled
and notRun preparation rows have their original batch/case/variant/repetition,
failure and optional timing. Their detail explicitly states that no run started;
no Session identity or execution evidence is synthesized. Older reports with a
nil additive field retain their ordinary observation rows. The original producer
does not publish progress for unprepared rows, so the UI presents them after the
actual report returns instead of inventing progress callbacks.

Each observation retains its exact variant/configuration, repetition, sanitized
failure code, optional elapsed time and token usage, final Markdown response,
assertions, manual criteria, event kinds, requested tools, original metadata
receipts and artifact observations. Missing usage/evidence stays "Not reported".
Zero is shown only when zero was actually reported.

Execution evidence is the original Host declaration: fixture, realModel,
nativeEffect or physicalDevice, with original source/environment/references.
A fixture result does not become a live-provider, effect or device acceptance
claim because the UI runs on a native platform.

Comparison selection uses actual admitted observation IDs from retained reports.
Unprepared rows cannot enter the original compare API, which requires actual
Session-bearing observations. The
original comparison determines comparability, reason, statuses and optional
latency/token deltas. The UI adds no score, retry, inferred usage or statistical
claim. Unknown future reasons remain visible as their original text.

## Localization and accessibility

All fixed controls and presentation labels use the dedicated AgentTestingUI
English/Hebrew table in the existing HanlinLocalization bundle. Layout direction,
tint, Dynamic Type and native navigation adapt to the host. JSON/code fields
explicitly use LTR monospaced editing while ordinary user text inherits direction.
Status remains written text as well as color. Controls have stable
hanlin-agent-testing-* accessibility identifiers.

## Focused acceptance

The new workspace test suite exercises the actual original runner at held or
throwing SessionFactory/HostPreparation boundaries. It creates no Host, provider or store and
does not duplicate producer assertion/effect suites.

Ten methods (eleven cases with the immediate-Stop route parameter) cover immutable captured definitions, immediate Stop, joined
uncooperative preparation and overlap rejection, stale progress, atomic invalid
imports/case edits, canonical Unicode/schema-byte round trips, export-only
reports/selected observation comparison and invalid user selection before any
factory call. Two focused Host preparation methods also verify frozen row
identity/order, unprepared report export, exclusion from Session-based comparison
and retained stopping lifetime. Blocked/cancelled/notRun observations in these tests remain those
actual original statuses; they are not successful execution fixtures.

The only local validation permitted in this source lane is Google Swift
-frontend -parse and structural/source checks. Apple typechecking, macro and
actor-isolation validation, execution of the eleven cases, native system
picker/export dialogs and original application Run/Stop remain separate
PRO03-owned gates. Do not call this source-only result a native pass.

After dependency-complete integration, verify:

1. The optional SDK module and focused tests compile without changing the
   existing ChatUI consumer closure or platform minimums.
2. Real iPhone/iPad and macOS native controls, Hebrew/English, RTL/LTR, keyboard,
   Dynamic Type and actual suite import/export.
3. Invalid schema/fixture/import leaves the original draft and run records intact.
4. Explicit Run/Stop through the actual approved app factory, including held
   preparation/effect drain and retained original receipts.
5. Actual six-status rows, missing usage, fixture/live/native/device evidence
   and original comparable/incomparable results.
6. Closing the complete workspace joins its own operation before Host disposal.

The actual app factory remains owned by PRO02. No factory, manifest change or
native job is supplied or dispatched by this UI source unit.
