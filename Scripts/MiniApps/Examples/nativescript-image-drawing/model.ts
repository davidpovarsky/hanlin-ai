export const ROTATIONS = [0, 45, 90, 180] as const;
export const SCALES = [50, 75, 100, 125, 150] as const;
export const UNDO_LIMIT = 20;
export const MAX_STATE_TEXT = 4096;
export type Language = 'he' | 'en';
export type EditAction = 'rotate' | 'zoomIn' | 'zoomOut' | 'left' | 'right' | 'up' | 'down';
export interface ImageEditState {
  readonly schemaVersion: 1;
  readonly sourceID: 'native-drawing-v1';
  readonly language: Language;
  readonly rotation: (typeof ROTATIONS)[number];
  readonly scalePercent: (typeof SCALES)[number];
  readonly offsetX: number;
  readonly offsetY: number;
}

const fields = ['schemaVersion', 'sourceID', 'language', 'rotation', 'scalePercent', 'offsetX', 'offsetY'] as const;
function choice<T extends string | number>(value: unknown, allowed: readonly T[]): T {
  if (!allowed.includes(value as T)) throw new Error('Invalid image editor option');
  return value as T;
}
function offset(value: unknown): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < -24 || value > 24 || value % 8 !== 0) {
    throw new Error('Invalid image editor position');
  }
  return value;
}

export function validateState(value: unknown): ImageEditState {
  if (value === null || typeof value !== 'object' || Array.isArray(value)
    || ![Object.prototype, null].includes(Object.getPrototypeOf(value))
    || Object.keys(value).length !== fields.length
    || fields.some(field => !Object.hasOwn(value, field))) throw new Error('Invalid image editor fields');
  const input = value as Record<string, unknown>;
  if (input.schemaVersion !== 1 || input.sourceID !== 'native-drawing-v1') {
    throw new Error('Unsupported image editor state');
  }
  return {schemaVersion: 1, sourceID: 'native-drawing-v1',
    language: choice(input.language, ['he', 'en'] as const),
    rotation: choice(input.rotation, ROTATIONS), scalePercent: choice(input.scalePercent, SCALES),
    offsetX: offset(input.offsetX), offsetY: offset(input.offsetY)};
}

export function initialState(language: Language = 'he'): ImageEditState {
  return validateState({schemaVersion: 1, sourceID: 'native-drawing-v1', language,
    rotation: 0, scalePercent: 100, offsetX: 0, offsetY: 0});
}

export function decodeState(text: string): ImageEditState {
  if (typeof text !== 'string' || text.length === 0 || text.length > MAX_STATE_TEXT) {
    throw new Error('Invalid image editor state size');
  }
  return validateState(JSON.parse(text) as unknown);
}

export function encodeState(state: ImageEditState): string {
  return JSON.stringify(validateState(state));
}

export function statesEqual(first: ImageEditState, second: ImageEditState | null): boolean {
  return second !== null && fields.every(key => first[key] === second[key]);
}

export function withLanguage(state: ImageEditState, language: Language): ImageEditState {
  return validateState({...state, language});
}

export function edit(state: ImageEditState, action: EditAction): ImageEditState {
  const current = validateState(state);
  const scaleIndex = SCALES.indexOf(current.scalePercent);
  const clampOffset = (value: number) => Math.max(-24, Math.min(24, value));
  switch (action) {
    case 'rotate': return {...current, rotation: ROTATIONS[(ROTATIONS.indexOf(current.rotation) + 1) % ROTATIONS.length]!};
    case 'zoomIn': return {...current, scalePercent: SCALES[Math.min(SCALES.length - 1, scaleIndex + 1)]!};
    case 'zoomOut': return {...current, scalePercent: SCALES[Math.max(0, scaleIndex - 1)]!};
    case 'left': return {...current, offsetX: clampOffset(current.offsetX - 8)};
    case 'right': return {...current, offsetX: clampOffset(current.offsetX + 8)};
    case 'up': return {...current, offsetY: clampOffset(current.offsetY - 8)};
    case 'down': return {...current, offsetY: clampOffset(current.offsetY + 8)};
    default: throw new Error('Unsupported image edit');
  }
}

export function remember(history: readonly ImageEditState[], previous: ImageEditState): ImageEditState[] {
  return [...history.slice(-(UNDO_LIMIT - 1)).map(validateState), validateState(previous)];
}

export function undo(current: ImageEditState, history: readonly ImageEditState[]): {
  state: ImageEditState; history: ImageEditState[];
} {
  const valid = validateState(current);
  if (!history.length) return {state: valid, history: []};
  return {state: withLanguage(validateState(history[history.length - 1]), valid.language),
    history: history.slice(0, -1).map(validateState)};
}

export function geometry(state: ImageEditState): {
  canvas: {width: number; height: number};
  rectangle: {x: number; y: number; width: number; height: number};
  rotationDegrees: number;
} {
  const current = validateState(state);
  const width = 80 * current.scalePercent / 100;
  const height = 40 * current.scalePercent / 100;
  return {canvas: {width: 128, height: 128},
    rectangle: {x: 64 - width / 2 + current.offsetX, y: 64 - height / 2 + current.offsetY, width, height},
    rotationDegrees: current.rotation};
}
