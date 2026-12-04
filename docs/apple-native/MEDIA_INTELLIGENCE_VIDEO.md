# Original MediaIntelligence video service

`HanlinAppleMediaIntelligenceService` uses the public iOS/macOS 27 `VideoAnalyzer.shared` with `KeyFrameAnalysisRequest` and `HighlightAnalysisRequest`. It returns native representative times, ranges and levels. It creates no model, capture session or persistent media store.

## Original host integration

The host admits exactly one `HanlinAppleResourceInput` through its existing resource authority and decodes `HanlinMediaIntelligenceRequest` with `externalVideoProvided: true`. Inline `videoBase64` is mutually exclusive with that input. `sourceIdentifier` is an opaque correlation value; it does not grant access, identify a Photos object, or select a filesystem path. Bind the original admitted resource to the result in the existing host. The family catalogue deliberately remains unexposed until that original binding is provided.

```swift
var request = HanlinMediaIntelligenceRequest(operation: .keyFrame)
request.sourceIdentifier = authorizedResourceID
let result = try await HanlinAppleMediaIntelligenceService()
    .execute(request, input: authorizedVideoInput)
```

Use the existing media player or frame extraction operation with the same authorized source and `result.keyFrame`. Do not manufacture an Apple deep link from the correlation identifier.

## Input ownership and native limits

The original coordinated file snapshot and restricted `HanlinAppleMediaService.nativeAsset` are reused. Protected content and every non-self-contained track are rejected before the URL-only MediaIntelligence call. This matters because the public analyzer accepts a URL rather than a configured AVAsset and cannot inherit AVAsset reference restrictions.

A private ephemeral copy keeps the same snapshot bytes with a MIME-derived container extension for Apple URL consumers. It is deleted after the native call actually returns. A distinct native asset identity prevents caller identifier reuse from becoming a stale content cache key.

The native analyzer has no public cancel function. The service observes task cancellation before admission and after native completion, and retains its input until completion. It does not claim prompt interruption of native processing. Native async and per-request errors propagate without invented timestamps or highlights.

All times use the original `HanlinMediaTime`/`HanlinMediaTimeRange` contracts, including string Int64 values and epochs. Native highlight levels retain their textual Float representation and a finite numeric convenience value when available. Their undocumented scale is not labeled as confidence or probability.

## Acceptance boundaries

The owned native suite uses locally generated H.264 MOV frames and checks original byte preservation, file/inline inputs, source correlation, actual native keyframe/highlight results and exact shared timing serialization. A separate real AVMutableMovie reference container exercises rejection of a non-self-contained track. Native receipts distinguish macOS execution from iOS compilation. Host/agent/SDK/UI, physical device and full application acceptance remain separate. `FaceGroupAnalyzer` is a separate native API that requires an explicitly authorized working directory and image scope; it is not silently instantiated by this video service.
