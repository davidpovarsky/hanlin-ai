# Shared native media service

## Contract and ownership

`HanlinAppleMediaService` is the sole AVFoundation file-inspection, frame-extraction and export/composition implementation. It reuses `HanlinAppleResourceAccess` snapshots and coordinated new-output staging. It creates no capture/playback engine, dispatcher, registry or artifact store. Existing capture, voice-input, TTS and Music owners are mapped in `WAVE3_MEDIA_OWNERSHIP_AND_COVERAGE.md`.

```swift
public struct HanlinAppleMediaService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinMediaProgress) async -> Void
    @concurrent public func execute(
        _ request: HanlinMediaRequest,
        inputs: [HanlinAppleResourceInput] = [],
        outputURL: URL? = nil,
        frameOutputURLs: [URL] = [],
        progress: ProgressHandler? = nil
    ) async throws -> HanlinMediaResult
}
```

The original host supplies an already authorized immutable input set and new output destinations. These Swift URLs are deliberately absent from JSON requests and responses. The host retains profile/workspace/artifact authorization and registers the returned receipts in the original Artifact Registry.

## Implemented operation coverage

| Stable operation | Native behavior | Relevant options and result |
| --- | --- | --- |
| `media.inspect_asset` | Typed asynchronous AVAsset loads | Native duration including indefinite/invalid kinds, readable/playable/exportable/composable/protected flags, transforms, native track groups and metadata formats |
| `media.read_metadata` | Per-format native metadata loads and native language sorting | Format and identifier filters, language preference, explicit binary inclusion; exact native NSNumber string/type, dates, data byte count and opaque-value descriptions |
| `media.list_tracks` | Native AVAssetTrack and CMFormatDescription inspection | Actual IDs and media types, source ranges, format/codec FourCCs, video/audio format properties, language, timing, transform and volume |
| `media.export_capabilities` | AVAssetExportSession compatibility on the actual asset | All native presets or a selected preset; actual compatible file types; optional native output-size/duration estimates and explicit estimate errors |
| `media.extract_frames` | AVAssetImageGenerator plus native ImageIO encoding | Exact rational or seconds times, native before/after tolerances, transform/aperture/dynamic range, optional maximum size, PNG/JPEG/HEIC; actual time, pixels, bit depth and per-index failures |
| `media.export_asset` | AVAssetExportSession | Native preset/type, trim range, network optimization, multiple passes, metadata policy, native audio time pitch/alternate-track handling and native progress |
| `media.extract_audio` | Selected audio tracks in AVMutableComposition, then the same exporter | Actual source track IDs and native filters, preserved source timings/language/volume, trimming, metadata and native audio format compatibility |
| `media.compose` | AVMutableComposition, CoreMedia range mapping, AVAudioMix and AVVideoComposition.Configuration | Per-clip source range/target start/duration, native track filters, gain/affine transforms, overlaps/gaps, optional render size and frame duration |

`inputBase64` is an explicitly inline input alternative to the typed input array. Every operation except compose requires exactly one asset. Empty filter arrays select no tracks/values. Track/media/format identifiers are the actual native raw values, not invented aliases.

## Input boundaries

File inputs are copied with coordinated IO and retained through native completion/cancellation. The original input never changes. AVURLAsset uses the public `AVURLAssetReferenceRestrictionsKey` with `forbidAll`: a supplied container cannot silently grant access to another local file or remote URL referenced inside it. Independently authorized sources can be supplied explicitly for composition. Reference assets that require ungranted files fail through the native reference policy. No second URL resolver is introduced.

## Exact timing and native bounds

Time inputs accept either `{seconds}` or `{value,timescale}`. The integer value is a canonical decimal Int64 string, and the scale is a positive native Int32. Time outputs retain value, scale, epoch, flags and kind; nonnumeric times do not become nonfinite JSON numbers. Requested frame time and actual returned native frame time remain separate.

Caller-requested source/target ranges must be positive and natively representable. Source ranges must fit the actual source. Composition time mapping preserves partial native-track intersections and empty portions. An omitted target start appends after the current end; explicit starts permit overlaps and gaps. Output transformations and codec compatibility remain native AVFoundation behavior.

No product file-size, clip-count, duration, frame-count, parallelism or memory quota is added. The IO hash chunk is a streaming implementation buffer, not a maximum file size. A requested `fileLengthLimitBytes` is Apple's **approximate** Int64 export bound; zero means no bound. Native overshoot produces an actual-size warning, not a fabricated strict guarantee. `allowsParallelizedExport` is only a macOS native property and is rejected if explicitly supplied on iOS.

## Output, cancellation and partial results

File output is the default. `outputURL` is used for one exported media file. `frameOutputURLs` must correspond exactly to `times` and `requestIndex`, with a distinct new destination for every frame. A file-backed frame result and progress event contain only its receipt and image properties; image bytes are released before processing the next frame. `outputMode:inline` explicitly requests encoded Data/base64.

Each native file is staged in a private directory beside its new destination. The service verifies output properties, size and SHA-256 before publication, then coordinates an exclusive public Darwin `renameatx_np(..., RENAME_EXCL)`. Existing files, symlinks or concurrent creators are never overwritten. Incomplete staging is removed. There is no separate store.

Cancellation before the first publication throws after native cancellation and cleanup. A successful commit is acknowledged even if cancellation arrives after publication. A frame batch interrupted after earlier file publications returns `completionStatus:cancelled`, `cancelled:true` and exactly the observed completed/failed frame entries. Missing later indices were not completed; the service does not replay them. If cancellation arrives after all requested file outputs were processed, the final completed/partial acknowledgment remains authoritative.

Per-frame native generation/encoding/output failures include NSError domain, code and description, their original request index, and `committed:false`. Mixed successful/failed frames produce partial; all failed frames produce failed. No absent frame is represented as success. Single-file native export errors throw.

## Metadata and transforms

Native export preserves/translates existing container metadata when policy is omitted. For compositions/extracted tracks, the first clip's source supplies container metadata. `removeUserData` invokes Apple's actual forSharing filter, which retains playback/copyright/commercial metadata according to Apple's policy; it is not a blanket anonymization claim. `replace` supplies exactly the typed metadata values; `merge` replaces identifiers present in the new list. Native output containers can omit/translate unsupported metadata.

Passthrough does not apply audio mixes or render a video composition. Explicit incompatible processing settings fail. Passthrough composition preserves native tracks/transforms, rather than pretending to produce a single rendered picture. Alternate-audio-track preservation cannot coexist with an audio mix, avoiding Apple's documented native exception.

## Verification status

- Read the installed Xcode 27 headers/Swift interfaces for AVAsset, AVAssetTrack, AVAssetExportSession, AVAssetImageGenerator, native composition, metadata filtering, CoreMedia time mapping, CoreVideo buffers and AVAssetWriter receivers.
- Authored 10 test functions, including 27 malformed-JSON cases. Generated fixture tests use actual AVAudioFile PCM, the current AVAssetWriter PixelBufferReceiver API, public CVMutablePixelBuffer, native H264 and metadata. They inspect actual native file/Data parity, rotated frame pixels, per-index failure, AAC trimming, native composition order/time scaling, cancellation before/after publication, partial frame cancellation and concurrent destination collision.
- Source JSON literal validation and whitespace checks can be performed on Google. Native compilation, test execution, generated-catalog export and all consumer/UI acceptance are **NOT_RUN** for this source until the parent publishes exact-source receipts.
- The shared static catalog contains 185 operation descriptors after this family. Descriptor presence does not assert broker/tool/engine binding; the original host decorates only actual connected paths.

## Primary references

- https://developer.apple.com/documentation/avfoundation/avasset
- https://developer.apple.com/documentation/avfoundation/avassetexportsession
- https://developer.apple.com/documentation/avfoundation/avassetimagegenerator
- https://developer.apple.com/documentation/avfoundation/avmutablecomposition
- https://developer.apple.com/documentation/avfoundation/avvideocomposition/configuration
- https://developer.apple.com/documentation/avfoundation/retrieving-media-metadata
- https://developer.apple.com/documentation/avfoundation/avmetadataitemfilter
- https://developer.apple.com/documentation/avfoundation/avurlassetreferencerestrictionskey
- https://developer.apple.com/documentation/coremedia/cmtimemapdurationfromrangetorange(_:fromrange:torange:)
- https://developer.apple.com/documentation/avfoundation/avassetwriter/inputpixelbufferreceiver(for:pixelbufferattributes:)
- Installed SDK: `usr/include/sys/stdio.h` declares the public exclusive rename for iOS 10+/macOS 10.12+.
