import {decodeJSON, encodeJSON, exactRecord} from './json-state';
export type Language = 'he' | 'en';
export const DAY_LABELS = {
  he: ['יום א׳', 'יום ב׳', 'יום ג׳', 'יום ד׳', 'יום ה׳', 'יום ו׳', 'שבת'],
  en: ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
} as const;
export interface DashboardState {
  schemaVersion: 1;
  language: Language;
  minutes: number[];
  selectedDay: number;
  dailyGoal: number;
  chartType: 'bar' | 'line';
}
export function initialState(language: Language = 'he'): DashboardState {
  return {schemaVersion: 1, language, minutes: [0, 0, 0, 0, 0, 0, 0],
    selectedDay: 0, dailyGoal: 30, chartType: 'bar'};
}
export function validateState(value: unknown): DashboardState {
  const state = exactRecord(value, ['schemaVersion', 'language', 'minutes', 'selectedDay', 'dailyGoal', 'chartType']);
  if (state.schemaVersion !== 1 || !['he', 'en'].includes(state.language as string)
    || !Array.isArray(state.minutes) || state.minutes.length !== 7
    || Array.from(state.minutes).some(minutes => typeof minutes !== 'number' || !Number.isInteger(minutes)
      || minutes < 0 || minutes > 240 || minutes % 5 !== 0)
    || typeof state.selectedDay !== 'number' || !Number.isInteger(state.selectedDay)
    || state.selectedDay < 0 || state.selectedDay > 6
    || typeof state.dailyGoal !== 'number' || !Number.isInteger(state.dailyGoal)
    || state.dailyGoal < 5 || state.dailyGoal > 240 || state.dailyGoal % 5 !== 0
    || !['bar', 'line'].includes(state.chartType as string)) throw new Error('Invalid dashboard state');
  return {...state, minutes: [...state.minutes]} as DashboardState;
}
export function setDayMinutes(state: DashboardState, day: number, minutes: number): DashboardState {
  validateState(state);
  if (!Number.isInteger(day) || day < 0 || day > 6) throw new Error('Invalid day');
  const updated = [...state.minutes];
  updated[day] = minutes;
  return validateState({...state, minutes: updated});
}
export function summary(state: DashboardState) {
  validateState(state);
  const total = state.minutes.reduce((sum, minutes) => sum + minutes, 0);
  return {total, average: Math.round(total / 7),
    activeDays: state.minutes.filter(minutes => minutes > 0).length,
    goalDays: state.minutes.filter(minutes => minutes >= state.dailyGoal).length,
    weeklyGoal: state.dailyGoal * 7,
    goalProgress: Math.min(1, total / (state.dailyGoal * 7))};
}
export function chartData(state: DashboardState): {x: string; y: number}[] {
  validateState(state);
  return state.minutes.map((minutes, index) => ({x: DAY_LABELS[state.language][index], y: minutes}));
}
export function encodeState(state: DashboardState): Uint8Array { return encodeJSON(validateState(state)); }
export function decodeState(bytes: Uint8Array): DashboardState { return validateState(decodeJSON(bytes)); }
