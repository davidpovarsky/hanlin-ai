import {decodeJSON, encodeJSON, exactRecord} from './json-state';

export type Language = 'he' | 'en';
export const CONTENT_ID = 'hanlin-original-reading-exercise-v1';
// Original example prose, not an imported book, library item or host document.
export const PARAGRAPHS = [
  {id: 'opening', he: 'בבוקר פתחה נועה מחברת חדשה. היא בחרה שאלה אחת שרצתה להבין, וכתבה אותה בראש הדף.',
    en: 'In the morning, Noa opened a new notebook. She chose one question she wanted to understand and wrote it at the top of the page.'},
  {id: 'observe', he: 'ליד החלון היא קראה פסקה קצרה. במקום למהר לפסקה הבאה, היא עצרה וחיפשה את הרעיון המרכזי.',
    en: 'By the window, she read a short paragraph. Instead of rushing to the next one, she paused and looked for its main idea.'},
  {id: 'explain', he: 'נועה ניסתה להסביר את הרעיון במילים שלה. כאשר מילה לא הייתה ברורה, היא סימנה אותה וחזרה למשפט שסביבה.',
    en: 'Noa tried to explain the idea in her own words. When a word was unclear, she marked it and returned to the surrounding sentence.'},
  {id: 'connect', he: 'לאחר מכן היא קישרה בין מה שקראה לבין השאלה שבמחברת. היא הוסיפה דוגמה קצרה והבחינה במה שעוד צריך לברר.',
    en: 'Next, she connected the passage to the question in her notebook. She added a short example and noticed what she still needed to clarify.'},
  {id: 'return', he: 'לפני שסגרה את המחברת, נועה בחרה נקודה לחזרה ביום הבא. הלימוד הסתיים לעת עתה, אך השאלה נשארה פתוחה להמשך.',
    en: 'Before closing the notebook, Noa chose one point to revisit the next day. Her study ended for now, but the question remained open for further thought.'},
] as const;
export interface ReadingState {
  schemaVersion: 1;
  contentID: typeof CONTENT_ID;
  language: Language;
  paragraphIndex: number;
  readParagraphs: number[];
  bookmarkIndex: number | null;
  fontSize: number;
}
export function initialState(language: Language = 'he'): ReadingState {
  return {schemaVersion: 1, contentID: CONTENT_ID, language, paragraphIndex: 0,
    readParagraphs: [], bookmarkIndex: null, fontSize: 20};
}
function validIndex(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value < PARAGRAPHS.length;
}
export function validateState(value: unknown): ReadingState {
  const state = exactRecord(value,
    ['schemaVersion', 'contentID', 'language', 'paragraphIndex', 'readParagraphs', 'bookmarkIndex', 'fontSize']);
  if (state.schemaVersion !== 1 || state.contentID !== CONTENT_ID
    || !['he', 'en'].includes(state.language as string) || !validIndex(state.paragraphIndex)
    || (state.bookmarkIndex !== null && !validIndex(state.bookmarkIndex))
    || typeof state.fontSize !== 'number' || !Number.isInteger(state.fontSize)
    || state.fontSize < 16 || state.fontSize > 28 || state.fontSize % 2 !== 0
    || !Array.isArray(state.readParagraphs) || state.readParagraphs.length > PARAGRAPHS.length
    || state.readParagraphs.some((index, offset, all) => !validIndex(index) || (offset > 0 && index <= all[offset - 1]))) {
    throw new Error('Invalid reading state');
  }
  return {...state, readParagraphs: [...state.readParagraphs]} as ReadingState;
}
export function goTo(state: ReadingState, index: number): ReadingState {
  return validateState({...state, paragraphIndex: index});
}
export function toggleRead(state: ReadingState): ReadingState {
  validateState(state);
  const readParagraphs = state.readParagraphs.includes(state.paragraphIndex)
    ? state.readParagraphs.filter(index => index !== state.paragraphIndex)
    : [...state.readParagraphs, state.paragraphIndex].sort((a, b) => a - b);
  return {...state, readParagraphs};
}
export function toggleBookmark(state: ReadingState): ReadingState {
  return validateState({...state, bookmarkIndex: state.bookmarkIndex === state.paragraphIndex ? null : state.paragraphIndex});
}
export function readingProgress(state: ReadingState): number {
  validateState(state);
  return state.readParagraphs.length / PARAGRAPHS.length;
}
export function encodeState(state: ReadingState): Uint8Array { return encodeJSON(validateState(state)); }
export function decodeState(bytes: Uint8Array): ReadingState { return validateState(decodeJSON(bytes)); }
