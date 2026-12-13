import type {MiniAppFileServices} from '@hanlin/host-services';
import {decodeState, encodeState, MAX_STATE_TEXT, type ImageEditState} from './model';

export const STATE_FILE = 'image-editor-v1.json';
export const PNG_FILE = 'image-editor/edited-image.png';

// The original captured native context selects the installed-package scope.
// These functions neither choose a physical root nor substitute another store.
export async function loadState(files: MiniAppFileServices): Promise<ImageEditState | null> {
  const base64 = await files.readBase64(STATE_FILE, 'state');
  if (base64 === null) return null;
  if (!base64.length || base64.length > 4 * Math.ceil(MAX_STATE_TEXT / 3)) {
    throw new Error('Invalid saved image editor size');
  }
  const data = NSData.alloc().initWithBase64EncodedStringOptions(base64, 0);
  if (!data || data.length > MAX_STATE_TEXT) throw new Error('Invalid saved image editor bytes');
  const text = NSString.alloc().initWithDataEncoding(data, NSUTF8StringEncoding);
  if (!text) throw new Error('Saved image editor state is not UTF-8');
  return decodeState(text.toString());
}

export async function saveState(files: MiniAppFileServices, state: ImageEditState): Promise<void> {
  const data = NSString.stringWithString(encodeState(state)).dataUsingEncoding(NSUTF8StringEncoding);
  if (!data) throw new Error('Image editor state could not be encoded');
  await files.writeBase64(STATE_FILE, data.base64EncodedStringWithOptions(0), 'state');
}

export async function savePNG(files: MiniAppFileServices, base64: string): Promise<void> {
  if (typeof base64 !== 'string' || !base64.startsWith('iVBORw0KGgo')) throw new Error('The native renderer returned no PNG');
  await files.writeBase64(PNG_FILE, base64, 'documents');
}
