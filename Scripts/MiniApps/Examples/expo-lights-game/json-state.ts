// Ordinary UTF-8 JSON. Escaped non-ASCII characters keep writes independent of
// optional TextEncoder globals; reads accept valid UTF-8 from external editors.
export const MAX_STATE_BYTES = 16_384;

export function exactRecord(value: unknown, keys: readonly string[]): Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)
    || ![Object.prototype, null].includes(Object.getPrototypeOf(value))
    || Object.keys(value).length !== keys.length
    || keys.some(key => !Object.hasOwn(value, key))) {
    throw new Error('Invalid saved state fields');
  }
  return value as Record<string, unknown>;
}

export function encodeJSON(value: unknown): Uint8Array {
  const json = JSON.stringify(value);
  if (json === undefined) throw new Error('State is not JSON');
  const ascii = json.replace(/[\u007f-\uffff]/g,
    character => '\\u' + character.charCodeAt(0).toString(16).padStart(4, '0'));
  if (ascii.length > MAX_STATE_BYTES) throw new Error('Saved state is too large');
  return Uint8Array.from(ascii, character => character.charCodeAt(0));
}

export function decodeJSON(bytes: Uint8Array): unknown {
  if (bytes.byteLength === 0 || bytes.byteLength > MAX_STATE_BYTES) {
    throw new Error('Invalid saved state size');
  }
  const escaped = Array.from(bytes, byte => '%' + byte.toString(16).padStart(2, '0')).join('');
  return JSON.parse(decodeURIComponent(escaped)) as unknown;
}
