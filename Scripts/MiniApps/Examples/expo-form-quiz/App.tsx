import React, {useEffect, useRef, useState} from 'react';
import {Button, Form, Host, Picker, ProgressView, Section, Text, TextField, useNativeState} from '@expo/ui/swift-ui';
import {accessibilityIdentifier, disabled, font, pickerStyle, tag} from '@expo/ui/swift-ui/modifiers';
import {QUESTIONS, completedAnswers, initialState, score, submit, withAnswer, withName, type QuizState as State} from './model';
import {loadState, saveState} from './storage';

const COPY = {
  "he": {
    "language": "שפה",
    "storage": "שמירה ונתונים",
    "loading": "טוען עבודה שמורה…",
    "saving": "שומר…",
    "new": "עדיין אין עבודה שמורה. אפשר להתחיל.",
    "loaded": "העבודה השמורה נטענה.",
    "changed": "יש שינויים שטרם נשמרו.",
    "saved": "נשמר בהצלחה.",
    "saveFailed": "השמירה לא אושרה. הנתונים שעל המסך נשארו; אפשר לנסות שוב.",
    "loadFailed": "לא ניתן לטעון את העבודה השמורה. היא לא הוחלפה. בדקו הרשאות ונסו שוב, או אפסו במפורש.",
    "saveHint": "שמירה מתבצעת רק בלחיצה על שמירה ובקבלת אישור. סגירה לפני כן עלולה לאבד את השינויים.",
    "save": "שמירה",
    "retryLoad": "ניסיון טעינה נוסף",
    "reset": "איפוס העבודה",
    "resetWarning": "האיפוס יחליף את העבודה השמורה של הדוגמה הזאת בלבד. להמשיך?",
    "confirmReset": "איפוס ושמירה של התחלה חדשה",
    "cancel": "ביטול",
    "title": "בודקים הבנה",
    "intro": "תרגיל מקורי קצר בהרגלי קריאה. מלאו שם ותשובה לכל שאלה; לאחר הבדיקה אפשר לשנות תשובות ולנסות שוב.",
    "learner": "לומדים",
    "name": "שם הלומד/ת",
    "questions": "שאלון",
    "choose": "בחירת תשובה",
    "submit": "בדיקת תשובות",
    "result": "תוצאה",
    "answered": "תשובות שנבחרו",
    "correct": "תשובות נכונות",
    "invalid": "יש למלא שם תקין ולבחור תשובה לכל שאלה. השם מוגבל ל־80 תווים.",
    "submitted": "התשובות נבדקו. אפשר לשמור את התוצאה.",
    "feedback": "החלפת תשובה או שם תפתח את השאלון לבדיקה מחדש."
  },
  "en": {
    "language": "Language",
    "storage": "Saved work",
    "loading": "Loading saved work…",
    "saving": "Saving…",
    "new": "No saved work yet. You can begin.",
    "loaded": "Saved work loaded.",
    "changed": "There are unsaved changes.",
    "saved": "Saved successfully.",
    "saveFailed": "Saving was not confirmed. Your onscreen work remains; you can retry.",
    "loadFailed": "Saved work could not be loaded. It was not replaced. Check access and retry, or explicitly reset it.",
    "saveHint": "Work is saved only when Save completes. Closing before confirmation can lose your changes.",
    "save": "Save",
    "retryLoad": "Retry loading",
    "reset": "Reset work",
    "resetWarning": "Reset will replace this example’s saved work only. Continue?",
    "confirmReset": "Reset and save a fresh start",
    "cancel": "Cancel",
    "title": "Study Check",
    "intro": "An original short reading-habits exercise. Enter a name and answer every question. After checking, you can change your answers and try again.",
    "learner": "Learner",
    "name": "Learner name",
    "questions": "Quiz",
    "choose": "Choose an answer",
    "submit": "Check answers",
    "result": "Result",
    "answered": "Answers chosen",
    "correct": "Correct answers",
    "invalid": "Enter a valid name and answer every question. The name is limited to 80 characters.",
    "submitted": "Answers checked. You can save the result.",
    "feedback": "Changing an answer or name reopens the quiz for another check."
  }
};
type Notice = 'new' | 'loaded' | 'changed' | 'saved' | 'saveFailed' | 'loadFailed' | 'invalid' | 'submitted';

export default function App() {
  const nameInput = useNativeState('');
  const [state, setState] = useState(initialState);
  const current = useRef(state);
  const [phase, setPhase] = useState<'loading' | 'ready' | 'blocked' | 'saving'>('loading');
  const [notice, setNotice] = useState<Notice>('new');
  const [diagnostic, setDiagnostic] = useState('');
  const [confirmReset, setConfirmReset] = useState(false);
  const mounted = useRef(false);
  const operation = useRef(0);
  const locked = useRef(false);
  const language = state.language;
  const words = COPY[language];
  const busy = phase === 'loading' || phase === 'saving';
  const editable = phase === 'ready' && !busy;

  function publish(next: State, message: Notice) {
    current.current = next;
    setState(next);
    setNotice(message);
  }
  function change(transform: (previous: State) => State) {
    if (locked.current || phase !== 'ready') return;
    try {
      const next = transform(current.current);
      publish(next, 'changed');
      setDiagnostic('');
      setConfirmReset(false);
    } catch {
      nameInput.set(current.current.learnerName);
      setNotice('invalid');
    }
  }
  function changeLanguage(value: string | null) {
    if (locked.current || (value !== 'he' && value !== 'en')) return;
    publish({...current.current, language: value}, phase === 'blocked' ? notice : 'changed');
  }
  async function reload() {
    if (locked.current) return;
    locked.current = true;
    const request = ++operation.current;
    setPhase('loading');
    setDiagnostic('');
    try {
      const restored = await loadState();
      if (!mounted.current || operation.current !== request) return;
      const next = restored ?? initialState(current.current.language);
      publish(next, restored === null ? 'new' : 'loaded');
      nameInput.set(next.learnerName);
      setPhase('ready');
    } catch (error) {
      if (!mounted.current || operation.current !== request) return;
      setPhase('blocked');
      setNotice('loadFailed');
      setDiagnostic(error instanceof Error ? error.message.slice(0, 240) : 'Storage operation failed');
    } finally {
      if (mounted.current && operation.current === request) locked.current = false;
    }
  }
  async function persist(reset: boolean) {
    if (locked.current || (!reset && phase !== 'ready')) return;
    const previousPhase = phase;
    const next = reset ? initialState(current.current.language) : current.current;
    locked.current = true;
    const request = ++operation.current;
    setPhase('saving');
    setDiagnostic('');
    try {
      await saveState(next);
      if (!mounted.current || operation.current !== request) return;
      publish(next, 'saved');
      nameInput.set(next.learnerName);
      setConfirmReset(false);
      setPhase('ready');
    } catch (error) {
      if (!mounted.current || operation.current !== request) return;
      setPhase(previousPhase === 'blocked' ? 'blocked' : 'ready');
      setNotice('saveFailed');
      setDiagnostic(error instanceof Error ? error.message.slice(0, 240) : 'Storage operation failed');
    } finally {
      if (mounted.current && operation.current === request) locked.current = false;
    }
  }
  useEffect(() => {
    mounted.current = true;
    void reload();
    return () => {
      mounted.current = false;
      operation.current += 1;
      locked.current = false;
    };
  }, []);

  const status = phase === 'loading' ? words.loading
    : phase === 'saving' ? words.saving : words[notice];

  function checkAnswers() {
    if (locked.current || phase !== 'ready') return;
    try {
      publish(submit(current.current), 'submitted');
      setDiagnostic('');
    } catch {
      setNotice('invalid');
    }
  }

  return (
    <Host style={{flex: 1}} layoutDirection={language === 'he' ? 'rightToLeft' : 'leftToRight'}>
      <Form modifiers={[accessibilityIdentifier('demo.formQuiz.root')]}>
        <Section title={words.title}>
          <Text>{words.intro}</Text>
          <Picker<string> label={words.language} selection={language} onSelectionChange={changeLanguage}
            modifiers={[disabled(busy), pickerStyle('segmented'), accessibilityIdentifier('demo.formQuiz.language')]}>
            <Text modifiers={[tag('he')]}>עברית</Text>
            <Text modifiers={[tag('en')]}>English</Text>
          </Picker>
        </Section>
        <Section title={words.learner}>
          <TextField text={nameInput} placeholder={words.name} maxLength={80}
            onTextChange={text => {
              if (text !== current.current.learnerName) change(previous => withName(previous, text));
            }}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.formQuiz.name')]} />
        </Section>
        <Section title={words.questions}>
          <ProgressView value={completedAnswers(state) / QUESTIONS.length}
            modifiers={[accessibilityIdentifier('demo.formQuiz.progress')]} />
          <Text>{words.answered + ': ' + completedAnswers(state) + ' / ' + QUESTIONS.length}</Text>
          {QUESTIONS.map(question => (
            <Picker<string> key={question.id} label={question[language]}
              selection={state.answers[question.id] ?? 'unanswered'}
              onSelectionChange={value => change(previous => withAnswer(previous, question.id, value === 'unanswered' ? null : value))}
              modifiers={[disabled(!editable), accessibilityIdentifier('demo.formQuiz.answer.' + question.id)]}>
              <Text modifiers={[tag('unanswered')]}>{words.choose}</Text>
              {question.options.map(option => <Text key={option.id} modifiers={[tag(option.id)]}>{option[language]}</Text>)}
            </Picker>
          ))}
          <Button label={words.submit} onPress={checkAnswers}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.formQuiz.submit')]} />
        </Section>
        {state.submitted ? <Section title={words.result}>
          <Text modifiers={[font({textStyle: 'headline'}), accessibilityIdentifier('demo.formQuiz.result')]}>
            {state.learnerName + ' — ' + words.correct + ': ' + score(state) + ' / ' + QUESTIONS.length}
          </Text>
          <Text>{words.feedback}</Text>
        </Section> : null}
        <Section title={words.storage}>
          <Text modifiers={[accessibilityIdentifier('demo.formQuiz.status')]}>{status}</Text>
          {diagnostic ? <Text modifiers={[accessibilityIdentifier('demo.formQuiz.diagnostic')]}>{diagnostic}</Text> : null}
          <Text>{words.saveHint}</Text>
          <Button label={words.save} onPress={() => { void persist(false); }}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.formQuiz.save')]} />
          {phase === 'blocked' ? <Button label={words.retryLoad} onPress={() => { void reload(); }}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.formQuiz.retryLoad')]} /> : null}
          <Button role="destructive" label={words.reset} onPress={() => setConfirmReset(true)}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.formQuiz.reset')]} />
          {confirmReset ? <>
            <Text>{words.resetWarning}</Text>
            <Button role="destructive" label={words.confirmReset} onPress={() => { void persist(true); }}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.formQuiz.confirmReset')]} />
            <Button role="cancel" label={words.cancel} onPress={() => setConfirmReset(false)}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.formQuiz.cancelReset')]} />
          </> : null}
        </Section>
      </Form>
    </Host>
  );
}
