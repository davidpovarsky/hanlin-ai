# Original Host media output binding

## Scope

The original `HanlinSystemServicesBroker` exposes all eight operations of
`HanlinAppleMediaService` through the existing `apple.invoke` route. The built-in
`apple_media` tool uses that same route. Swift, Expo, NativeScript, runtime/free-code
and the application SDK continue using their existing adapters and issued contexts.
No new media engine, artifact registry, account, transport or storage namespace is
introduced. The source implementation remains in `HanlinScriptDeviceServices`.

| Operation | Native effect | Host result |
|---|---|---|
| `media.inspect_asset` | Inspect actual audiovisual asset | Unchanged native result |
| `media.read_metadata` | Read supplied asset metadata | Unchanged native result |
| `media.list_tracks` | Inspect native tracks and formats | Unchanged native result |
| `media.export_capabilities` | Evaluate actual preset/container compatibility | Unchanged native result |
| `media.export_asset` | Export/trim/convert into a new file | Native receipt plus `hostOutputs` in file mode |
| `media.extract_audio` | Export selected audio tracks | Native receipt plus `hostOutputs` in file mode |
| `media.extract_frames` | Generate frames at requested native times | Native per-index receipts plus ordered `hostOutputs` |
| `media.compose` | Compose explicitly supplied clips | Native receipt plus `hostOutputs` in file mode |

File mode remains the native default. Explicit inline mode returns the original
encoded bytes and creates no Host output files. This binding does not capture,
record, play media, request microphone access, download models or fetch URLs.

## Inputs and authority

The built-in tool accepts `operationID`, `parameters`, and optional ordered
`inputAttachments`. An attachment set and `parameters.inputBase64` are mutually
exclusive. The actual native request contract is validated before the original
attachment resolver reads any bytes. Unknown fields, nulls, invalid counts/times,
conflicting operation names, caller-supplied paths and forged workspace fields
fail validation. The original attachment leases stay open until native execution
returns. All operation allowlists and native capability checks remain in place.

Output destinations are chosen by the Host, using `HanlinFileService.physicalURL`
and the original caller's storage scope. Agent file output requires an actual
workspace context. App/package output retains that app/package owner; it never
falls back into agent or shared storage. An agent artifact handle is used only
when issued by the original host. IDs or file references in JSON are comparison
metadata, never authority to construct that handle.

## Additive response field

PRO-03 accepted `hostOutputs` in the cross-lane coordination contract. Existing
Swift request/result/protocol signatures, native result fields, schema revision,
and native operation identifiers are unchanged. Existing `HanlinMediaResult`
decoders ignore the new Host field. `apple.catalog` decorates the installed Host
response schema and tool exposure; the standalone native SDK catalog keeps its
direct Swift destination contract.

For file-mode output operations, the response adds `hostOutputs`. Inspection and
inline responses omit it. Each entry has:

| Field | Meaning |
|---|---|
| `requestIndex` | Present for a frame; the caller's original zero-based time index, including gaps in a partial batch |
| `nativeReceipt` | The original committed `HanlinMediaFrame` or `HanlinMediaExportReceipt`, without modifying its fields |
| `file` | Existing `NativeUIFileReference` for the actual retained bytes, including original scope, byte count and SHA-256 |
| `artifactReceipt` | Existing `HanlinAgentArtifactFileReceipt` when the issued agent handle was used; includes the original registry descriptor or its registration error |
| `registrationError` | Explicit absence/failure of artifact registration; does not revoke the native commit or erase the retained file |
| `namingError` | Failure to assign the actual native filename extension; the reference still points to the committed original file |
| `automaticRetryAllowed` | Always `false` for these committed output entries |

`file` is absent only if a committed frame lacks its matching destination or
fingerprint, or the native byte count cannot be represented by the
existing reference type; `registrationError` then explains this and the exact
native decimal byte count remains in `nativeReceipt`. No zero-length placeholder
or invented success is substituted. App/package outputs do not use the agent
artifact index and therefore normally omit both `artifactReceipt` and
`registrationError`.

Each output receives a unique `AppleOutputs/<UUID>/<filename>` within its original
scope. Native media work writes once through its existing staged, exclusive
publication primitive. When AVFoundation chooses the default format, the Host
assigns the actual extension afterward within the same directory. This is a
rename of the committed file, not another export or payload copy. The issued
`agentWorkspaceAccess.register` method verifies and indexes the retained file.
The Host does not claim an `fsync` guarantee that the native service did not return;
the optional `publicationDurable` field remains absent.

## Cancellation, failures and presentation

Cancellation before the native publication boundary throws. Native staging is
cleaned by the original service; the Host removes only empty preparation
directories. It never recursively deletes a directory that can contain a native
commit. A completed native file remains acknowledged even if cancellation,
workspace revocation, metadata registration or presentation fails afterward.

A cancelled frame batch contains only actually observed native frame entries.
`hostOutputs` contains only committed entries, preserving `requestIndex`; no
missing frames are fabricated or automatically retried. Index registration may
be retried later through the original workspace handle without repeating media
work. The existing registry deduplicates registration of the same retained file.

The built-in tool returns existing `NativeUIBlock` cards and verified-file
preview/share actions. It does not change a renderer, view layout or Chat SDK
contract. Partial/failed/cancelled native results are not reported as full tool
success. A completed native operation with an indexing warning preserves its
successful native receipt and explicitly displays the separate warning. Progress
comes from actual native service events.

## Integration owner requirements

PRO-03 owns the shared manifest/project changes. The root `Package.swift` has an
explicit source list for target `AI_Hanlin`; add these relative-to-`AI_HLY` paths:

- `Downstream/HostServices/System/HanlinSystemServicesBroker+Media.swift`
- `Downstream/HostServices/Tools/AppleNativeTool+Media.swift`

The Xcode project uses synchronized source membership plus exception lists.
Ensure both files have exactly the same module ownership as their existing
counterparts and are not compiled into a second module. Include
`AI_HLYTests/HanlinAppleMediaOutputBindingTests.swift` in the original hosted
`AI_HLYTests` target. No dependency, entitlement, Info.plist key, resource bundle,
App Group or package version is added by this unit.

## Focused native acceptance

Status at implementation handoff: **NOT_RUN**. This source change is not native
execution evidence. PRO-03 must attach the immutable tested SHA, build log,
selected/executed test counts and final xcresult. The previous native MOV/WAVE
service receipts remain valid for unchanged service code; they do not prove the
new Host binding.

Use the original `AI_HLY` scheme and a PRO-03-admitted iOS 27 simulator, preserving
its existing build configuration and authenticated dependencies. Select:

- `AI_HLYTests/HanlinAppleMediaHostBridgeTests/originalAdaptersInspectSuppliedLocalMedia()`
- `AI_HLYTests/HanlinAppleMediaOutputBindingTests`

The new suite defines eleven real tests:

1. `nativeFileExportUsesOriginalScopedStorageAndArtifactRegistry()` — actual WAVE export, bytes/hash/duration, correct extension, original index and foreign-workspace rejection.
2. `cancellationBeforePublicationLeavesNoOutput()` — cancellation at the native committing boundary and no published output.
3. `lateCancellationPreservesFileAndAllowsMetadataOnlyRecovery()` — committed receipt, retained bytes, registration failure and idempotent metadata recovery.
4. `revokedWorkspaceCannotRegisterOrPreviewACompletedOutput()` — native commit survives; revoked issued handle cannot index/preview; restored original authority can read the same file.
5. `framesKeepRequestedOrderActualPixelsAndPartialCancellationReceipts()` — real AVAssetWriter MOV, red/blue native frame pixels in caller order, cancellation after the first committed frame.
6. `concurrentExportsAndCompositionUseDistinctOriginalDestinations()` — concurrent real exports, independent paths, native composed duration.
7. `swiftExpoAndNativeScriptKeepOriginalMiniAppOutputScope()` — all three original adapters create actual file outputs under the same MiniApp owner, without agent-index leakage.
8. `invalidMediaContractsNeverResolveAttachmentBytes()` — malformed/forged contracts consume no authorized attachment bytes.
9. `builtinMediaToolReturnsOriginalFileActionsAndNativeSchema()` — real built-in tool execution, original workspace artifact, existing preview/share actions and all eight catalog bindings.
10. `inlineOutputPreservesNativeBytesWithoutHostFilePublication()` — explicit native inline receipt and hash, with no Host file/index mutation.
11. `cancelledOriginalFileLeaseKeepsCommittedMediaAcknowledgment()` — real original attachment registration/file lease, built-in-tool cancellation after native publication, preserved effect receipt and no UI file action from an ended lease.

Do not count a zero-test result, a dry run, a source grep, or unchanged native
service tests as acceptance of this Host binding. Full PDF/Vision and unrelated
speech/translation suites need not be duplicated for this scoped change.
