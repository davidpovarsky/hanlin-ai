import { createHash } from 'node:crypto';

export class GatewayError extends Error {
  constructor(code, status = 400, details = undefined) {
    super(code);
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

export const fail = (code, status, details) => { throw new GatewayError(code, status, details); };
export const digest = value => createHash('sha256').update(typeof value === 'string' ? value : JSON.stringify(value)).digest('hex');
export const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
export const exact = (actual, expected, code = 'invalid_request') => {
  if (actual !== expected) fail(code, 400);
};
export function boundedString(value, max = 128, code = 'invalid_request') {
  if (typeof value !== 'string' || !value.length || Buffer.byteLength(value) > max || /[\u0000-\u001f\u007f]/u.test(value)) fail(code, 400);
  return value;
}
export function uuid(value) {
  boundedString(value, 36);
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu.test(value)) fail('invalid_uuid', 400);
  return value.toLowerCase();
}
export function revision(value) {
  if (typeof value !== 'string' || !/^(0|[1-9][0-9]{0,19})$/u.test(value) || BigInt(value) > 18446744073709551615n) fail('invalid_capability_revision', 400);
  return value;
}
export function strictKeys(value, allowed, required = []) {
  if (!isObject(value) || Object.keys(value).some(key => !allowed.includes(key)) || required.some(key => !(key in value))) fail('invalid_request', 400);
}
export function canonical(value) {
  if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
  if (isObject(value)) return '{' + Object.keys(value).sort().map(key => JSON.stringify(key) + ':' + canonical(value[key])).join(',') + '}';
  return JSON.stringify(value);
}

// Preserve the exact accepted native argument bytes. Also reject duplicate keys and
// excessive nesting before JSON.parse can silently normalize an ambiguous request.
export function parseWireJSON(text, argumentPath = ['params', 'arguments', 'arguments']) {
  let i = 0, argumentJSON;
  const ws = () => { while (i < text.length && /\s/u.test(text[i])) i++; };
  const string = () => {
    const start = i++;
    while (i < text.length) {
      const c = text[i++];
      if (c === '\\') i++;
      else if (c === '"') return JSON.parse(text.slice(start, i));
    }
    fail('invalid_json', 400);
  };
  const visit = (path, depth) => {
    if (depth > 40) fail('json_depth_exceeded', 400);
    ws(); const start = i;
    if (text[i] === '{') {
      i++; ws(); const keys = new Set();
      if (text[i] !== '}') while (true) {
        ws(); if (text[i] !== '"') fail('invalid_json', 400);
        const key = string();
        if (keys.has(key)) fail('duplicate_json_key', 400);
        keys.add(key); ws(); if (text[i++] !== ':') fail('invalid_json', 400);
        visit([...path, key], depth + 1); ws();
        if (text[i] !== ',') break;
        i++;
      }
      if (text[i++] !== '}') fail('invalid_json', 400);
    } else if (text[i] === '[') {
      i++; ws(); let n = 0;
      if (text[i] !== ']') while (true) {
        visit([...path, n++], depth + 1); ws();
        if (text[i] !== ',') break;
        i++;
      }
      if (text[i++] !== ']') fail('invalid_json', 400);
    } else if (text[i] === '"') string();
    else {
      while (i < text.length && !/[\s,}\]]/u.test(text[i])) i++;
      if (start === i) fail('invalid_json', 400);
    }
    if (path.length === argumentPath.length && path.every((part, at) => part === argumentPath[at])) argumentJSON = text.slice(start, i);
  };
  try {
    visit([], 0); ws(); if (i !== text.length) fail('invalid_json', 400);
    return { value: JSON.parse(text), argumentJSON };
  } catch (error) {
    if (error instanceof GatewayError) throw error;
    fail('invalid_json', 400);
  }
}
