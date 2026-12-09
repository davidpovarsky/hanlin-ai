import {createHostServices, type MiniAppFileArea, type MiniAppFileServices} from '../../host-services';
const files: MiniAppFileServices = createHostServices().files;
const area: MiniAppFileArea = 'state';
const missingOrBytes: Promise<string | null> = files.readBase64('draft.json', area);
const saved: Promise<{ok: true}> = files.writeBase64('draft.json', 'e30=', area);
const removed: Promise<{ok: true}> = files.delete('draft.json', area);
const names: Promise<string[]> = files.list(area);
void [missingOrBytes, saved, removed, names];
