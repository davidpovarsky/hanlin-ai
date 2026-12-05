# Original Media VideoToolbox codec queries

## Scope and source ownership

This leaf implements the remaining APPLE03 native VideoToolbox capability-query seam in the original `HanlinAppleMediaService`. Asana provenance is APPLE03 `1221037587993893` under Apple master `1221037595047730`. The isolated branch is `hanlin/completion-video-codec-a88b616f`, based on `607b089364e6283c414792010657661037735430`.

Only five new family files are owned here: contracts, the original service extension, the additive family descriptor extension, the new native test suite and this document. Existing Media operations, catalog, allCases, result, inputs, export, conversion, capture and playback remain byte-identical. The original Media/MusicUnderstanding/SoundAnalysis owner, central Tool/Host/UI/localization owners and original global registration/composition owner retain their scope. Forty-one missing historical worktree locations remain UNKNOWN; absence of a process was not used to take over their work.

The accepted discovery packet is `/var/lib/sentinelx/uploads/hanlin-completion-a88b616f/video-codec/discovery-20261204T1542.json`, SHA-256 `e9baedbfa2c7046c7dcefb39375ce61d0501efdb37eb41cce10f51272c3a835c`. Fresh GCP refs/worktrees/Heartbeat/Asana and both actual Mac checks preceded the first write. `ALLOCATION-01.json` records the final scope. The two-file early API checkpoint is `3fbb26380d1dd9535f4109795c5cbb2cf6737cb2`; actual portable Swift 6.4.3 grammar passed, with no claim of native typechecking at that checkpoint.

## Native API and exact operations

`HanlinAppleMediaService.executeVideoCodec(_:limits:) async throws -> HanlinMediaVideoCodecResult` is a concurrent extension of the original service. It uses no input or output resource, capture/playback engine, compression session, decompression session or alternate codec implementation.

| Original family operation | Request | Actual Apple query | Response |
| --- | --- | --- | --- |
| `media.video_encoders` | Optional explicit `includeStandardDefinitionDVEncoders`; optional bounded `maximumResults` | `VTCopyVideoEncoderList` | Actual encoder identities, UInt32 codecs, optional native metadata, original count and truthful truncation |
| `media.video_encoder_properties` | Required UInt32 `codecType`, positive `width`/`height`; optional exact `encoderID` and result limit | `VTCopySupportedPropertyDictionaryForEncoder` | Actual selected encoder ID, requested coordinates, sorted native property metadata, original property count and truncation |
| `media.video_hardware_decode` | Explicit nonempty unique UInt32 `codecTypes` | `VTIsHardwareDecodeSupported` for every requested value | Exact native Boolean per codec in caller order |

The optional include-DV flag is absent from native options unless the caller supplies it. No default encoder identifier is manufactured. Property selection exposes only the installed public encoder-ID key; there is no fallback selector, guessed preset or claim that a requested size is supported because it passes admission.

The query observes system metadata. It does not prove a file can be encoded/muxed/played, reserve a hardware resource or promise current capacity. A false hardware result does not assert that software decoding is unavailable. A true result does not guarantee capacity at the time of a later operation.

## Request and projection admission

`HanlinMediaVideoCodecLimits` is a trusted Swift value and is not Codable. JSON has no policy, URL, path, resource grant, output or authority field. The public `validateWireByteCount(_:)` validates the trusted policy and raw UTF-8 length before `Data` or canonical JSON decoding. The known-operation Host can later reuse this same validator; this leaf does not claim to pre-bound an earlier generic Tool envelope.

Standard limits are:

| Boundary | Standard value |
| --- | ---: |
| Request UTF-8 bytes | 65,536 |
| Explicit codec list | 64 unique values |
| Returned encoders/properties | Default 128; maximum 512 |
| Native dictionary/list entry count | 4,096 |
| Width or height | 8,192 |
| Width × height | 33,554,432, checked for overflow |
| A projected string or typed encoder ID | 16,384 UTF-8 bytes |
| Aggregate projected text | 1,048,576 UTF-8 bytes |
| A property's supported-value list | 1,024 |
| Final serialized response | 2,097,152 bytes |

Typed arrays and strings are checked before request serialization. The final canonical serialized size is checked as well. Exact operation-specific keys, nulls, numeric types, duplicate codec values, missing coordinates and inapplicable fields are enforced. UInt32 zero and maximum values are permitted as explicit query inputs: their meaning is delegated to Apple, not guessed by a custom codec registry.

Native list/dictionary count is inspected before Swift projection. Each projected string and documented value list is bounded, followed by a final actual serialized response check. The underlying synchronous Apple query can allocate native metadata before the caller sees or bounds it; these guards do not claim to constrain Apple's internal memory allocation.

The returned original count comes from the actual native array/dictionary. A caller-selected result limit may produce an honestly truncated success. A trusted projection or final-byte limit violation throws and does not return a partial successful result. No pagination cursor or progress beyond this snapshot is invented.

## Metadata fidelity

Codec UInt32 remains authoritative. A human-readable FourCC is included only if all four bytes are printable ASCII. Optional hardware/instance-limit/frame-reordering fields remain absent when absent in the native dictionary. No inferred false/default is inserted. A present native field with an incompatible documented type is listed under `unprojectedNativeKeys`.

Native numeric metadata uses `HanlinMediaVideoNativeNumber { numberString, numberObjCType }`. This preserves the actual `NSNumber.stringValue` and Objective-C numeric type, including UInt64 GPU identifiers above JavaScript's exact integer range and native non-finite spellings. These fields are not silently converted into JSON doubles.

Documented property values retain their actual string, Boolean or numeric kind. An unsupported CF scalar has an explicit native type ID; it is not stringified into an invented value. Unknown metadata keys are reported by name. Selection-property dictionary keys may be listed, but their unprojected values are not presented as a replacement for the size-qualified property query. Apple's developer-level property documentation stays SDK metadata and is not a new user card.

## Errors, cancellation and platform behavior

Every nonzero native OSStatus becomes an `NSOSStatusErrorDomain` error with its exact signed code and query name. A missing expected native output is an error. No native failure is converted into an empty success, guessed support, fallback encoder or a software-decoder conclusion.

The service checks cancellation before validation/native calls, after each synchronous native query, during per-row/property/value projection and before return. Apple does not expose cancellation for an individual synchronous metadata query; cancellation cannot interrupt that native call midway. No background task or native session outlives the query wrapper. Unsupported platforms retain the original `HanlinAppleMediaError.frameworkUnavailable` behavior.

## SDK provenance

The actual installed MacOSX 27.0 SDK headers were read before implementation:

| Header | SHA-256 |
| --- | --- |
| `VTVideoEncoderList.h` | `6d14c7d160b8955733afc0a672e90b9527c61595a9aeb5f56d69f4ef86b8a916` |
| `VTDecompressionSession.h` | `ca65a68a7b1040fc13ce19236b8df2d5a5d35e707fcac0ba8874811535f8d8ef` |
| `VTSession.h` | `be4d4a31784876eda173a867ba161d9933560fca6bc1108b07d0a8199e0d5370` |

The public APIs are present on the installed macOS and iOS SDKs; watchOS is excluded. The include-DV option requires macOS 12 / iOS 15, below the original package's supported deployment targets. The globally unavailable `kVTVideoEncoderList_SupportsMultiPass` symbol is deliberately unused. No private API is used.

## Actual qualification and retained failures

The new `HanlinAppleMediaVideoCodecTests` suite executed **17 methods / 56 executions, all PASS with zero failures and zero skips**, on `cac2d50c3c28fd38ffd2b92214bdf3080ee2031f`. It covers actual encoder-list option/identity/count parity, an actual 64×64 H.264 property query, exact native unsupported-encoder OSStatus, original hardware-query Boolean parity, request/projection bounds, cancellation before native entry, native Foundation numeric precision and distinct Boolean/number/unsupported CF values. Contract-only projection fixtures remain labeled separately from actual native query results.

The first source `400a7538860702cdae4df36eda6b8897341be3dd` failed its original production compile at `VTCopySupportedPropertyDictionaryForEncoder`: Swift imports this C function with six explicit argument labels. That job, `job_6190b6176fd0`, ended on December 4, 2026 at 16:16:15 UTC with exit 1 and **zero test executions**. Its source, full log and receipt are retained; log SHA-256 is `d95124829fa246f3c7934dc65060bb07a6dae64b1df6e1e100c202b97e23291b`.

The successor changes only three call expressions—one production call and two independent direct-native test oracle calls—to the imported labels. All argument expressions, assertions, policies and DTOs remain unchanged. An independent reviewer checked the full-file inverse and closed the narrow correction before the next gate. The earlier full source/header review was explicitly not a native typecheck and did not claim otherwise.

| Gate | Exact source and actual outcome |
| --- | --- |
| Native macOS | `cac2d50c`, job `job_bac4fa03dec0`, started 16:19:23 UTC and ended 16:20:07 UTC; **17 methods / 56 executions PASS**, 0 failure/skip |
| Original production closure | **231 source/resource/test files verified**, including all 230 original four-module production/resource files and only the new test suite; package and source hashes unchanged during execution |
| Public Swift client | Plain `import HanlinScriptDeviceServices`, original compiled modules, actual public decoder/policy/service/descriptors typecheck **PASS**; no query replay |
| iOS compilation | `cac2d50c`, job `job_90f0f83551fd`, generic iOS 27 Simulator arm64 `build-for-testing`, started 16:26:01 UTC and ended 16:27:15 UTC; **PASS**, 231 hashes unchanged, **0 runtime executions**, no simulator |
| Schemas | **6 schemas** checked; **13 valid fixtures** (3 request contracts, 5 actual native query DTOs, 5 Foundation/CF projection fixtures); **30 invalid JSON cases rejected** |
| Original generated TypeScript | Strict `exactOptionalPropertyTypes`, `noUncheckedIndexedAccess` and no-emit checks **PASS** in both existing Expo and NativeScript compilers, including **12 negative type cases**; compiler files unchanged |

The Expo compiler reported **6.0.3** while its installed `package.json` reported **6.0.2**; this observed discrepancy is retained. NativeScript reported/package version **5.9.3**. No dependency or compiler was installed or changed. Schema and declaration checks do not publish an SDK.

Two harness pre-entry corrections are separate from native service acceptance: the public probe initially expected the legacy SwiftPM `arm64-apple-macosx/debug/Modules` layout, while the actual original Xcode backend emitted `out/Products/Debug`; no probe compiler ran until the actual path was found. The initial iOS preparation passed one dependency path as a string instead of the original manager's CLI list; the manager rejected it before any iOS dispatch. The caller was corrected to a one-element list containing that same in-workspace `Package.swift`. No manager path, permission, lock or capacity policy was changed. The native test cohort was never replayed after its successful execution.

Actual observations on this one Mac snapshot, with each result limited to one row for truncation checks:

- Apple returned **27 encoders** with the include-DV option absent or false, and **32** with it true. The returned first encoder had codec integer **24**, so no printable FourCC was invented.
- The 64×64 H.264 query selected `com.apple.videotoolbox.videoencoder.ave.avc` and returned **139 native property keys**. The bounded result truthfully reports truncation.
- H.264 (`avc1`) and HEVC (`hvc1`) hardware-decoding queries returned true; explicit codec 0 and UInt32 maximum returned false. These are observations, not a cross-device support table or a hardware reservation.
- An explicitly nonexistent encoder returned **OSStatus −12908**. The wrapper preserved the exact `NSOSStatusErrorDomain` code.

The final catalog metadata corrects only the property-query documentation URL to Apple's verified Swift argument-label URL. Contracts, service and test source remain exactly `cac2d50c`; the catalog's schema, code and descriptor fields otherwise remain identical. This URL-only change is qualified by the full-file inverse and syntax check, not a native test replay. Source examples remain reviewed snippets rather than verbatim executed samples.

Evidence is retained under `/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/video-codec/`:

| Evidence | SHA-256 |
| --- | --- |
| `LABELS-CORRECTION-03.json` | `8f7f8a78dfc2f4c24f98fdfba38d60823d11b44f76b0ebcfffbdfaa5d7759a40` |
| Native raw log | `355b1390a9b88053f8a992dff95780d4dfe04ccb603e92c7eefbb6aeb8fcd988` |
| `native-cac2d50c-01/CUSTODY-VERIFIED-01.json` (50 files) | `47721f6e803f675a87b9445137f7a268e3d9c55d1cfdcfa4d7e9bf9b94911de4` |
| Native/public phase closure | `764b30801259605f04dcae94afe946b90ddd6a68b12b0f46e1647ddbec0be55a` |
| iOS raw log | `bf57f3e5648f83252afb2bdcd6f0b2bfedce7be7ee74acd441f14d94f24117de` |
| `ios-cac2d50c-01/CUSTODY-VERIFIED-01.json` (12 files) | `f187106c301ec9fba59b2739d94a4cc994fbbf439c93c0b65ad97937d58440f9` |
| `cross-runtime-cac2d50c-01/RESULT.json` | `61541108abaa7d52ab8002d946da32c1ba7f3f88835244d03e76d6a44fe43d7a` |

The original Mac products and xcresult are retained in their owned managed caches, with product hashes in the receipts. This handoff does not claim a full encrypted archive. Own native/iOS processes ended, source/cache locks were re-acquired for custody verification and released, and no further native phase remains in this lane.

The additive `mediaVideoCodecOperations` descriptor property creates no registration or registry. Native Swift acceptance will not imply global catalog composition, Tool/Host binding, generated product SDK exposure, UI behavior or App/TestFlight acceptance. Those remain explicit original-owner integration gates. The source examples are reviewed snippets; they have not been executed verbatim.
