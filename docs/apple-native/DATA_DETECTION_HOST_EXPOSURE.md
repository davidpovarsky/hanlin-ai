# Original DataDetection Host integration

The completion root registers the existing `dataDetectionOperations` in the original global Apple catalog and adds `AppleNativeTool.Kind.dataDetection`, tool `apple_data_detection`, to the original tool registration path. The family itself is the reviewed original Foundation leaf `f63406e8ce9f5f34b06fe5f0739725e9f011441c`; the Composer and typed presentation are the reviewed three-file leaf `b2e27b70bd9deb2b6e5f48a918eb4f5fb2b463db`. They were integrated without altering those native production blobs.

## Dispatch and authority

The original capability metadata records `dataDetection` as a read operation on supplied text, without a system permission prompt. The original broker requires the trusted caller's Apple API and exact operation allowlist plus that family capability before execution, and checks cancellation and authority again before returning. No grants, caller context, attachments or file paths are inferred from JSON.

Host request decoding occurs before the generic broker allocates its unbounded JSON object. It invokes `HanlinAppleDataDetectionHostRequest.decode`, which bounds the original parameters at 524288 UTF-8 bytes before Data allocation and requires zero resources. The tool bounds its outer envelope at that limit plus4096 bytes and rejects every attachment key. Composer overrides pass through the same native request validation.

The single original `HanlinAppleDataDetectionService.execute` performs recognition. Results are serialized by `HanlinAppleJSONValueTransport.encodedDTOData`, preserving the original typed Date contract; the older generic broker ISO8601 formatter is not used for this family. Native matches, page boundaries and optional values remain unchanged.

## Discovery and presentation

Global catalog lookup and the existing capability snapshot expose exactly `dataDetection.capabilities` and `dataDetection.detect`; the broker advertises the tool ID only through its existing trusted-context checks. The original tool schema consumes those same descriptors. There is no additional detector, type generator, runtime bridge, renderer or permission store.

The existing optional Composer and typed presentation preserve model-selected types, explicit zero offset, actual UTF-16 ranges, native dates and timezone/duration/components. Cards are bounded to50 matches and only provide explicit copy actions. Native URL values remain display/copy text rather than synthesized navigation targets. Empty, partial and zero-progress pages use their real native paging status. See `DATA_DETECTION_HOST_PRESENTATION.md` for the original leaf semantics.

All484 previous localization entries remain unchanged. The reviewed English/Hebrew pairs are added only when no existing key is present; reused keys retain their existing translations.

## Verification boundaries

The native leaf already has source-qualified receipts: original58 passing cases, the two corrected/new native cases, separate TypeScript-export case, iOS27 generic arm64/x86_64 build-for-testing and strict installed Expo/NativeScript TypeScript checks. Integration does not replay these or relabel them as whole-App acceptance.

The original App test file now declares20 methods/49 cases: the leaf's17/42 plus three central tests/seven cases. Added cases verify exact installed tool/schema membership, five invalid inputs rejected before any attachment read, and actual broker/native Date-result parity. These remain **AUTHORED_NOT_RUN** until admitted by the original App executor. Portable Swift grammar and localization checks are not native App typechecking, rendered UI, device or release acceptance.

The three-family global catalog gate frozen at earlier `d4167b06` remains immutable and excludes this later DataDetection registration. Its results must not be transferred to this source without a separately qualified integration gate.
