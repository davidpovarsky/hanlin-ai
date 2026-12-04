# CloudKit integration with the original Host and builtin tool

## Source and ownership

The native service is the original HanlinScriptDeviceServices CloudKit implementation from local commits 635526c0c922ced916fe22486d3cedf33591e096 and c7ff227bf17c199973d6340456b5b446c486364a, published as d160c5b91d817814aa218cb0a782a1121ff7b029. Its full tree is d5f6dfc146ee190c7a0750634774f196bbf4dac1.

This additive bridge owns only HanlinSystemServicesBroker+Cloud.swift, AppleNativeTool+Cloud.swift, HanlinAppleCloudHostRequest.swift, HanlinAppleCloudHostBridgeTests.swift and this document. The central broker, canonical capability authority, builtin registry, global catalog, original SDK/Session, MiniApp adapters and UI ownership remain with their existing integration owners.

No container, schema, SwiftData store, synchronization engine, push delegate, scene registry, artifact registry or offline write queue is installed by these files.

## Required central seams

The original HanlinSystemServicesBroker receives these trusted optional dependencies:

    let cloudService: HanlinAppleCloudService?
    let cloudSharingPresenter: HanlinCloudSharingPresenter?

    public init(
        cloudService: HanlinAppleCloudService? = nil,
        cloudSharingPresenter: HanlinCloudSharingPresenter? = nil
    )

HanlinCloudSharingPresenter is a main-actor, Sendable asynchronous throwing closure accepting the native HanlinAppleCloudSharingContext and the original HanlinHostCallContext. The original visible host supplies and owns it. The presenter must revalidate its execution context and scene before presenting context.makeSharingController(). A JSON argument cannot supply either dependency.

The central route validates the current schema revision, original operation allowlist and canonical cloud capability, then calls:

    executeCloudOperation(
        operationID: String,
        parametersJSON: String,
        inputs: [HanlinAppleResourceInput],
        context: HanlinHostCallContext
    ) async throws -> String

The operation namespace is cloudkit. The existing canonical capability remains cloud, with cloudkit as a metadata alias. Typed inputs are accepted only for cloudkit.modify and must exactly match its asset handle set. comparisonInput is never accepted by this family.

The central tool adds Kind.cloud and uses cloudToolDescription, validateCloudInputs, cloudResultBlocks, cloudResultIsIncomplete and cloudWriteReceiptAfterRevocation. It includes inputAttachments in the original tool envelope. After merging operation properties, it assigns cloudToolScopeSchema to parameters.scope so the private/shared change-feed schema cannot hide explicitly supported public core operations. Selected native requests still reject unsupported scopes. Existing attachment resolution, leases and output/result storage remain unchanged.

The global host catalog registers the original five cloudOperations and six cloudHostOperations through nonisolated cloudHostDescriptor(_:). This projection documents the host response envelope and removes outputResourceID from export arguments: the original host chooses a new scoped destination. Configuration and native presenter requirements remain explicit. Descriptor availability is separate from signed-account, runtime-engine and device evidence.

## One typed argument boundary

HanlinAppleCloudHostRequest.decode(operationID:parametersJSON:) uses the existing canonical HanlinJSONValue parser and the original typed CloudKit contracts. It rejects a mismatched operation field, unknown operations, schema/container/zone authority in JSON, raw predicates and output paths before native dispatch. Integers retain Int64 precision, with no binary64 conversion in this Host projection.

Core actions reuse HanlinAppleCloudRequest. The additional actions use strict collection, asset, share and change request values. A caller may provide a matching operation field; it is removed only before decoding an advanced operation's exact DTO. Unknown and explicit-null fields fail.

The unique mutation.assets handles define a canonical sorted input order. validateCloudInputs checks that inputAttachments is exactly that set, with no duplicates or missing/extra handles, then returns the sorted order to the existing resolver. bindAlreadyAuthorizedAssets binds the resulting resource array to the same handles. Neither function creates a resource grant. Direct Swift/Expo/NativeScript/SDK adapters must retain that order when supplying native inputs.

Native CloudKit schema, field, scope and write validation still happens inside the original service. This projection does not replace it or broaden a configured collection.

## Honest configuration and native output

Without an injected service, cloudkit.collections returns the original empty collection result with hostConfiguration=notConfigured. Every operational call rejects. No CKContainer.default(), synthetic application identity, production account query or default collection is created to make discovery appear configured.

With an explicitly injected service, the bridge returns its native result and hostConfiguration=configured. An empty configured service remains distinct from absent configuration.

The host envelope contains:

| Field | Meaning |
| --- | --- |
| operationID | Exact cloudkit operation selected by the caller. |
| nativeResult | Original typed native result, encoded through the canonical value codec; includes exact per-record/control outcomes. |
| completionStatus | completed or partial, including incomplete native receipts or failed post-commit presentation/registration. |
| hostConfiguration | configured or notConfigured; no account authorization inference. |
| hostOutputs | Only actual committed asset exports and original host file/artifact metadata. |
| sharingPresentation | notPresented, presented or presentationFailed when preparing a native share. |
| presentationError | Sanitized native presentation failure after preserving receipts. |
| payloadWithheldAfterRevocation | True only when record/file payload has been withheld after the original input authority ended. |
| automaticRetryAllowed | False. No implicit write, sharing, asset or synchronization retry occurs. |

A partial host result never converts an actual native saved/deleted receipt into an unknown or failed write. Likewise an unknown native write outcome is never reported committed.

## Original file and artifact authority

cloudkit.export_asset takes a collection ID, explicitly allowed database scope, record name and asset field. It accepts neither outputResourceID nor a path. The original HanlinFileService resolves a new AppleOutputs/UUID/cloud-asset destination in the current app/package/workspace scope. Agent exports require the original agentWorkspace rather than falling back into legacy unscoped storage. Existing files are never overwritten.

The native CloudKit export uses the original coordinated resource snapshot and exclusive output primitive. Once the native output commits, the bridge preserves that receipt through late cancellation, fingerprinting problems or artifact registration failures. An uncommitted empty directory may be removed; committed files are retained.

NativeUIFileReference contains the original virtual path, scope and workspace provenance, never an absolute model-controlled file URL. Agent artifacts register through the already-issued agentWorkspaceAccess handle. No parallel artifact registry is introduced.

CKAsset does not carry an authoritative MIME type or original filename. The bridge reports application/octet-stream and the actual host-assigned filename; it does not invent content metadata. The existing native preview/share actions receive only a retained original file reference. A CKRecord never receives a fabricated iCloud Drive URL.

## Sharing and revocation

Before any native share lookup or mutation, prepare_share requires both context.canPresentUI and an injected trusted original presenter. Headless agent contexts and absent presenters reject before preparing a share. Native receipt data survives a later presentation failure. The presenter receives the original context and must revalidate it at presentation time. This bridge never selects a global window or sends invitations automatically.

After the original attachment lease ends, the central builtin route must use cloudWriteReceiptAfterRevocation(response). It returns a redacted receipt only when a native saved, deleted, unknown or committed-file outcome exists. Saved record fields, fetched payloads and file actions are removed. Per-record saved, failed and unknown outcomes remain distinct. Pure reads and observedPresent/observedAbsent control results never become write receipts.

The builtin result cards show actual collection metadata, native record identifiers/change tags/fields, tombstones, control and sharing outcomes, partial errors and committed file outputs. They use the existing NativeUIBlock renderer and file actions. Opening a record in a source application still requires a real host-provided route; no route is fabricated here.

## Verification boundaries

The native service's prior 25 unique methods /46 cases remain unchanged and are not rerun for this bridge.

The new source test file contains two explicitly separate suites:

- HanlinAppleCloudHostRequestTests: five original typed-boundary methods, including 12 parameterized invalid-authority cases, exact Int64/Data/Date preservation, deterministic asset handles and resource rejection. This suite runs in the isolated native component harness.
- HanlinAppleCloudHostBridgeTests: eight tests importing the original AI_Hanlin app. They check original broker injection, adapters, builtin attachment rejection, revision/operation/resource gates, presenter preflight, revoked partial write receipts, observed-versus-committed outcomes and the original UI/schema boundary. They require the coordinated real App gate and are excluded when AI_Hanlin is unavailable.

A Swift frontend parse of the two new App extension files is syntax evidence only. It is not an App type-check, App build, runtime adapter execution, native UI presentation, live-account acceptance or production gate.

The scoped native contract gate finished 2026-12-04 at04:31:14UTC with actual xcodebuild exit0: five methods /16 executions passed, zero failed/skipped. It used exact original source and test bytes in HanlinCloudHostNativeChecks on iOS27 simulator027B412D-C785-4FC7-8437-3002B619DEB7, with isolated derived data7dd30f8c84c6510e9fc931d7. Evidence is host-contract-01.xcresult and its source manifest under /Users/m1/builds/hanlin-completion-cloud-host-a88b616f. No previously passing CloudKit suite was rerun. Full original App tests, actual JavaScript runtime numeric parity, live signed dev-container CRUD/pagination/conflicts/offline behavior, cross-account sharing, provisioned cross-application access and physical-device production remain separate acceptance work. No live user-data mutation is used to manufacture those gates.
