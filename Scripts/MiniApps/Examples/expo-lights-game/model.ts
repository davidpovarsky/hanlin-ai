import {decodeJSON, encodeJSON, exactRecord} from './json-state';
export type Language = 'he' | 'en';
export const MAX_MOVES = 200;
export const PUZZLES = [
  {he: 'אלכסון', en: 'Diagonal', scramble: [0, 4, 8]},
  {he: 'קצוות', en: 'Edges', scramble: [1, 3, 5, 7]},
  {he: 'מפגש', en: 'Crossing', scramble: [0, 1, 4, 6, 8]},
] as const;
export interface GameState {
  schemaVersion: 1;
  language: Language;
  puzzle: number;
  presses: number[];
}
function validCell(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value < 9;
}
export function pressCells(cells: readonly boolean[], index: number): boolean[] {
  if (cells.length !== 9 || Array.from(cells).some(cell => typeof cell !== 'boolean') || !validCell(index)) {
    throw new Error('Invalid board or cell');
  }
  const row = Math.floor(index / 3);
  const column = index % 3;
  return cells.map((lit, candidate) => {
    const distance = Math.abs(Math.floor(candidate / 3) - row) + Math.abs(candidate % 3 - column);
    return distance <= 1 ? !lit : lit;
  });
}
function startingBoard(puzzle: number): boolean[] {
  let cells = Array<boolean>(9).fill(false);
  for (const index of PUZZLES[puzzle].scramble) cells = pressCells(cells, index);
  return cells;
}
export function initialState(language: Language = 'he', puzzle = 0): GameState {
  return validateState({schemaVersion: 1, language, puzzle, presses: []});
}
export function validateState(value: unknown): GameState {
  const state = exactRecord(value, ['schemaVersion', 'language', 'puzzle', 'presses']);
  if (state.schemaVersion !== 1 || !['he', 'en'].includes(state.language as string)
    || typeof state.puzzle !== 'number' || !Number.isInteger(state.puzzle)
    || state.puzzle < 0 || state.puzzle >= PUZZLES.length
    || !Array.isArray(state.presses) || state.presses.length > MAX_MOVES
    || Array.from(state.presses).some(index => !validCell(index))) throw new Error('Invalid game state');
  let cells = startingBoard(state.puzzle);
  for (const index of state.presses as number[]) {
    if (cells.every(lit => !lit)) throw new Error('Moves after a completed puzzle');
    cells = pressCells(cells, index);
  }
  return {...state, presses: [...state.presses]} as GameState;
}
export function boardFor(state: GameState): boolean[] {
  const valid = validateState(state);
  return valid.presses.reduce((cells, index) => pressCells(cells, index), startingBoard(valid.puzzle));
}
export function isSolved(state: GameState): boolean { return boardFor(state).every(lit => !lit); }
export function play(state: GameState, index: number): GameState {
  validateState(state);
  if (!validCell(index) || state.presses.length >= MAX_MOVES || isSolved(state)) {
    throw new Error('Move is unavailable');
  }
  return validateState({...state, presses: [...state.presses, index]});
}
export function undo(state: GameState): GameState {
  validateState(state);
  return {...state, presses: state.presses.slice(0, -1)};
}
export function encodeState(state: GameState): Uint8Array { return encodeJSON(validateState(state)); }
export function decodeState(bytes: Uint8Array): GameState { return validateState(decodeJSON(bytes)); }
