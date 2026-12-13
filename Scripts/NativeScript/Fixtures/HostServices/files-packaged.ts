// Resolve the original shipped package.json/types entry, not the source module.
import {
  createHostServices, type MiniAppFileArea, type MiniAppFileServices,
} from '../../../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services';

const files: MiniAppFileServices = createHostServices().files;
const area: MiniAppFileArea = 'state';
const loaded: Promise<string | null> = files.readBase64('draft.json', area);
const saved: Promise<{ok: true}> = files.writeBase64('draft.json', 'e30=', area);
const removed: Promise<{ok: true}> = files.delete('draft.json', area);
const names: Promise<string[]> = files.list(area);
// @ts-expect-error The installed package chooses its storage owner; no global area.
files.readBase64('draft.json', 'global');
// @ts-expect-error The public wire accepts explicit base64 text, not implicit bytes.
files.writeBase64('image.png', new Uint8Array());
void [loaded, saved, removed, names];
