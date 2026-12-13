import React, {useEffect, useRef, useState} from 'react';
import {Button, Form, Grid, Host, Picker, Section, Text} from '@expo/ui/swift-ui';
import {accessibilityIdentifier, accessibilityLabel, buttonStyle, disabled, pickerStyle, tag} from '@expo/ui/swift-ui/modifiers';
import {MAX_MOVES, PUZZLES, boardFor, initialState, isSolved, play, undo, type GameState as State} from './model';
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
    "title": "אורות",
    "intro": "כבו את כל תשעת האורות. לחיצה משנה את התא ואת שכניו הישירים, ללא גלישה לשורה הבאה. אפשר לבטל מהלך.",
    "game": "לוח המשחק",
    "puzzle": "חידה",
    "on": "דלוק",
    "off": "כבוי",
    "light": "אור",
    "moves": "מהלכים",
    "remaining": "אורות שנותרו",
    "won": "כל האורות כבו — פתרתם את החידה!",
    "undo": "ביטול המהלך האחרון",
    "limit": "הגעתם ל־200 מהלכים. אפשר לבטל מהלך או לאפס במפורש.",
    "newPuzzle": "להתחיל את החידה שנבחרה? ההתקדמות שעל המסך תוחלף; הנתונים השמורים ישתנו רק לאחר שמירה.",
    "confirmPuzzle": "התחלת החידה",
    "invalid": "המהלך אינו זמין. המצב לא השתנה."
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
    "title": "Lights",
    "intro": "Turn all nine lights off. A press toggles its cell and immediate neighbors without wrapping to another row. You can undo a move.",
    "game": "Puzzle board",
    "puzzle": "Puzzle",
    "on": "On",
    "off": "Off",
    "light": "Light",
    "moves": "Moves",
    "remaining": "Lights remaining",
    "won": "All lights are off — you solved the puzzle!",
    "undo": "Undo last move",
    "limit": "You reached 200 moves. Undo a move or explicitly reset.",
    "newPuzzle": "Start the selected puzzle? This replaces onscreen progress; saved data changes only after Save.",
    "confirmPuzzle": "Start puzzle",
    "invalid": "That move is unavailable. The board was not changed."
  }
};
type Notice = 'new' | 'loaded' | 'changed' | 'saved' | 'saveFailed' | 'loadFailed' | 'invalid';

export default function App() {
  const [pendingPuzzle, setPendingPuzzle] = useState<number | null>(null);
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
    setPendingPuzzle(null);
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


  const cells = boardFor(state);
  const solved = isSolved(state);
  const atLimit = state.presses.length >= MAX_MOVES;
  function selectPuzzle(value: number | null) {
    if (locked.current || phase !== 'ready' || value === null || !Number.isInteger(value)
      || value < 0 || value >= PUZZLES.length) return;
    setPendingPuzzle(value === current.current.puzzle ? null : value);
  }
  function startSelectedPuzzle() {
    const selected = pendingPuzzle;
    if (selected !== null) change(previous => initialState(previous.language, selected));
  }

  return (
    <Host style={{flex: 1}} layoutDirection={language === 'he' ? 'rightToLeft' : 'leftToRight'}>
      <Form modifiers={[accessibilityIdentifier('demo.lightsGame.root')]}>
        <Section title={words.title}>
          <Text>{words.intro}</Text>
          <Picker<string> label={words.language} selection={language} onSelectionChange={changeLanguage}
            modifiers={[disabled(busy), pickerStyle('segmented'), accessibilityIdentifier('demo.lightsGame.language')]}>
            <Text modifiers={[tag('he')]}>עברית</Text><Text modifiers={[tag('en')]}>English</Text>
          </Picker>
          <Picker<number> label={words.puzzle} selection={pendingPuzzle ?? state.puzzle} onSelectionChange={selectPuzzle}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.lightsGame.puzzle')]}>
            {PUZZLES.map((puzzle, index) => <Text key={index} modifiers={[tag(index)]}>{puzzle[language]}</Text>)}
          </Picker>
          {pendingPuzzle !== null ? <>
            <Text>{words.newPuzzle}</Text>
            <Button label={words.confirmPuzzle} onPress={startSelectedPuzzle}
              modifiers={[disabled(!editable), accessibilityIdentifier('demo.lightsGame.confirmPuzzle')]} />
            <Button role="cancel" label={words.cancel} onPress={() => setPendingPuzzle(null)}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.lightsGame.cancelPuzzle')]} />
          </> : null}
        </Section>
        <Section title={words.game}>
          <Grid horizontalSpacing={12} verticalSpacing={12}>
            {[0, 1, 2].map(row => <Grid.Row key={row}>
              {[0, 1, 2].map(column => {
                const index = row * 3 + column;
                const label = String(index + 1) + ' ' + (cells[index] ? words.on : words.off);
                return <Button key={index} label={label} onPress={() => change(previous => play(previous, index))}
                  modifiers={[buttonStyle(cells[index] ? 'borderedProminent' : 'bordered'),
                    disabled(!editable || solved || atLimit || pendingPuzzle !== null),
                    accessibilityLabel(words.light + ' ' + label), accessibilityIdentifier('demo.lightsGame.cell.' + index)]} />;
              })}
            </Grid.Row>)}
          </Grid>
          <Text modifiers={[accessibilityIdentifier('demo.lightsGame.moves')]}>{words.moves + ': ' + state.presses.length}</Text>
          <Text modifiers={[accessibilityIdentifier('demo.lightsGame.remaining')]}>{words.remaining + ': ' + cells.filter(Boolean).length}</Text>
          {solved ? <Text modifiers={[accessibilityIdentifier('demo.lightsGame.solved')]}>{words.won}</Text> : null}
          {atLimit ? <Text>{words.limit}</Text> : null}
          <Button label={words.undo} onPress={() => change(undo)}
            modifiers={[disabled(!editable || state.presses.length === 0 || pendingPuzzle !== null),
              accessibilityIdentifier('demo.lightsGame.undo')]} />
        </Section>
        <Section title={words.storage}>
          <Text modifiers={[accessibilityIdentifier('demo.lightsGame.status')]}>{status}</Text>
          {diagnostic ? <Text modifiers={[accessibilityIdentifier('demo.lightsGame.diagnostic')]}>{diagnostic}</Text> : null}
          <Text>{words.saveHint}</Text>
          <Button label={words.save} onPress={() => { void persist(false); }}
            modifiers={[disabled(!editable || pendingPuzzle !== null), accessibilityIdentifier('demo.lightsGame.save')]} />
          {phase === 'blocked' ? <Button label={words.retryLoad} onPress={() => { void reload(); }}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.lightsGame.retryLoad')]} /> : null}
          <Button role="destructive" label={words.reset} onPress={() => setConfirmReset(true)}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.lightsGame.reset')]} />
          {confirmReset ? <>
            <Text>{words.resetWarning}</Text>
            <Button role="destructive" label={words.confirmReset} onPress={() => { void persist(true); }}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.lightsGame.confirmReset')]} />
            <Button role="cancel" label={words.cancel} onPress={() => setConfirmReset(false)}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.lightsGame.cancelReset')]} />
          </> : null}
        </Section>

      </Form>
    </Host>
  );
}
