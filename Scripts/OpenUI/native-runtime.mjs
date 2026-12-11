// Thin native-view adapter over @openuidev/lang-core 1.1.1 (MIT).
// Parser, evaluator, reactive assignment, query cache and mutation execution are
// upstream; no OpenUI grammar or expression interpreter is implemented here.
import {
  createStreamingParser, createStore, createQueryManager, evaluate,
  evaluateRoot, evaluateElementProps, isElementNode, resolveStateField,
  parseStructuredRules, validate,
} from '@openuidev/lang-core';

const unwrap = value => value && typeof value === 'object' && 'componentType' in value ? value.value : value;
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// Finite native form projection of react-ui 0.18.9 selectionFieldUtils (MIT).
// No parser, evaluator, validation rule or persistent state owner is replaced.
const selectionDefault = (type, value) => {
  if (type === 'single') {
    if (typeof value === 'string') return value || undefined;
    if (Array.isArray(value) && typeof value[0] === 'string') return value[0] || undefined;
    return undefined;
  }
  if (Array.isArray(value)) return value.filter(item => typeof item === 'string');
  if (typeof value === 'string') return value ? [value] : [];
  return undefined;
};
const validationValue = (field, value, useDefault = false) => {
  if (!field.selectionType) return value;
  const resolved = useDefault ? value ?? field.selectionDefault : value;
  return field.selectionType === 'single'
    ? typeof resolved === 'string' && resolved ? resolved : undefined
    : Array.isArray(resolved) && resolved.length ? resolved : undefined;
};

export class NativeRuntime {
  constructor({ library, toolProvider, onTree, onState, onAction, onError,
    policy = 'live', allowsPreviewAction = false }) {
    if (policy !== 'live' && policy !== 'localPreview') throw new Error('Unsupported OpenUI renderer policy');
    this.localPreview = policy === 'localPreview';
    this.allowsPreviewAction = allowsPreviewAction === true;
    this.library = library;
    this.schema = library.toJSONSchema();
    this.parser = createStreamingParser(this.schema, library.root);
    this.store = createStore();
    this.queries = createQueryManager(this.localPreview ? null : toolProvider);
    this.onTree = onTree; this.onState = onState; this.onAction = onAction; this.onError = onError;
    this.fields = new Map(); this.actions = new Map(); this.errors = new Map(); this.stream = true; this.hydrating = false;
    this.context = {
      getState: name => unwrap(this.store.get(name)),
      resolveRef: name => this.queries.getMutationResult(name) ?? this.queries.getResult(name),
      functions: Object.fromEntries(Object.entries(this.schema.functions ?? {}).flatMap(([name, schema]) => {
        const fn = library.functions?.[name]?.fn;
        return fn ? [[name, { ...schema, fn }]] : [];
      })),
      actions: this.schema.actions,
    };
    this.evalContext = { ctx: this.context, library, store: this.store };
    this.lastState = {};
    // Ephemeral rendering identity, never a second field-value owner.
    this.scratchResetRevisions = new Map();
    this.subscriptions = [
      this.store.subscribe(() => {
        const state = this.store.getSnapshot();
        const previous = this.lastState;
        this.lastState = state;
        if (!this.hydrating && !equal(state, previous)) this.onState?.(state, previous);
        this.schedule();
      }),
      this.queries.subscribe(() => this.schedule()),
    ];
    if (!this.localPreview) this.queries.activate();
  }

  update(program, complete, state) {
    if (this.disposed) return;
    const previousSnapshot = this.store.getSnapshot();
    // A repeated host/source render must not turn an unchanged local selection
    // default into a persistence callback. The metadata is from the original
    // fields map; no extra dirty/default state store is introduced.
    const retainsSelectionDefault = [...this.fields.values()].some(field =>
      field.selectionType && field.selectionDefault !== undefined &&
      equal(field.value, field.selectionDefault));
    this.stream = !complete;
    this.result = this.parser.set(program, complete);
    this.hydrating = true;
    const variables = {};
    for (const [name, value] of Object.entries(state ?? {})) {
      if (name.startsWith('$')) variables[name] = value;
      else if (!equal(value, this.store.get(name))) this.store.set(name, value);
    }
    this.store.initialize(this.result.stateDeclarations ?? {}, variables);
    this.lastState = this.store.getSnapshot();
    this.hydrating = false;
    // Newly declared defaults belong to the shared message as well.
    if (!equal(this.lastState, state ?? {}) &&
        !(retainsSelectionDefault && equal(this.lastState, previousSnapshot))) {
      this.onState?.(this.lastState, state ?? {});
    }
    this.render();
  }

  schedule() {
    if (this.scheduled || this.disposed) return;
    this.scheduled = true;
    queueMicrotask(() => { this.scheduled = false; if (!this.disposed) this.render(); });
  }

  render() {
    if (this.disposed || !this.result) return;
    if (!this.stream && !this.localPreview) {
      this.queries.registerMutations((this.result.mutationStatements ?? []).map(m => ({
        statementId: m.statementId, toolName: m.toolAST ? evaluate(m.toolAST, this.context) : '',
      })));
      this.queries.evaluateStatements(this.result.queryStatements ?? [], this.context);
    }
    this.fields.clear(); this.actions.clear();
    const root = evaluateRoot(this.result, this.evalContext);
    const tree = this.visit(root, 'root', null);
    const readOnly = !this.stream && !this.fields.size && !this.actions.size &&
      !Object.keys(this.result.stateDeclarations ?? {}).length &&
      !this.result.queryStatements?.length && !this.result.mutationStatements?.length;
    this.onTree?.(tree, {
      complete: !this.stream, valid: !(this.result.meta.errors?.length), readOnly,
    });
    if (!this.stream && this.result.meta.errors?.length) this.onError?.(this.result.meta.errors.map(e => e.message).join('\n'));
  }

  visit(value, path, formName) {
    if (Array.isArray(value)) return value.map((child, i) => this.visit(child, `${path}/${i}`, formName));
    if (isElementNode(value)) {
      const el = evaluateElementProps(value, this.evalContext);
      const id = el.statementId ? `${path}/${el.statementId}` : path;
      const form = el.typeName === 'Form' ? el.props.name : formName;
      // react-ui 0.18.9 TabsRenderer follows growth in the ORIGINAL evaluated
      // content's JSON.stringify length (UTF-16 units). Native traversal adds
      // ids/flags and replaces fields, so its serialized tree is not that metric.
      const tabContentSizes = el.typeName === 'Tabs'
        ? (el.props.items ?? []).filter(item => item?.props?.value != null).map(item => {
          const content = JSON.stringify(item.props.content);
          return { value: item.props.value, size: content === undefined ? null : content.length };
        }) : undefined;
      const props = {};
      for (const [key, prop] of Object.entries(el.props)) {
        if (key === 'action') {
          // This confirmation control requires an explicit original action.
          // It cannot inherit Button's implicit continue-conversation default.
          if (el.typeName === 'MotionHoldConfirm' && prop == null) continue;
          this.actions.set(id, { action: prop, formName: form, label: el.props.label ?? el.props.title ?? el.props.name ?? '',
            primaryButton: (el.typeName === 'Button' || el.typeName === 'MotionDownload' || el.typeName === 'MotionConfirm' || el.typeName === 'MotionHoldConfirm') && (el.props.variant ?? 'primary') === 'primary' });
          props.hasAction = true; continue;
        }
        props[key] = this.visit(prop, `${id}/${key}`, form);
      }
      if (el.typeName === 'Button' && !this.actions.has(id)) {
        this.actions.set(id, { action: undefined, formName: form, label: el.props.label ?? '',
          primaryButton: (el.props.variant ?? 'primary') === 'primary' });
      }
      const fieldTypes = ['Input', 'TextArea', 'Select', 'DatePicker', 'Slider', 'CheckBoxGroup', 'RadioGroup', 'SwitchGroup', 'Chips', 'OptionCards', 'EditableTable', 'MotionRating', 'MotionStudyCard', 'MotionToggle', 'MotionTabs', 'MotionScratch', 'MotionPullCord', 'MotionRange', 'MotionVerticalSlider', 'MotionPoint', 'MotionReorder'];
      if (fieldTypes.includes(el.typeName)) {
        const field = resolveStateField(el.props.name ?? id, el.props.value, this.store, this.context,
          name => unwrap(form ? this.store.get(form)?.[name] : this.store.get(name)),
          (name, next) => {
            const wrapped = { value: next, componentType: el.typeName };
            if (form) this.store.set(form, { ...(this.store.get(form) ?? {}), [name]: wrapped });
            else this.store.set(name, wrapped);
          });
        const selectionType = el.typeName === 'Chips' ? el.props.type ?? 'multiple'
          : el.typeName === 'OptionCards' ? el.props.type ?? 'single' : undefined;
        const defaultValue = selectionType ? selectionDefault(selectionType, el.props.defaultValue) : undefined;
        if (selectionType) {
          // resolveStateField coalesces null; the original selection renderer
          // distinguishes a stored null from a missing (undefined) form value.
          const name = el.props.name ?? id;
          field.value = unwrap(form ? this.store.get(form)?.[name] : this.store.get(name));
          if (!this.stream && field.value === undefined && defaultValue !== undefined) {
            const wasHydrating = this.hydrating;
            this.hydrating = true;
            try { field.setValue(defaultValue); } finally { this.hydrating = wasHydrating; }
            field.value = defaultValue;
          }
        }
        const scratchResetTarget = el.typeName === 'MotionScratch'
          ? field.isReactive ? el.props.value.target : form ?? field.name
          : undefined;
        this.fields.set(id, { ...field, formName: form, rules: parseStructuredRules(el.props.rules),
          selectionType, selectionDefault: defaultValue,
          ...(scratchResetTarget === undefined ? {} : { scratchResetTarget }) });
        if (scratchResetTarget !== undefined) {
          props.scratchResetRevision = this.scratchResetRevisions.get(scratchResetTarget) ?? 0;
        }
        props.currentValue = field.value ?? el.props.defaultValue ?? null;
        props.validationError = this.errors.get(id) ?? null;
      }
      if (el.typeName === 'Modal') {
        const field = resolveStateField(`${id}/open`, el.props.open, this.store, this.context,
          name => unwrap(this.store.get(name)), (name, next) => this.store.set(name, next));
        this.fields.set(id, field); props.open = field.value ?? false;
      }
      const entry = this.actions.get(id);
      return { id, typeName: el.typeName, props, partial: el.partial,
        ...(tabContentSizes === undefined ? {} : { tabContentSizes }),
        enabled: !this.stream && (!entry || this.permitsAction(entry.action)) };
    }
    if (value instanceof Date) return value;
    if (value && typeof value === 'object') return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, this.visit(v, `${path}/${k}`, formName)]));
    return value ?? null;
  }

  setField(id, value) {
    if (this.disposed || this.stream) return;
    const field = this.fields.get(id);
    if (!field) return;
    // The existing JSON bridge carries the original single-clear undefined as
    // null. Initial stored null remains untouched; only this explicit edit is
    // converted, so the original default effect can re-apply on the next render.
    const next = field.selectionType && value === null ? undefined : value;
    field.setValue(next);
    if (field.rules?.length && field.formName) {
      const error = validate(validationValue(field, next), field.rules);
      if (error) this.errors.set(id, error); else this.errors.delete(id);
      this.schedule();
    }
  }

  // Classify the complete plan produced by the original evaluator before its
  // first step. A mixed Set/OpenUrl or Set/Run plan must not partly mutate state.
  permitsAction(action) {
    if (!this.localPreview) return true;
    // An unknown step may evaluate to null and be omitted by the upstream
    // composer. Its original diagnostics must forbid the whole preview action.
    if (this.result?.meta.errors?.length) return false;
    if (action === undefined) return this.allowsPreviewAction;
    if (!action || typeof action !== 'object') return false;
    if (!('steps' in action)) {
      return this.allowsPreviewAction && action.type === 'continue_conversation';
    }
    if (!Array.isArray(action.steps) || action.steps.length === 0) return false;
    return action.steps.every(step => {
      switch (step.type) {
        case 'set': case 'reset': return true;
        case 'continue_conversation': return this.allowsPreviewAction;
        default: return false;
      }
    });
  }

  async act(id) {
    if (this.disposed || this.stream) return;
    const entry = this.actions.get(id);
    if (!entry || !this.permitsAction(entry.action)) return;
    const { action, label, formName } = entry;
    // Match the original Button's primary-submit policy and use the original
    // core validators. Local Set/Reset actions remain available to repair fields.
    const needsValidation = !action?.steps || action.steps.some(step =>
      step.type === 'continue_conversation' || step.type === 'custom_action' ||
      (step.type === 'run' && step.refType === 'mutation'));
    if (formName && entry.primaryButton && needsValidation) {
      let valid = true;
      for (const [fieldID, field] of this.fields) {
        if (field.formName !== formName || !field.rules?.length) continue;
        const error = validate(validationValue(field, field.value, true), field.rules);
        if (error) { this.errors.set(fieldID, error); valid = false; }
        else this.errors.delete(fieldID);
      }
      this.schedule();
      if (!valid) return;
    }
    const formPayload = () => {
      const form = formName ? this.store.get(formName) : undefined;
      return form && typeof form === 'object' && !Array.isArray(form)
        ? { [formName]: form } : this.store.getSnapshot();
    };
    const emit = (type, params = {}, message = '') => this.onAction?.({ type, params, humanFriendlyMessage: message, formName, formState: formPayload() });
    // Action plans are produced by the original parser. These are the same
    // runtime operations used by the original React adapter (MIT); host effects
    // always return through the injected original Hanlin Host adapter.
    if (!action?.steps) {
      const params = { ...(action?.params ?? {}) };
      if (action?.url) params.url = action.url;
      if (action?.context) params.context = action.context;
      await emit(action?.type ?? 'continue_conversation', params, label); return;
    }
    for (const step of action.steps) {
      if (this.disposed) return;
      switch (step.type) {
        case 'run':
          if (step.refType === 'mutation') {
            const mutation = this.result.mutationStatements.find(m => m.statementId === step.statementId);
            if (!await this.queries.fireMutation(step.statementId, mutation?.argsAST ? evaluate(mutation.argsAST, this.context) : {})) return;
          } else this.queries.invalidate([step.statementId]);
          break;
        case 'continue_conversation': await emit(step.type, step.context === undefined ? {} : { context: step.context }, step.message); break;
        case 'open_url': await emit(step.type, { url: step.url }); break;
        case 'custom_action': await emit(step.name, step.params); break;
        case 'set': if (step.valueAST) this.store.set(step.target, evaluate(step.valueAST, this.context)); break;
        case 'reset':
          for (const target of step.targets) {
            this.store.set(target, this.result.stateDeclarations?.[target] ?? null, { pristine: true });
            if ([...this.fields.values()].some(field => field.scratchResetTarget === target)) {
              this.scratchResetRevisions.set(target, (this.scratchResetRevisions.get(target) ?? 0) + 1);
              // An equal-value Reset has no store notification. Its actual
              // admitted intent still resets this original ephemeral cover.
              this.schedule();
            }
          }
          break;
      }
    }
  }

  dispose() {
    this.disposed = true;
    for (const unsubscribe of this.subscriptions) unsubscribe();
    this.queries.dispose(); this.store.dispose(); this.scratchResetRevisions.clear();
  }
}
