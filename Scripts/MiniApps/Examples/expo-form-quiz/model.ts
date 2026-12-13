import {decodeJSON, encodeJSON, exactRecord} from './json-state';

export type Language = 'he' | 'en';
export const QUESTIONS = [
  {id: 'focus', correct: 'main-idea',
    he: 'מה כדאי לזהות לאחר קריאת פסקה?', en: 'What should you identify after reading a paragraph?',
    options: [
      {id: 'main-idea', he: 'את הרעיון המרכזי', en: 'The main idea'},
      {id: 'letter-count', he: 'רק את מספר האותיות', en: 'Only the letter count'},
      {id: 'page-color', he: 'רק את צבע הדף', en: 'Only the page color'},
    ]},
  {id: 'check', correct: 'explain',
    he: 'כיצד אפשר לבדוק שהבנו?', en: 'How can you check your understanding?',
    options: [
      {id: 'skip', he: 'לדלג על שאלות', en: 'Skip questions'},
      {id: 'explain', he: 'להסביר במילים שלנו', en: 'Explain in your own words'},
      {id: 'guess', he: 'לנחש בלי לקרוא', en: 'Guess without reading'},
    ]},
  {id: 'save', correct: 'save-action',
    he: 'איזו פעולה בדוגמה שומרת את העבודה לפתיחה הבאה?', en: 'Which action saves this example for the next opening?',
    options: [
      {id: 'close', he: 'סגירה בלבד', en: 'Closing alone'},
      {id: 'language', he: 'החלפת שפה בלבד', en: 'Changing language alone'},
      {id: 'save-action', he: 'לחיצה על שמירה וקבלת אישור', en: 'Save and wait for confirmation'},
    ]},
] as const;
export type QuestionID = typeof QUESTIONS[number]['id'];
export interface QuizState {
  schemaVersion: 1;
  language: Language;
  learnerName: string;
  answers: Record<QuestionID, string | null>;
  submitted: boolean;
}

export function initialState(language: Language = 'he'): QuizState {
  return {schemaVersion: 1, language, learnerName: '',
    answers: {focus: null, check: null, save: null}, submitted: false};
}
export function validateState(value: unknown): QuizState {
  const record = exactRecord(value, ['schemaVersion', 'language', 'learnerName', 'answers', 'submitted']);
  if (record.schemaVersion !== 1 || !['he', 'en'].includes(record.language as string)
    || typeof record.learnerName !== 'string' || record.learnerName.length > 80
    || /[\u0000-\u001f\u007f]/.test(record.learnerName) || typeof record.submitted !== 'boolean') {
    throw new Error('Invalid quiz state');
  }
  const answers = exactRecord(record.answers, QUESTIONS.map(question => question.id));
  for (const question of QUESTIONS) {
    const answer = answers[question.id];
    if (answer !== null && !question.options.some(option => option.id === answer)) {
      throw new Error('Unknown quiz answer');
    }
  }
  const state = {schemaVersion: 1, language: record.language, learnerName: record.learnerName,
    answers: {...answers}, submitted: record.submitted} as QuizState;
  if (state.submitted && !canSubmit(state)) throw new Error('Incomplete submitted quiz');
  return state;
}
export function canSubmit(state: QuizState): boolean {
  return state.learnerName.trim().length > 0 && QUESTIONS.every(question => state.answers[question.id] !== null);
}
export function completedAnswers(state: QuizState): number {
  return QUESTIONS.filter(question => state.answers[question.id] !== null).length;
}
export function score(state: QuizState): number {
  validateState(state);
  if (!canSubmit(state)) throw new Error('Complete the name and all answers');
  return QUESTIONS.filter(question => state.answers[question.id] === question.correct).length;
}
export function withName(state: QuizState, learnerName: string): QuizState {
  return validateState({...state, learnerName, submitted: false});
}
export function withAnswer(state: QuizState, id: QuestionID, answer: string | null): QuizState {
  if (!QUESTIONS.some(question => question.id === id)) throw new Error('Unknown question');
  return validateState({...state, answers: {...state.answers, [id]: answer}, submitted: false});
}
export function submit(state: QuizState): QuizState {
  if (!canSubmit(state)) throw new Error('Complete the name and all answers');
  return validateState({...state, submitted: true});
}
export function encodeState(state: QuizState): Uint8Array { return encodeJSON(validateState(state)); }
export function decodeState(bytes: Uint8Array): QuizState { return validateState(decodeJSON(bytes)); }
