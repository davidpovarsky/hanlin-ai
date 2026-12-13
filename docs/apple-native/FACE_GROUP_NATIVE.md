# Original native face grouping service

`HanlinAppleFaceGroupService` maps 17 operations to Apple's public iOS/macOS 27 `FaceGroupAnalyzer`: passive capabilities, native state, image ingest/update, read-only identification, explicit group update, every public face/asset/entity query, asset deletion, gallery clearing and native purge. The original framework owns its model and persistent data.

## Original Host authority and lifetime

The original Host derives both URLs from its existing file scope, retains one session for that exact owner lifetime, and rechecks its own account/workspace/caller authority. Neither a JSON value nor a source correlation identifier supplies either path.

```swift
let directoryGrant = try HanlinFaceGroupDirectoryGrant(
    workingDirectory: originalHostDedicatedChild,
    withinOwnedRoot: originalHostOwnedRoot)
let session = HanlinAppleFaceGroupSession(directoryGrant: directoryGrant)
// Retain this original session in the Host owner, rather than recreating it.
let result = try await HanlinAppleFaceGroupService().execute(
    validatedRequest, session: session,
    inputs: authorizedImageInputs,
    onObservation: originalProvisionalObservationSink)
```

The grant captures call/lifetime evidence; it is not a new permission registry. It accepts only an existing writable local directory directly below the original Host's existing writable root. Root equality, symbolic links, root aliases, traversal/containment escapes and remote URLs are refused. Directory device/inode identity and resolved containment are rechecked before native construction and each operation. The Host must prevent path substitution and competing owners/processes for the lifetime of the native call. A generic URL alone is not proof of ownership.

Creating the session is passive. The first admitted non-purge operation constructs one original analyzer; later calls reuse it. Even reads require the directory grant because native initialization manages persistence. The session rejects overlapping calls. A process-lifetime Boolean admission permits only one native analyzer construction attempt across all Hanlin face sessions in this process. The fence is consumed after input and directory validation, immediately before the native constructor; it is never released after constructor failure, cancellation after admission, close or purge. Invalid inputs/grants do not consume it. Capabilities and session initialization remain passive. `close()` refuses a busy session and then prevents further calls while releasing its native reference; the SDK supplies no explicit close receipt.

Repeated fresh analyzers in the first native experiment caused an SDK CoreData duplicate-model failure. The public boundary therefore blocks every second native construction through this service in a process instead of leaving that known crash path available. Reuse the original active Host-owned session; another owner/session after retirement requires a fresh application process. The fence stores only one Boolean, exposes no reset/release, and shares no analyzer or owner data. Capabilities reports `nativeSessionPolicy` and `newNativeSessionAvailable` independently of API presence/model readiness. The original Host must own all FaceGroupAnalyzer construction in this process; independently created analyzers cannot be discovered or reconciled through the public SDK. Multiple native owners/instances remain unsupported and were not reproduced.

## Resources and native identities

Ingest and identify accept exactly one ordered set of original `HanlinAppleResourceInput` values or inline image bytes, matching unique stable `sourceIdentifiers`. The original coordinated snapshot is reused. ImageIO requires successful native decoding and its reported complete status before persistent state is opened; byte-identical type-hinted temporary files remain alive until the native sequence finishes or throws. This gate establishes native decodability, not encoded-file integrity. The initial native experiment accepted a PNG shortened to half its original byte count with zero faces; that failed completeness expectation is retained as evidence. The service follows the original decoder semantics and adds no format parser. No personal face photo is downloaded or Photos library implicitly opened.

Source/face/entity IDs are preserved without naming people or minting permission tokens, Photos identifiers or links. Native CGRect fields retain `coordinateSpace: "native"`; no undocumented orientation or normalization is inferred from a different framework. An empty finding stays empty. A separate nonbiometric label supplied by a user does not become an inferred real-person identity.

## Transactions, cancellation and irreversible purge

Actual native source observations may be streamed through the Swift callback. They remain provisional. The final `acknowledged` field is set only after the native mutation or ingest sequence completes. Apple documents rollback for `faceGroupProcessing` errors from insert/update and asset deletion; this layer propagates native errors and does not generalize that promise to all failure types. An indeterminate outcome requires reading the original native state, not automatic replay.

Task cancellation is checked before admission and after a completed read. Image snapshots remain alive through native completion. A completed mutation acknowledgment survives late cancellation with a warning. Ingest does not silently invoke the separate group update, and identify uses the original read-only API without inserting images.

Native purge is irreversible. It is allowed only on this retained session's admitted dedicated child after the session has opened its own analyzer. The session is retired before purge dispatch, including an uncertain failure, and its analyzer reference is released. Purge does not open a fresh analyzer or recreate data afterward. A closed or retired session cannot be reused.

## Acceptance boundaries

The admission test races 32 calls against an isolated instance of the exact production Boolean fence, verifies only one admission, and neither consumes nor resets the process singleton. The native test uses one newly generated UUID fixture root, its dedicated child, locally generated flat-color PNGs and a recursive before-state manifest recorded before any native analyzer is constructed. Every negative directory case terminates at grant admission without calling Apple APIs. Identity replacement, passive session closure, an unopened purge and a signature-only PNG rejected by the native decoder are separate admission cases. All test filesystem cleanup is restricted to the exact created fixture identity; the native fixture remains available for the evidence receipt.

The retained-session scenario covers no-face ingest, original source preservation, native query results, explicit group update, read-only identification, busy rejection, asset deletion and native purge. Positive face detection, positive group membership and geometry interpretation require a permitted positive fixture and remain unaccepted. Persistence across new analyzer instances, multiple-owner native isolation, Host directory-grant binding, agent/SDK/tool UI exposure, physical-device and full-app gates are separate. This leaf does not globally register the family.

## Primary API references

- https://developer.apple.com/documentation/mediaintelligence/facegroupanalyzer
- https://developer.apple.com/documentation/mediaintelligence/mediaintelligenceimageasset
- https://developer.apple.com/documentation/mediaintelligence/facegroupanalyzer/update(subprogress:)
- https://developer.apple.com/documentation/mediaintelligence/facegroupanalyzer/purge(workingdirectory:)
- https://developer.apple.com/documentation/mediaintelligence/mediaintelligenceerror/facegroupprocessing

The installed Xcode 27 public Swift interface is the compilation authority. Apple documents persistent working-directory ownership, stable image identifiers, read-only identification and specific rollback semantics. Its purge documentation explicitly describes permanent irreversible deletion; it does not authorize an arbitrary filesystem directory.
