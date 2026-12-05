import {Application, Button, Color, GridLayout, Image, ImageSource, Label, Page, ScrollView, StackLayout, Trace} from '@nativescript/core';
import {createHostServices} from '@hanlin/host-services';
import {checkNativeDrawing, drawImageInRect, drawingSource} from './drawing';
import {edit, geometry, initialState, remember, statesEqual, undo, withLanguage, type EditAction, type ImageEditState} from './model';
import {loadState, PNG_FILE, savePNG, saveState} from './storage';

type Phase = 'loading' | 'ready' | 'saving' | 'exporting' | 'blocked';
type ButtonKey = 'language' | 'rotate' | 'zoomOut' | 'zoomIn' | 'left' | 'right' | 'up' | 'down'
  | 'undo' | 'compare' | 'save' | 'png' | 'retry' | 'reset' | 'confirmReset' | 'cancelReset';

function createPage(): Page {
  const page = new Page();
  page.actionBarHidden = true;
  const scroll = new ScrollView();
  const content = new StackLayout();
  content.padding = 20;
  content.automationText = 'demo.imageEditor.root';
  scroll.content = content;
  page.content = scroll;

  function label(id: string, size = 17): Label {
    const view = new Label();
    view.fontSize = size;
    view.textWrap = true;
    view.marginBottom = 10;
    view.automationText = id;
    content.addChild(view);
    return view;
  }
  const heading = label('demo.imageEditor.title', 25);
  const explanation = label('demo.imageEditor.description');
  const source = drawingSource();
  const receipt = checkNativeDrawing(source);
  Trace.addCategories('MiniApps.Drawing');
  Trace.enable();
  Trace.write(JSON.stringify({scenario: 'miniapps-native-drawing', ...receipt}), 'MiniApps.Drawing', Trace.messageType.info);

  const image = new Image();
  image.width = 256;
  image.height = 256;
  image.stretch = 'aspectFit';
  image.backgroundColor = new Color('#F2F2F7');
  image.automationText = 'miniapps-drawing-image';
  content.addChild(image);
  const viewMode = label('demo.imageEditor.viewMode');
  const transform = label('demo.imageEditor.transform');
  const status = label('demo.imageEditor.status');
  const diagnostic = label('demo.imageEditor.diagnostic', 13);
  const resetNotice = label('demo.imageEditor.resetNotice');

  // Each Page captures its own original provider and in-memory editing session.
  const files = createHostServices().files;
  let state = initialState();
  let saved: ImageEditState | null = null;
  let history: ImageEditState[] = [];
  let phase: Phase = 'loading';
  let inFlight = false;
  let operation = 0;
  let mounted = false;
  let started = false;
  let compareBefore = false;
  let confirmsReset = false;
  let message = '';
  let detail = '';
  let renderFailure = '';
  const buttons = {} as Record<ButtonKey, Button>;
  const rows: Button[][] = [];

  const canEdit = () => phase === 'ready' && !inFlight && !confirmsReset && !renderFailure;
  const problem = (error: unknown) => (error instanceof Error ? error.message : String(error)).slice(0, 500);
  function editedImage(value: ImageEditState): ImageSource {
    const output = geometry(value);
    return new ImageSource(drawImageInRect(source, output.canvas, output.rectangle, output.rotationDegrees));
  }
  function change(action: EditAction): void {
    if (!canEdit()) return;
    const next = edit(state, action);
    if (statesEqual(state, next)) return;
    history = remember(history, state);
    state = next;
    compareBefore = false;
    message = 'edited';
    detail = '';
    render();
  }
  function row(actions: readonly [ButtonKey, () => void][]): void {
    const group = new GridLayout();
    group.columns = actions.map(() => '*').join(',');
    group.marginTop = 6;
    const members: Button[] = [];
    actions.forEach(([key, action], column) => {
      const button = new Button();
      button.textWrap = true;
      button.minHeight = 44;
      button.margin = 3;
      button.automationText = key === 'rotate' ? 'miniapps-drawing-rotate' : 'demo.imageEditor.' + key;
      button.on(Button.tapEvent, action);
      GridLayout.setColumn(button, column);
      buttons[key] = button;
      members.push(button);
      group.addChild(button);
    });
    rows.push(members);
    content.addChild(group);
  }

  row([['language', () => {
    if (inFlight) return;
    state = withLanguage(state, state.language === 'he' ? 'en' : 'he');
    if (phase === 'ready') { message = 'edited'; detail = ''; }
    render();
  }], ['rotate', () => change('rotate')]]);
  row([['zoomOut', () => change('zoomOut')], ['zoomIn', () => change('zoomIn')]]);
  row([['left', () => change('left')], ['right', () => change('right')]]);
  row([['up', () => change('up')], ['down', () => change('down')]]);
  row([['undo', () => {
    if (!canEdit()) return;
    const restored = undo(state, history);
    state = restored.state;
    history = restored.history;
    compareBefore = false;
    message = 'edited';
    detail = '';
    render();
  }], ['compare', () => {
    if (!canEdit()) return;
    compareBefore = !compareBefore;
    render();
  }]]);
  row([['save', () => { void persist(false); }], ['png', () => { void exportPNG(); }]]);
  row([['retry', () => {
    if (inFlight) return;
    if (phase === 'blocked') void read();
    else if (renderFailure) render();
  }], ['reset', () => {
    if (inFlight) return;
    confirmsReset = true;
    render();
  }]]);
  row([['confirmReset', () => { void persist(true); }], ['cancelReset', () => {
    if (inFlight) return;
    confirmsReset = false;
    render();
  }]]);

  function render(): void {
    // Pending original callbacks may update this Page's local state while hidden.
    // Native views are touched only after this same Page has loaded again.
    if (!mounted) return;
    const he = state.language === 'he';
    const direction = he ? UISemanticContentAttribute.ForceRightToLeft : UISemanticContentAttribute.ForceLeftToRight;
    const controller = page.ios as UIViewController | undefined;
    if (controller?.view) controller.view.semanticContentAttribute = direction;
    for (const line of [heading, explanation, viewMode, transform, status, diagnostic, resetNotice]) {
      line.textAlignment = he ? 'right' : 'left';
    }
    for (const members of rows) members.forEach((button, index) =>
      GridLayout.setColumn(button, he ? members.length - index - 1 : index));
    heading.text = he ? 'עורך תמונה' : 'Image editor';
    explanation.text = he
      ? 'ערכו את התמונה האדומה והכחולה המובנית. הפלט שומר על רקע שקוף בגודל 128 × 128 פיקסלים.'
      : 'Edit the built-in red and blue image. Output keeps a transparent 128 × 128 pixel canvas.';
    viewMode.text = compareBefore ? (he ? 'לפני העריכה' : 'Before editing') : (he ? 'אחרי העריכה' : 'After editing');
    transform.text = (he ? 'סיבוב / קנה מידה / מיקום: ' : 'Rotation / scale / position: ')
      + '\u2066' + state.rotation + '° · ' + state.scalePercent + '% · (' + state.offsetX + ', ' + state.offsetY + ')\u2069';
    renderFailure = '';
    try { image.src = editedImage(compareBefore ? initialState(state.language) : state); }
    catch (error: unknown) { renderFailure = problem(error); }
    if (renderFailure) viewMode.text = he ? 'לא ניתן להציג את התמונה.' : 'The image could not be displayed.';

    const labels: Record<ButtonKey, string> = he ? {
      language: 'English', rotate: 'סיבוב תמונה', zoomOut: 'הקטנה −', zoomIn: 'הגדלה +',
      left: 'שמאלה ←', right: 'ימינה →', up: 'למעלה ↑', down: 'למטה ↓', undo: 'ביטול עריכה',
      compare: compareBefore ? 'הצגת העריכה' : 'הצגת המקור', save: 'שמירת מצב', png: 'שמירת PNG ערוך',
      retry: phase === 'blocked' ? 'ניסיון טעינה חוזר' : 'ניסיון תצוגה חוזר', reset: 'איפוס', confirmReset: 'אישור איפוס ושמירה', cancelReset: 'ביטול',
    } : {
      language: 'עברית', rotate: 'Rotate image', zoomOut: 'Zoom out −', zoomIn: 'Zoom in +',
      left: 'Left ←', right: 'Right →', up: 'Up ↑', down: 'Down ↓', undo: 'Undo edit',
      compare: compareBefore ? 'Show edit' : 'Show original', save: 'Save state', png: 'Save edited PNG',
      retry: phase === 'blocked' ? 'Retry loading' : 'Retry display', reset: 'Reset', confirmReset: 'Confirm reset and save', cancelReset: 'Cancel',
    };
    for (const key of Object.keys(buttons) as ButtonKey[]) buttons[key].text = labels[key];
    for (const key of ['rotate', 'compare', 'png'] as const) buttons[key].isEnabled = canEdit();
    for (const action of ['zoomOut', 'zoomIn', 'left', 'right', 'up', 'down'] as const) {
      buttons[action].isEnabled = canEdit() && !statesEqual(state, edit(state, action));
    }
    buttons.undo.isEnabled = canEdit() && history.length > 0;
    buttons.save.isEnabled = canEdit() && !statesEqual(state, saved);
    buttons.language.isEnabled = !inFlight;
    buttons.reset.isEnabled = !inFlight && (phase === 'ready' || phase === 'blocked');
    buttons.retry.isEnabled = !inFlight && (phase === 'blocked' || !!renderFailure) && !confirmsReset;
    buttons.retry.visibility = phase === 'blocked' || renderFailure ? 'visible' : 'collapse';
    buttons.confirmReset.visibility = buttons.cancelReset.visibility = confirmsReset ? 'visible' : 'collapse';
    buttons.confirmReset.isEnabled = buttons.cancelReset.isEnabled = !inFlight;
    resetNotice.visibility = confirmsReset ? 'visible' : 'collapse';
    resetNotice.text = he
      ? 'לאפס את העריכות ולהחליף את המצב השמור? הפעולה תושלם רק לאחר שהשמירה תאושר.'
      : 'Reset edits and replace the saved state? Reset completes only after the write is acknowledged.';
    const messages: Record<string, string> = he ? {
      edited: 'יש שינויים שלא נשמרו.', saved: 'המצב נשמר.', loaded: 'המצב השמור נטען.',
      start: 'מוכן לעריכה. שמירה תיצור מצב לשימוש הבא.', loadFailed: 'לא ניתן לטעון את המצב. אפשר לנסות שוב או לאפס במפורש.',
      saveFailed: 'השמירה לא אושרה. העריכות נשארו על המסך.', pngFailed: 'שמירת PNG לא אושרה.',
      pngSaved: 'PNG ערוך נשמר במסמכי החבילה: ' + PNG_FILE, renderFailed: 'לא ניתן להציג את התמונה.',
    } : {
      edited: 'There are unsaved changes.', saved: 'State saved.', loaded: 'Saved state loaded.',
      start: 'Ready to edit. Save to retain this state next time.', loadFailed: 'State could not be loaded. Retry or explicitly reset it.',
      saveFailed: 'The write was not acknowledged. Your on-screen edits remain.', pngFailed: 'The PNG write was not acknowledged.',
      pngSaved: 'Edited PNG saved in package Documents: ' + PNG_FILE, renderFailed: 'The image could not be displayed.',
    };
    status.text = phase === 'loading' ? (he ? 'טוען מצב שמור…' : 'Loading saved state…')
      : phase === 'saving' ? (he ? 'שומר…' : 'Saving…')
      : phase === 'exporting' ? (he ? 'שומר PNG…' : 'Saving PNG…')
      : (messages[message] ?? (statesEqual(state, saved) ? messages.saved : messages.edited));
    const currentDetail = renderFailure || detail;
    diagnostic.text = currentDetail ? (he ? 'פרטים: ' : 'Details: ') + currentDetail : '';
    diagnostic.visibility = currentDetail ? 'visible' : 'collapse';
  }

  async function read(): Promise<void> {
    if (inFlight) return;
    const id = ++operation;
    inFlight = true;
    phase = 'loading';
    confirmsReset = false;
    detail = '';
    render();
    try {
      const loaded = await loadState(files);
      if (id !== operation) return;
      state = loaded ?? initialState(state.language);
      saved = loaded;
      history = [];
      compareBefore = false;
      phase = 'ready';
      message = loaded ? 'loaded' : 'start';
    } catch (error: unknown) {
      if (id !== operation) return;
      phase = 'blocked';
      message = 'loadFailed';
      detail = problem(error);
    } finally {
      if (id === operation) { inFlight = false; render(); }
    }
  }

  async function persist(reset: boolean): Promise<void> {
    if (inFlight || (reset ? !confirmsReset : !canEdit())) return;
    const candidate = reset ? initialState(state.language) : state;
    const previousPhase = phase;
    const id = ++operation;
    inFlight = true;
    phase = 'saving';
    detail = '';
    render();
    try {
      await saveState(files, candidate);
      if (id !== operation) return;
      state = candidate;
      saved = candidate;
      if (reset) history = [];
      confirmsReset = false;
      compareBefore = false;
      phase = 'ready';
      message = 'saved';
      Trace.write(JSON.stringify({scenario: 'miniapps-image-editor-saved', reset, ...candidate}),
        'MiniApps.Drawing', Trace.messageType.info);
    } catch (error: unknown) {
      if (id !== operation) return;
      phase = previousPhase;
      message = 'saveFailed';
      detail = problem(error);
    } finally {
      if (id === operation) { inFlight = false; render(); }
    }
  }

  async function exportPNG(): Promise<void> {
    if (!canEdit()) return;
    const candidate = state;
    const id = ++operation;
    inFlight = true;
    phase = 'exporting';
    detail = '';
    render();
    try {
      const png = editedImage(candidate).toBase64String('png');
      await savePNG(files, png);
      if (id !== operation) return;
      phase = 'ready';
      message = 'pngSaved';
      Trace.write(JSON.stringify({scenario: 'miniapps-image-editor-png', path: PNG_FILE,
        rotation: candidate.rotation, scalePercent: candidate.scalePercent, base64Length: png.length}),
        'MiniApps.Drawing', Trace.messageType.info);
    } catch (error: unknown) {
      if (id !== operation) return;
      phase = 'ready';
      message = 'pngFailed';
      detail = problem(error);
    } finally {
      if (id === operation) { inFlight = false; render(); }
    }
  }

  page.on(Page.loadedEvent, () => {
    mounted = true;
    if (!started) { started = true; void read(); }
    else render();
  });
  page.on(Page.unloadedEvent, () => { mounted = false; });
  return page;
}

Application.run({create: createPage});
