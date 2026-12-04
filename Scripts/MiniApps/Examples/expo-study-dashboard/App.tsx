import React, {useEffect, useRef, useState} from 'react';
import {Button, Chart, Form, Host, Picker, ProgressView, Section, Stepper, Text} from '@expo/ui/swift-ui';
import {accessibilityIdentifier, disabled, frame, pickerStyle, tag} from '@expo/ui/swift-ui/modifiers';
import {DAY_LABELS, chartData, initialState, setDayMinutes, summary, validateState, type DashboardState as State} from './model';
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
    "title": "לוח לימוד",
    "intro": "הזינו ידנית דקות לימוד לשבעה ימים. אלה נתוני הדוגמה שלכם, ללא מעקב אוטומטי או חיבור לחשבון.",
    "input": "הזנת נתונים",
    "day": "יום",
    "minutes": "דקות לימוד",
    "goal": "יעד יומי בדקות",
    "chart": "תרשים",
    "chartType": "סוג תרשים",
    "bar": "עמודות",
    "line": "קו",
    "empty": "עדיין לא הוזנו דקות. התרשים מתבסס רק על הערכים שלכם.",
    "summary": "סיכום",
    "total": "סך דקות",
    "average": "ממוצע יומי מעוגל",
    "active": "ימים עם לימוד",
    "goalDays": "ימים שהגיעו ליעד",
    "weeklyGoal": "יעד שבועי בדקות",
    "values": "הערכים בתרשים",
    "invalid": "הזינו דקות במדרגות של 5, בין 0 ל־240; היעד היומי בין 5 ל־240."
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
    "title": "Study Dashboard",
    "intro": "Enter study minutes for seven days by hand. These are your example values; there is no automatic tracking or account connection.",
    "input": "Enter values",
    "day": "Day",
    "minutes": "Study minutes",
    "goal": "Daily goal in minutes",
    "chart": "Chart",
    "chartType": "Chart type",
    "bar": "Bars",
    "line": "Line",
    "empty": "No minutes entered yet. The chart uses only your values.",
    "summary": "Summary",
    "total": "Total minutes",
    "average": "Rounded daily average",
    "active": "Days with study",
    "goalDays": "Days reaching the goal",
    "weeklyGoal": "Weekly goal in minutes",
    "values": "Chart values",
    "invalid": "Use 5-minute steps from 0 to 240; the daily goal is from 5 to 240."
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


  const totals = summary(state);
  const values = chartData(state);

  return (
    <Host style={{flex: 1}} layoutDirection={language === 'he' ? 'rightToLeft' : 'leftToRight'}>
      <Form modifiers={[accessibilityIdentifier('demo.studyDashboard.root')]}>
        <Section title={words.title}>
          <Text>{words.intro}</Text>
          <Picker<string> label={words.language} selection={language} onSelectionChange={changeLanguage}
            modifiers={[disabled(busy), pickerStyle('segmented'), accessibilityIdentifier('demo.studyDashboard.language')]}>
            <Text modifiers={[tag('he')]}>עברית</Text><Text modifiers={[tag('en')]}>English</Text>
          </Picker>
        </Section>
        <Section title={words.input}>
          <Picker<number> label={words.day} selection={state.selectedDay}
            onSelectionChange={day => change(previous => validateState({...previous, selectedDay: day}))}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.studyDashboard.day')]}>
            {DAY_LABELS[language].map((day, index) => <Text key={index} modifiers={[tag(index)]}>{day}</Text>)}
          </Picker>
          <Stepper label={words.minutes + ': ' + state.minutes[state.selectedDay]}
            min={0} max={240} step={5} value={state.minutes[state.selectedDay]}
            onValueChange={minutes => change(previous => setDayMinutes(previous, previous.selectedDay, minutes))}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.studyDashboard.minutes')]} />
          <Stepper label={words.goal + ': ' + state.dailyGoal} min={5} max={240} step={5} value={state.dailyGoal}
            onValueChange={dailyGoal => change(previous => validateState({...previous, dailyGoal}))}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.studyDashboard.goal')]} />
        </Section>
        <Section title={words.chart}>
          <Picker<string> label={words.chartType} selection={state.chartType}
            onSelectionChange={chartType => change(previous => validateState({...previous, chartType}))}
            modifiers={[disabled(!editable), pickerStyle('segmented'), accessibilityIdentifier('demo.studyDashboard.chartType')]}>
            <Text modifiers={[tag('bar')]}>{words.bar}</Text><Text modifiers={[tag('line')]}>{words.line}</Text>
          </Picker>
          {totals.total === 0 ? <Text>{words.empty}</Text> : null}
          <Chart data={values} type={state.chartType} showGrid={true} showLegend={false} animate={false}
            modifiers={[frame({height: 240}), accessibilityIdentifier('demo.studyDashboard.chart')]} />
        </Section>
        <Section title={words.summary}>
          <Text modifiers={[accessibilityIdentifier('demo.studyDashboard.total')]}>{words.total + ': ' + totals.total}</Text>
          <Text>{words.average + ': ' + totals.average}</Text>
          <Text>{words.active + ': ' + totals.activeDays + ' / 7'}</Text>
          <Text modifiers={[accessibilityIdentifier('demo.studyDashboard.goalDays')]}>{words.goalDays + ': ' + totals.goalDays + ' / 7'}</Text>
          <Text>{words.weeklyGoal + ': ' + totals.weeklyGoal}</Text>
          <ProgressView value={totals.goalProgress} modifiers={[accessibilityIdentifier('demo.studyDashboard.progress')]} />
        </Section>
        <Section title={words.values}>
          {values.map((point, index) => <Text key={index}
            modifiers={[accessibilityIdentifier('demo.studyDashboard.value.' + index)]}>{point.x + ': ' + point.y}</Text>)}
        </Section>
        <Section title={words.storage}>
          <Text modifiers={[accessibilityIdentifier('demo.studyDashboard.status')]}>{status}</Text>
          {diagnostic ? <Text modifiers={[accessibilityIdentifier('demo.studyDashboard.diagnostic')]}>{diagnostic}</Text> : null}
          <Text>{words.saveHint}</Text>
          <Button label={words.save} onPress={() => { void persist(false); }}
            modifiers={[disabled(!editable), accessibilityIdentifier('demo.studyDashboard.save')]} />
          {phase === 'blocked' ? <Button label={words.retryLoad} onPress={() => { void reload(); }}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.studyDashboard.retryLoad')]} /> : null}
          <Button role="destructive" label={words.reset} onPress={() => setConfirmReset(true)}
            modifiers={[disabled(busy), accessibilityIdentifier('demo.studyDashboard.reset')]} />
          {confirmReset ? <>
            <Text>{words.resetWarning}</Text>
            <Button role="destructive" label={words.confirmReset} onPress={() => { void persist(true); }}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.studyDashboard.confirmReset')]} />
            <Button role="cancel" label={words.cancel} onPress={() => setConfirmReset(false)}
              modifiers={[disabled(busy), accessibilityIdentifier('demo.studyDashboard.cancelReset')]} />
          </> : null}
        </Section>

      </Form>
    </Host>
  );
}
