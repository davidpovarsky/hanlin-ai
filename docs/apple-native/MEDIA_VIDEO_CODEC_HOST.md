# Original VideoToolbox queries through the Host and Tool

## Scope and acceptance

This five-file leaf connects the existing `HanlinAppleMediaService.executeVideoCodec` query API to the original Hanlin Host and `apple_media` Tool. It preserves the native service, request/result contracts, capability descriptors, tests and source identities accepted in native leaf `57d1248ab39935ec3a91db0188925562141e98f5` and integrated at base `1fe5757c90d306e27b6209b53a31d06d6f90da19`.

The leaf owns only the new Broker extension, Tool extension, two App test files and this document. Existing central Broker/Tool routing and localization are a separate root-owned change. The original PRO03 owner retains global capability composition, Tool registry, App/test manifests and SDK publication. The leaf alone does not make these queries globally discoverable or demonstrate a running App integration.

Future membership request to that owner is limited to the following two production and two test files. No target manifest is edited here.

| Intended original target | New source path |
| --- | --- |
| App production | `AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+MediaVideoCodec.swift` |
| App production | `AI_HLY/Downstream/HostServices/Tools/AppleNativeTool+MediaVideoCodec.swift` |
| App tests | `AI_HLYTests/HanlinAppleMediaVideoCodecHostTests.swift` |
| App tests | `AI_HLYTests/HanlinAppleMediaVideoCodecToolTests.swift` |

The two App suites contain **35 methods / 98 authored parameter executions: Host 15/49 and Tool 20/49**. Their status is **AUTHORED_NOT_RUN**. Portable Swift grammar checks do not typecheck imported App modules, execute macros, render SwiftUI or prove runtime behavior. No App, simulator or native service suite is dispatched by this leaf. The original native 17-method/56-execution pass, separate generic iOS Simulator arm64 compile, schema and Expo/NativeScript checks remain source-qualified predecessor evidence and are not counted again as Host acceptance.

## Operations and admission

| Known Host operation | Original native operation | Inputs |
| --- | --- | --- |
| `media.video_encoders` | `video_encoders` | Optional `includeStandardDefinitionDVEncoders` and `maximumResults` |
| `media.video_encoder_properties` | `video_encoder_properties` | Explicit UInt32 `codecType`, `width`, `height`; optional exact `encoderID` and `maximumResults` |
| `media.video_hardware_decode` | `video_hardware_decode` | Explicit unique UInt32 `codecTypes` array |

`HanlinAppleMediaVideoCodecHostRequest.operation(for:)` recognizes only these three complete IDs. It does not accept a namespace alias, prefix match, original file-media operation or conversion operation.

`decode(operationID:parametersJSON:inputCount:)` rejects an unknown operation or any nonzero input count, including a negative count, before allocating JSON `Data`. The original native `HanlinMediaVideoCodecLimits.standard` then checks the UTF-8 wire size before parsing; its current request ceiling is 65,536 bytes. The original canonical value decoder requires an object. An explicitly supplied `operation` must be the exact selected native operation; null, another operation or another type is rejected. The selected operation is injected through the original canonical value encoder and the same strict native request decoder checks the completed request, including the final canonical wire limit. Native type rules, operation-specific fields, UInt32 bounds, exact encoder IDs and omitted defaults remain authoritative. No JSON property can widen the trusted native policy or supply resource authority.

These are **known-operation parameters**. The generic outer `apple.invoke` / Tool envelope has already been parsed to obtain the operation ID. This leaf makes no claim that the generic outer envelope has a new 64 KiB pre-allocation boundary.

The Tool helper `validateMediaVideoCodecInputs(operationID:parameters:attachments:)` accepts an already parsed original `HanlinObject<HanlinJSONValue>`. Every supplied `inputAttachments` value is rejected, including null or an empty array. Before the existing canonical encoder it checks the operation's original key set, count and null rejection. It uses the original `HanlinValueLimits` for structural depth, collection sizes, string/key bytes, node count and payload size, then calls the same Host/native decoder. The encoder's structural validation precedes serialization; its final encoded-payload check is not claimed to precede the encoder's own `Data` allocation. Accepted queries return an empty handle list, so no attachment resolver or FileService input is needed.

## Execution and authority

The new Broker entry point is:

```swift
func executeMediaVideoCodecRequest(
    _ request: HanlinMediaVideoCodecRequest,
    context: HanlinHostCallContext
) async throws -> String
```

It uses the existing `requireCapability("media", context:)`, cancellation check and original request validation, invokes `executeVideoCodec` exactly once, then rechecks cancellation and the original capability before delivering the original DTO with `HanlinAppleJSONValueTransport.encodedDTOData`. It does not introduce an authority registry, output publisher, background query loop or alternate native engine. The synchronous native queries retain their original cancellation boundary; no mid-call cancellation facility is invented.

The native service queries VideoToolbox's encoder list, encoder-property dictionary and hardware-decoding availability. It does not create a compression/decompression session, encode or decode media, capture, play, download models or write a result file. An OSStatus failure remains the original error instead of becoming a successful empty result. A hardware-decoding Boolean is only the native capability answer for that codec on that host; it is not a software-decoder result, a performance measurement or successful media conversion.

Root's corresponding central integration must route the known three IDs before the generic legacy Media decoder and reject input resources. Catalog transport must preserve these native response schemas: the legacy `mediaHostDescriptor` output-file decoration is inapplicable to these three query results. Root's Tool result classifier must use their own result cards instead of trying to decode them as `HanlinMediaResult`. The installed-path tests require the three original capability IDs and Tool schema entries before asserting behavior, so an unknown-operation rejection cannot masquerade as completed integration.

## Presentation

`mediaVideoCodecResultBlocks(json:)` checks the original response-byte ceiling before DTO `Data` allocation and decodes the existing result type. It validates the selected result shape and count relationships. Empty findings remain empty findings. Native warnings remain notices; genuine native truncation is not recast as an operation failure.

The original `NativeUIBlock` card, text and key-value types display:

- Exact UInt32 codec numbers, only the returned optional FourCC, native encoder identity and names.
- Requested and selected encoder IDs separately for property queries.
- Optional hardware, instance-limit and frame-reordering metadata only when returned. A returned `false` is shown as false rather than being omitted.
- Exact native number text with its Objective-C type tag. UInt64 values are not converted through `Double`; unsupported native scalar types retain their explicit native type ID.
- Native total and returned counts, native truncation, and separate UI preview counts.

The visible preview contains at most 24 top-level results, eight supported values/keys/warnings per respective section, and 512 characters per displayed text value. Omitted rows are counted; shortened text is marked with an ellipsis and an explanatory footnote. These presentation limits do not alter the returned native count or pretend that the native service truncated a complete result. Explicit copy actions retain the exact encoder/property/codec/value text they represent. Text resembling a URL remains text: this helper emits no Open/navigation/file/native-app action and invents no link or output receipt. It does not show raw source JSON as the card body.

The Tool description is exposed through `mediaVideoCodecToolDescription`. The result API is `mediaVideoCodecResultBlocks(json:) -> [NativeUIBlock]`. No progress or committed-file helper is applicable to these query-only operations. The 45 `videoCodec.*` EN/HE localization pairs are provided separately to the root localization owner in `media/video-codec-host/LOCALIZATION-01.json` (SHA-256 `8acef8ab6a9eab7371deae072ae1f2e67e943652702bf74a3d23b435d4c71a03`); existing Yes/No keys are reused.

## Captured fixture provenance

Five exact byte strings embedded in `VideoCodecHostFixtures` are reused read-only from the accepted native `cac2d50c` artifacts. The first three are actual native query DTOs. The last two are actual native CF/NSNumber projection test outputs; they are not claimed to be an observed encoder's inventory. Additional modified copies in the App tests are explicitly authored presentation stress/invalid-shape fixtures.

Artifact directory: `/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/video-codec/native-cac2d50c-01/evidence/native-artifacts-cac2d50c/`.

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `native-encoders-default.json` | 353 | `e8f0f25e020c67a11f2ddcac2723605da61a9f965501380428515617bb292cfc` |
| `native-properties.json` | 394 | `5e3e35c393ddb96a00299fe58ecdccbac66ea8ac0aa84752d798d17291dc5b62` |
| `native-hardware.json` | 319 | `1e40ebf580a3f69053fa382a21af5ac3048cd1b643bf93cbc8df2e6bcb88fd11` |
| `projection-number-uint64.json` | 87 | `5f7638dadee67a29227ada38749819d1c99301296e52addd997d3ec5d520add6` |
| `projection-property.json` | 424 | `059a39fbd4aa8aaa64ac4026fc91d9e79c4026efed61931d1b1b4046ff8fef44` |

## Authored acceptance coverage and remaining gates

Host tests cover exact operation selection; rejection of resources, nonobjects, foreign/null fields and mismatched operations; raw UTF-8 exact/excess boundaries; native numeric/default compatibility; cancellation before the native query; future actual Host/native DTO and OSStatus parity; and installed catalog/resource behavior. Tool tests cover typed admission parity, rejection before attachment resolution, native fixture presentation, UInt64 preservation, missing-versus-false metadata, invalid result/scalar rejection, response-byte admission, honest preview counts and future installed Tool success classification.

The actual Host/native parity and installed Tool/catalog cases are authored for the original App gate. They have not been executed in this leaf. No substitute App module, mocked native service, fake native result, source exclusion or broad test replay is used to claim acceptance. Global catalog/registry composition, original App build/test, real rendering and end-to-end authorization remain gates for the original integration owner.
