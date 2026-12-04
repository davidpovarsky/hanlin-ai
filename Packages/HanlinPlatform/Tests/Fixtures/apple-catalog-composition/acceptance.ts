import type {
  HanlinAppleImageArtifact, HanlinAppleImageEdit, HanlinAppleImageEncoding,
  HanlinAppleParameters, HanlinAppleResult, HanlinValue, HanlinMediaTime
} from "./apple-api";

const metadata = { typeIdentifier: "public.png", pixelWidth: 1, pixelHeight: 1, byteCount: 4 };
export const inline: HanlinAppleImageArtifact = { ...metadata, dataBase64: "AA==" };
export const file: HanlinAppleImageArtifact = { ...metadata, fileURL: "file:///authorized/output.png" };
// @ts-expect-error An artifact must have exactly one payload.
export const missingPayload: HanlinAppleImageArtifact = metadata;
// @ts-expect-error Inline and file payloads cannot both be present.
export const conflictingPayload: HanlinAppleImageArtifact = { ...metadata, dataBase64: "AA==", fileURL: "file:///x" };
// @ts-expect-error A payload does not replace the required native image metadata.
export const missingGeometry: HanlinAppleImageArtifact = { dataBase64: "AA==" };

const rect = { x: 0, y: 0, width: 1, height: 1 };
export const inlineOverlay: HanlinAppleImageEdit = { kind: "composite", rect, overlayImageBase64: "AA==" };
export const scopedOverlay: HanlinAppleImageEdit = { kind: "composite", rect, overlayInputIndex: 0 };
// @ts-expect-error The edit discriminator is retained beside its oneOf.
export const missingKind: HanlinAppleImageEdit = { rect, overlayInputIndex: 0 };
// @ts-expect-error An overlay requires one source.
export const missingOverlay: HanlinAppleImageEdit = { kind: "composite", rect };
// @ts-expect-error An overlay cannot supply both source kinds.
export const conflictingOverlay: HanlinAppleImageEdit = { kind: "composite", rect, overlayInputIndex: 0, overlayImageBase64: "AA==" };
export const flipped: HanlinAppleImageEdit = { kind: "flip", horizontal: true, vertical: false };
// @ts-expect-error A flip must select at least one true axis.
export const emptyFlip: HanlinAppleImageEdit = { kind: "flip", horizontal: false, vertical: false };
export const adjusted: HanlinAppleImageEdit = { kind: "color_controls", brightness: 0 };
// @ts-expect-error Color controls require a selected adjustment, including a valid zero.
export const emptyAdjustment: HanlinAppleImageEdit = { kind: "color_controls" };

export const encoding: HanlinAppleImageEncoding = { typeIdentifier: "public.jpeg", backgroundColor: { red: 1, green: 1, blue: 1, alpha: 1 } };
// @ts-expect-error allOf narrows the existing required alpha to opaque.
export const translucent: HanlinAppleImageEncoding = { backgroundColor: { red: 1, green: 1, blue: 1, alpha: 0.5 } };
// @ts-expect-error allOf retains the referenced color fields.
export const incompleteColor: HanlinAppleImageEncoding = { backgroundColor: { alpha: 1 } };

export const exactMetadata: HanlinValue = { type: "integer", value: "9007199254740993" };
// @ts-expect-error The original integer codec uses decimal strings.
export const roundedMetadata: HanlinValue = { type: "integer", value: 9007199254740993 };
export const renderRequest: HanlinAppleParameters<"image.render"> = { operation: "render", imageBase64: "AA==", edits: [flipped, inlineOverlay] };
export function nativePixels(result: HanlinAppleResult<"image.render">): number {
  return result.output.pixelWidth * result.output.pixelHeight;
}
export function exactNativeTime(time: HanlinMediaTime): string {
  return time.value + ":" + time.epoch;
}
