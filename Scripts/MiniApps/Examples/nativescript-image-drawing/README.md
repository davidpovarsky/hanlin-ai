# Native Image Drawing and Editor

This is the existing NativeScript image example, extended in place. Its original package name and gallery record are retained. NativeScript Core 9.1.4 supplies Page, ScrollView, GridLayout, Button, Image and ImageSource. The existing UIKit renderer draws the built-in asymmetric red/blue image on a transparent 128 × 128 canvas.

## Edit and save

The native Hebrew/English interface supports RTL/LTR, the original clockwise 0° → 45° → 90° → 180° cycle, five scales from 50% to 150%, position steps of 8 pixels within ±24, a bounded 20-edit Undo history, and a before/after view. Before/after is a temporary preview; “Save edited PNG” exports the actual edited transform. It uses the existing ImageSource PNG encoder.

“Save state” writes a validated version-1 JSON record through the original `@hanlin/host-services.files` API to `state/image-editor-v1.json`. “Save edited PNG” writes real PNG bytes to `documents/image-editor/edited-image.png` in that same installed package's original Host scope. These are virtual areas and paths, not device-global filesystem locations. The current original capability policy remains all/direct-access; `files` manifest metadata describes this example's needs and adds no approval gate.

Save/reset/export success appears only after the original native operation acknowledges it. There is one in-flight operation per Page, no automatic write retry and no hidden autosave. Unsaved transforms stay in memory until explicit Save. Hidden Pages do not update native views; their existing pending result may update their own local state, which is displayed when that Page returns. No current/global app selects the provider.

Invalid or unreadable saved state blocks edits and writes. Retry loads again; a confirmed Reset replaces saved state only after the actual write succeeds. A display retry preserves edits. Errors do not silently reset existing bytes, and no UserDefaults or alternate store is used. Language persists with the state; Undo preserves the current language. Simultaneous installations are scoped by their actual installed package IDs. Separate windows of the same installation intentionally use the same canonical persisted state; this example does not claim the unrelated legacy per-window directory API's isolation.

## Original renderer retained

`drawing.ts` is unchanged: SHA256 `0d6b26a7908444c8cab5e7e2e777e3d8b134e2dbf1075c52c9dea14e79a89a52`. Its finite geometry, positive dimensions and 16-million-pixel budget checks remain intact. On launch, `checkNativeDrawing` still exercises all eight invalid inputs and a real native 90° render. Its original `miniapps-native-drawing` log receipt is preserved. A TypeScript/model pass is not a UIKit pass.

The model contains only validated transform arithmetic, versioned state and Undo. It does not implement a renderer. This bounded example edits the existing built-in image; it does not claim photo-library/camera import, arbitrary image editing, system sharing or particles.

## Original authoring and acceptance route

Copy the original project from Developer Studio's Example Gallery, edit the independent source copy, validate, build, import and open with the original NativeScript engine. The SDK must contain the genuine files facade/source closure `8b67cff` + `0bf4fcb` (and its original closed dependencies). The earlier SDK 73ff artifact cannot be assumed to include this later API or example.

Required native acceptance remains:

1. In a fresh installed copy, capture the original eight-rejection/128 × 128 receipt and all four original angles. Keep the original `miniapps-drawing-image` and `miniapps-drawing-rotate` selectors.
2. In both Hebrew/RTL and English/LTR, change scale and position, Undo, and compare before/after. The ScrollView must keep all controls accessible in small and rotated windows.
3. Save a transform and language, close/reopen the installed app, and verify the exact state. Before/after and Undo history are intentionally transient.
4. Place malformed state in this installation's original state area. Verify no implicit overwrite; Retry and cancelled Reset preserve bytes, and confirmed Reset requires a real acknowledgement.
5. Save edited PNG; read the actual original package document, decode it as PNG, verify 128 × 128 and alpha, and compare its pixels with the requested transform. A label alone is not export evidence.
6. Exercise two actual package installations and overlapping Page operations. Preserve original file/session policy; do not infer Host isolation or NativeScript VM execution from Node fixtures.

New stable selectors use `demo.imageEditor.` followed by `root`, `title`, `description`, `viewMode`, `transform`, `status`, `diagnostic`, `language`, `zoomOut`, `zoomIn`, `left`, `right`, `up`, `down`, `undo`, `compare`, `save`, `png`, `retry`, `reset`, `confirmReset` and `cancelReset`. Actual acknowledged writes additionally produce `miniapps-image-editor-saved` or `miniapps-image-editor-png` receipts in the existing runtime trace.

Model/source checks, original SDK/Metro validation, native render/persistence/RTL interaction, App install and physical-device gates remain separate. No later shipping SDK or native acceptance is claimed by this source example.

## Public original APIs

- https://docs.nativescript.org/core/image-source
- https://docs.nativescript.org/ui/image
- https://developer.apple.com/documentation/uikit/uigraphicsimagerenderer
- https://scriptable.app/docs/reference/drawcontext/ — feature comparison only

No Scriptable runtime, new Expo module or frozen Hanlin Canvas implementation is used. ScriptWidget's original ImageIO pipeline retains its separate renderer and native tests.
