import React, {useEffect, useRef, useState} from 'react';
import {Button, Form, Host, Picker, ProgressView, Section, Stepper, Text} from '@expo/ui/swift-ui';
import {accessibilityIdentifier, disabled, font, multilineTextAlignment, pickerStyle, tag} from '@expo/ui/swift-ui/modifiers';
import {PARAGRAPHS, goTo, initialState, readingProgress, toggleBookmark, toggleRead, validateState, type ReadingState as State} from './model';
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
    "title": "צעדי קריאה",
    "intro": "תרגיל קריאה מקורי בן חמש פסקאות. התוכן נכתב לדוגמה הזאת ואינו ספר או מסמך שיובא ממארח אחר.",
    "reading": "קריאה",
    "paragraph": "פסקה",
    "progress": "התקדמות",
    "marked": "פסקאות שסומנו כנקראו",
    "markRead": "סימון הפסקה כנקראה",
    "unmarkRead": "ביטול סימון הפסקה",
    "previous": "הפסקה הקודמת",
    "next": "הפסקה הבאה",
    "bookmark": "שמירת סימנייה כאן",
    "removeBookmark": "הסרת הסימנייה כאן",
    "returnBookmark": "חזרה לסימנייה",
    "bookmarkAt": "הסימנייה נמצאת בפסקה",
    "noBookmark": "עדיין אין סימנייה.",
    "font": "גודל הטקסט",
    "invalid": "הערך אינו תקין. התקדמות הקריאה לא שונתה."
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
    "title": "Reading Steps",
    "intro": "An original five-paragraph reading exercise. This text was written for this example; it is not a book or document imported from another host.",
    "reading": "Reading",
    "paragraph": "Paragraph",
    "progress": "Progress",
    "marked": "Paragraphs marked as read",
    "markRead": "Mark paragraph as read",
    "unmarkRead": "Unmark paragraph",
    "previous": "Previous paragraph",
    "next": "Next paragraph",
    "bookmark": "Bookmark this paragraph",
    "removeBookmark": "Remove this bookmark",
    "returnBookmark": "Return to bookmark",
    "bookmarkAt": "Bookmark at paragraph",
    "noBookmark": "No bookmark yet.",
    "font": "Text size",
    "invalid": "That value is invalid. Reading progress was not changed."
  }
};
type Notice = 'new' | 'loaded' | 'changed' | 'saved' | 'saveFailed' | 'loadFailed' | 'invalid';

export default function App() {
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

  const paragraph = PARAGRAPHS[state.paragraphIndex];
  const marked = state.readParagraphs.includes(state.paragraphIndex);

  return (
    <Host style={{flex: 1}} layoutDirection={language === 'he' ? 'rightToLeft' : 'leftToRight'}>
      <Form modifiers={[accessibilityIdentifier('demo.readingStudy.root')]}>
        <Section title={words.title}>
          <Text>{words.intro}</Text>
          <Picker<string> label={words.language} selection={language} onSelectionChange={changeLanguage}
            modifiers={[disabled(busy), pickerStyle('segmented'), accessibilityIdentifier('demo.readingStudy.language')]}>
            <Text modifiers={[tag('he')]}>עברית</Text>
            <Text modifiers={[tag('en')]}>English</Text>
          </Picker>
        </Section>
        <Section title={words.reading}>
          <Text modifiers={[accessibilityIdentifier('demo.readingStudy.position')]}>
            {words.paragraph + ' ' + (state.paragraphIndex + 1) + ' / ' + PARAGRAPHS.length}
          </Text>
          <Text modifiers={[font({size: state.fontSize}), multilineTextAlignment('leading'),
            accessibilityIdentifier('demo.readingStudy.paragraph.' + paragraph.id)]}>{paragraph[language]}</Text>
          <Stepper label={words.font + ': ' + state.fontSize} min={16} max={28} step={2} value={state.fontSize}
            onValueChange={value => change(previous => validateState({...previous, fontSize: value}))}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.readingStudy.fontSize')]} />
          <Button label={words.previous} onPress={() => change(previous => goTo(previous, previous.paragraphIndex - 1))}
            modifiers={[disabled(!editable || state.paragraphIndex === 0), accessibilityIdentifier('demo.readingStudy.previous')]} />
          <Button label={words.next} onPress={() => change(previous => goTo(previous, previous.paragraphIndex + 1))}
            modifiers={[disabled(!editable || state.paragraphIndex === PARAGRAPHS.length - 1), accessibilityIdentifier('demo.readingStudy.next')]} />
        </Section>
        <Section title={words.progress}>
          <ProgressView value={readingProgress(state)} modifiers={[accessibilityIdentifier('demo.readingStudy.progress')]} />
          <Text modifiers={[accessibilityIdentifier('demo.readingStudy.readCount')]}>
            {words.marked + ': ' + state.readParagraphs.length + ' / ' + PARAGRAPHS.length}
          </Text>
          <Button label={marked ? words.unmarkRead : words.markRead} onPress={() => change(toggleRead)}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.readingStudy.toggleRead')]} />
          <Button label={state.bookmarkIndex === state.paragraphIndex ? words.removeBookmark : words.bookmark}
            onPress={() => change(toggleBookmark)}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.readingStudy.toggleBookmark')]} />
          <Text modifiers={[accessibilityIdentifier('demo.readingStudy.bookmarkPosition')]}>
            {state.bookmarkIndex === null ? words.noBookmark : words.bookmarkAt + ' ' + (state.bookmarkIndex + 1)}
          </Text>
          <Button label={words.returnBookmark}
            onPress={() => change(previous => previous.bookmarkIndex === null ? previous : goTo(previous, previous.bookmarkIndex))}
            modifiers={[disabled(!editable || state.bookmarkIndex === null), accessibilityIdentifier('demo.readingStudy.returnBookmark')]} />
        </Section>
        <Section title={words.storage}>
          <Text modifiers={[accessibilityIdentifier('demo.readingStudy.status')]}>{status}</Text>
          {diagnostic ? <Text modifiers={[accessibilityIdentifier('demo.readingStudy.diagnostic')]}>{diagnostic}</Text> : null}
          <Text>{words.saveHint}</Text>
          <Button label={words.save} onPress={() => { void persist(false); }}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.readingStudy.save')]} />
          {phase === 'blocked' ? <Button label={words.retryLoad} onPress={() => { void reload(); }}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.readingStudy.retryLoad')]} /> : null}
          <Button role="destructive" label={words.reset} onPress={() => setConfirmReset(true)}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.readingStudy.reset')]} />
          {confirmReset ? <>
            <Text>{words.resetWarning}</Text>
            <Button role="destructive" label={words.confirmReset} onPress={() => { void persist(true); }}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.readingStudy.confirmReset')]} />
            <Button role="cancel" label={words.cancel} onPress={() => setConfirmReset(false)}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.readingStudy.cancelReset')]} />
          </> : null}
        </Section>
      </Form>
    </Host>
  );
}
