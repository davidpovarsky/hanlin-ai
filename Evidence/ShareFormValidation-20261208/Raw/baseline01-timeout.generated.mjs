// bridge.jsx
import React2 from "react";
import { createRoot } from "react-dom/client";
import { flushSync } from "react-dom";
import { Renderer } from "@openuidev/react-lang";
import { ThemeProvider } from "@openuidev/react-ui";

// catalogs.jsx
import React from "react";
import { z } from "zod";
import { defineComponent, action, useTriggerAction, useIsStreaming } from "@openuidev/react-lang";
import { openuiLibrary } from "@openuidev/react-ui";
import { jsx, jsxs } from "react/jsx-runtime";
var Title = defineComponent({
  name: "Title",
  description: "Research title",
  props: z.object({ text: z.string() }),
  component: ({ props }) => /* @__PURE__ */ jsx("h2", { children: props.text })
});
var Paragraph = defineComponent({
  name: "Paragraph",
  description: "Research paragraph",
  props: z.object({ text: z.string() }),
  component: ({ props }) => /* @__PURE__ */ jsx("p", { children: props.text })
});
var SourceQuote = defineComponent({
  name: "SourceQuote",
  description: "A real retrieved source, with exact text and host-provided reference. Do not invent a reference.",
  props: z.object({ reference: z.string(), text: z.string(), action: action().optional() }),
  component: function SourceQuoteView({ props }) {
    const trigger = useTriggerAction();
    const streaming = useIsStreaming();
    return /* @__PURE__ */ jsxs("blockquote", { children: [
      /* @__PURE__ */ jsx("p", { children: props.text }),
      props.action ? /* @__PURE__ */ jsx("button", { disabled: streaming, onClick: () => trigger(props.reference, void 0, props.action), children: props.reference }) : /* @__PURE__ */ jsx("cite", { children: props.reference })
    ] });
  }
});
var Comparison = defineComponent({
  name: "Comparison",
  description: "Comparison of named positions",
  props: z.object({ positions: z.array(z.object({ title: z.string(), text: z.string() })) }),
  component: ({ props }) => /* @__PURE__ */ jsx("div", { className: "torah-comparison", children: props.positions.map((p, i) => /* @__PURE__ */ jsxs("section", { children: [
    /* @__PURE__ */ jsx("h3", { children: p.title }),
    /* @__PURE__ */ jsx("p", { children: p.text })
  ] }, i)) })
});
var Conclusion = defineComponent({
  name: "Conclusion",
  description: "Conclusion, separate from primary-source quotations",
  props: z.object({ text: z.string() }),
  component: ({ props }) => /* @__PURE__ */ jsxs("section", { children: [
    /* @__PURE__ */ jsx("h3", { children: "Conclusion" }),
    /* @__PURE__ */ jsx("p", { children: props.text })
  ] })
});
var Sources = defineComponent({
  name: "Sources",
  description: "Source references actually supplied by the host",
  props: z.object({ references: z.array(z.string()) }),
  component: ({ props }) => /* @__PURE__ */ jsx("ul", { children: props.references.map((ref, i) => /* @__PURE__ */ jsx("li", { children: ref }, i)) })
});
var FollowUps = defineComponent({
  name: "FollowUps",
  description: "Suggested next questions using real @ToAssistant buttons",
  props: z.object({ items: z.array(openuiLibrary.components.Button.ref) }),
  component: ({ props, renderNode }) => /* @__PURE__ */ jsx("div", { children: renderNode(props.items) })
});
var torahLibrary = openuiLibrary.extend({ components: { add: [Title, Paragraph, SourceQuote, Comparison, Conclusion, Sources, FollowUps] } });
var libraries = { "openui.original@1": openuiLibrary, "hanlin.torah@1": torahLibrary };

// native-runtime.mjs
import {
  createStreamingParser,
  createStore,
  createQueryManager,
  evaluate,
  evaluateRoot,
  evaluateElementProps,
  isElementNode,
  resolveStateField,
  parseStructuredRules,
  validate
} from "@openuidev/lang-core";
var unwrap = (value) => value && typeof value === "object" && "componentType" in value ? value.value : value;
var equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
var selectionDefault = (type, value) => {
  if (type === "single") {
    if (typeof value === "string") return value || void 0;
    if (Array.isArray(value) && typeof value[0] === "string") return value[0] || void 0;
    return void 0;
  }
  if (Array.isArray(value)) return value.filter((item) => typeof item === "string");
  if (typeof value === "string") return value ? [value] : [];
  return void 0;
};
var validationValue = (field, value, useDefault = false) => {
  if (!field.selectionType) return value;
  const resolved = useDefault ? value ?? field.selectionDefault : value;
  return field.selectionType === "single" ? typeof resolved === "string" && resolved ? resolved : void 0 : Array.isArray(resolved) && resolved.length ? resolved : void 0;
};
var NativeRuntime = class {
  constructor({
    library,
    toolProvider,
    onTree,
    onState,
    onAction,
    onError,
    policy = "live",
    allowsPreviewAction = false
  }) {
    if (policy !== "live" && policy !== "localPreview") throw new Error("Unsupported OpenUI renderer policy");
    this.localPreview = policy === "localPreview";
    this.allowsPreviewAction = allowsPreviewAction === true;
    this.library = library;
    this.schema = library.toJSONSchema();
    this.parser = createStreamingParser(this.schema, library.root);
    this.store = createStore();
    this.queries = createQueryManager(this.localPreview ? null : toolProvider);
    this.onTree = onTree;
    this.onState = onState;
    this.onAction = onAction;
    this.onError = onError;
    this.fields = /* @__PURE__ */ new Map();
    this.actions = /* @__PURE__ */ new Map();
    this.errors = /* @__PURE__ */ new Map();
    this.stream = true;
    this.hydrating = false;
    this.context = {
      getState: (name) => unwrap(this.store.get(name)),
      resolveRef: (name) => this.queries.getMutationResult(name) ?? this.queries.getResult(name),
      functions: Object.fromEntries(Object.entries(this.schema.functions ?? {}).flatMap(([name, schema]) => {
        const fn = library.functions?.[name]?.fn;
        return fn ? [[name, { ...schema, fn }]] : [];
      })),
      actions: this.schema.actions
    };
    this.evalContext = { ctx: this.context, library, store: this.store };
    this.lastState = {};
    this.subscriptions = [
      this.store.subscribe(() => {
        const state = this.store.getSnapshot();
        const previous = this.lastState;
        this.lastState = state;
        if (!this.hydrating && !equal(state, previous)) this.onState?.(state, previous);
        this.schedule();
      }),
      this.queries.subscribe(() => this.schedule())
    ];
    if (!this.localPreview) this.queries.activate();
  }
  update(program, complete, state) {
    if (this.disposed) return;
    const previousSnapshot = this.store.getSnapshot();
    const retainsSelectionDefault = [...this.fields.values()].some((field) => field.selectionType && field.selectionDefault !== void 0 && equal(field.value, field.selectionDefault));
    this.stream = !complete;
    this.result = this.parser.set(program, complete);
    this.hydrating = true;
    const variables = {};
    for (const [name, value] of Object.entries(state ?? {})) {
      if (name.startsWith("$")) variables[name] = value;
      else if (!equal(value, this.store.get(name))) this.store.set(name, value);
    }
    this.store.initialize(this.result.stateDeclarations ?? {}, variables);
    this.lastState = this.store.getSnapshot();
    this.hydrating = false;
    if (!equal(this.lastState, state ?? {}) && !(retainsSelectionDefault && equal(this.lastState, previousSnapshot))) {
      this.onState?.(this.lastState, state ?? {});
    }
    this.render();
  }
  schedule() {
    if (this.scheduled || this.disposed) return;
    this.scheduled = true;
    queueMicrotask(() => {
      this.scheduled = false;
      if (!this.disposed) this.render();
    });
  }
  render() {
    if (this.disposed || !this.result) return;
    if (!this.stream && !this.localPreview) {
      this.queries.registerMutations((this.result.mutationStatements ?? []).map((m) => ({
        statementId: m.statementId,
        toolName: m.toolAST ? evaluate(m.toolAST, this.context) : ""
      })));
      this.queries.evaluateStatements(this.result.queryStatements ?? [], this.context);
    }
    this.fields.clear();
    this.actions.clear();
    const root = evaluateRoot(this.result, this.evalContext);
    this.onTree?.(this.visit(root, "root", null));
    if (!this.stream && this.result.meta.errors?.length) this.onError?.(this.result.meta.errors.map((e) => e.message).join("\n"));
  }
  visit(value, path, formName) {
    if (Array.isArray(value)) return value.map((child, i) => this.visit(child, `${path}/${i}`, formName));
    if (isElementNode(value)) {
      const el = evaluateElementProps(value, this.evalContext);
      const id = el.statementId ? `${path}/${el.statementId}` : path;
      const form = el.typeName === "Form" ? el.props.name : formName;
      const tabContentSizes = el.typeName === "Tabs" ? (el.props.items ?? []).filter((item) => item?.props?.value != null).map((item) => {
        const content = JSON.stringify(item.props.content);
        return { value: item.props.value, size: content === void 0 ? null : content.length };
      }) : void 0;
      const props = {};
      for (const [key, prop] of Object.entries(el.props)) {
        if (key === "action") {
          this.actions.set(id, {
            action: prop,
            formName: form,
            label: el.props.label ?? el.props.title ?? el.props.name ?? "",
            primaryButton: el.typeName === "Button" && (el.props.variant ?? "primary") === "primary"
          });
          props.hasAction = true;
          continue;
        }
        props[key] = this.visit(prop, `${id}/${key}`, form);
      }
      if (el.typeName === "Button" && !this.actions.has(id)) {
        this.actions.set(id, {
          action: void 0,
          formName: form,
          label: el.props.label ?? "",
          primaryButton: (el.props.variant ?? "primary") === "primary"
        });
      }
      const fieldTypes = ["Input", "TextArea", "Select", "DatePicker", "Slider", "CheckBoxGroup", "RadioGroup", "SwitchGroup", "Chips", "OptionCards", "EditableTable"];
      if (fieldTypes.includes(el.typeName)) {
        const field = resolveStateField(
          el.props.name ?? id,
          el.props.value,
          this.store,
          this.context,
          (name) => unwrap(form ? this.store.get(form)?.[name] : this.store.get(name)),
          (name, next) => {
            const wrapped = { value: next, componentType: el.typeName };
            if (form) this.store.set(form, { ...this.store.get(form) ?? {}, [name]: wrapped });
            else this.store.set(name, wrapped);
          }
        );
        const selectionType = el.typeName === "Chips" ? el.props.type ?? "multiple" : el.typeName === "OptionCards" ? el.props.type ?? "single" : void 0;
        const defaultValue = selectionType ? selectionDefault(selectionType, el.props.defaultValue) : void 0;
        if (selectionType) {
          const name = el.props.name ?? id;
          field.value = unwrap(form ? this.store.get(form)?.[name] : this.store.get(name));
          if (!this.stream && field.value === void 0 && defaultValue !== void 0) {
            const wasHydrating = this.hydrating;
            this.hydrating = true;
            try {
              field.setValue(defaultValue);
            } finally {
              this.hydrating = wasHydrating;
            }
            field.value = defaultValue;
          }
        }
        this.fields.set(id, {
          ...field,
          formName: form,
          rules: parseStructuredRules(el.props.rules),
          selectionType,
          selectionDefault: defaultValue
        });
        props.currentValue = field.value ?? el.props.defaultValue ?? null;
        props.validationError = this.errors.get(id) ?? null;
      }
      if (el.typeName === "Modal") {
        const field = resolveStateField(
          `${id}/open`,
          el.props.open,
          this.store,
          this.context,
          (name) => unwrap(this.store.get(name)),
          (name, next) => this.store.set(name, next)
        );
        this.fields.set(id, field);
        props.open = field.value ?? false;
      }
      const entry = this.actions.get(id);
      return {
        id,
        typeName: el.typeName,
        props,
        partial: el.partial,
        ...tabContentSizes === void 0 ? {} : { tabContentSizes },
        enabled: !this.stream && (!entry || this.permitsAction(entry.action))
      };
    }
    if (value instanceof Date) return value;
    if (value && typeof value === "object") return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, this.visit(v, `${path}/${k}`, formName)]));
    return value ?? null;
  }
  setField(id, value) {
    if (this.disposed || this.stream) return;
    const field = this.fields.get(id);
    if (!field) return;
    const next = field.selectionType && value === null ? void 0 : value;
    field.setValue(next);
    if (field.rules?.length && field.formName) {
      const error = validate(validationValue(field, next), field.rules);
      if (error) this.errors.set(id, error);
      else this.errors.delete(id);
      this.schedule();
    }
  }
  // Classify the complete plan produced by the original evaluator before its
  // first step. A mixed Set/OpenUrl or Set/Run plan must not partly mutate state.
  permitsAction(action3) {
    if (!this.localPreview) return true;
    if (this.result?.meta.errors?.length) return false;
    if (action3 === void 0) return this.allowsPreviewAction;
    if (!action3 || typeof action3 !== "object") return false;
    if (!("steps" in action3)) {
      return this.allowsPreviewAction && action3.type === "continue_conversation";
    }
    if (!Array.isArray(action3.steps) || action3.steps.length === 0) return false;
    return action3.steps.every((step) => {
      switch (step.type) {
        case "set":
        case "reset":
          return true;
        case "continue_conversation":
          return this.allowsPreviewAction;
        default:
          return false;
      }
    });
  }
  async act(id) {
    if (this.disposed || this.stream) return;
    const entry = this.actions.get(id);
    if (!entry || !this.permitsAction(entry.action)) return;
    const { action: action3, label, formName } = entry;
    const needsValidation = !action3?.steps || action3.steps.some((step) => step.type === "continue_conversation" || step.type === "custom_action" || step.type === "run" && step.refType === "mutation");
    if (formName && entry.primaryButton && needsValidation) {
      let valid = true;
      for (const [fieldID, field] of this.fields) {
        if (field.formName !== formName || !field.rules?.length) continue;
        const error = validate(validationValue(field, field.value, true), field.rules);
        if (error) {
          this.errors.set(fieldID, error);
          valid = false;
        } else this.errors.delete(fieldID);
      }
      this.schedule();
      if (!valid) return;
    }
    const formPayload = () => {
      const form = formName ? this.store.get(formName) : void 0;
      return form && typeof form === "object" && !Array.isArray(form) ? { [formName]: form } : this.store.getSnapshot();
    };
    const emit = (type, params = {}, message = "") => this.onAction?.({ type, params, humanFriendlyMessage: message, formName, formState: formPayload() });
    if (!action3?.steps) {
      const params = { ...action3?.params ?? {} };
      if (action3?.url) params.url = action3.url;
      if (action3?.context) params.context = action3.context;
      await emit(action3?.type ?? "continue_conversation", params, label);
      return;
    }
    for (const step of action3.steps) {
      if (this.disposed) return;
      switch (step.type) {
        case "run":
          if (step.refType === "mutation") {
            const mutation = this.result.mutationStatements.find((m) => m.statementId === step.statementId);
            if (!await this.queries.fireMutation(step.statementId, mutation?.argsAST ? evaluate(mutation.argsAST, this.context) : {})) return;
          } else this.queries.invalidate([step.statementId]);
          break;
        case "continue_conversation":
          await emit(step.type, step.context === void 0 ? {} : { context: step.context }, step.message);
          break;
        case "open_url":
          await emit(step.type, { url: step.url });
          break;
        case "custom_action":
          await emit(step.name, step.params);
          break;
        case "set":
          if (step.valueAST) this.store.set(step.target, evaluate(step.valueAST, this.context));
          break;
        case "reset":
          for (const target of step.targets) this.store.set(target, this.result.stateDeclarations?.[target] ?? null, { pristine: true });
          break;
      }
    }
  }
  dispose() {
    this.disposed = true;
    for (const unsubscribe of this.subscriptions) unsubscribe();
    this.queries.dispose();
    this.store.dispose();
  }
};

// state-wire.mjs
var dateTag = "__hanlinOpenUIDate";
function encodeState(value) {
  if (value instanceof Date) return Number.isFinite(value.getTime()) ? { [dateTag]: value.toISOString() } : null;
  if (Array.isArray(value)) return value.map(encodeState);
  if (value && typeof value === "object") return Object.fromEntries(Object.entries(value).map(([key, child]) => [key, encodeState(child)]));
  return value ?? null;
}
function decodeState(value) {
  if (Array.isArray(value)) return value.map(decodeState);
  if (value && typeof value === "object") {
    if (Object.keys(value).length === 1 && typeof value[dateTag] === "string") {
      const date = new Date(value[dateTag]);
      if (Number.isFinite(date.getTime()) && date.toISOString() === value[dateTag]) return date;
    }
    return Object.fromEntries(Object.entries(value).map(([key, child]) => [key, decodeState(child)]));
  }
  return value;
}

// tool-wire.mjs
var invocationKeys = ["generation", "invocationID", "purpose", "statementID", "version"];
var uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function invocationID(crypto) {
  if (typeof crypto?.randomUUID === "function") return crypto.randomUUID();
  if (typeof crypto?.getRandomValues !== "function") throw new Error("Secure tool invocation identity unavailable");
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = bytes[6] & 15 | 64;
  bytes[8] = bytes[8] & 63 | 128;
  const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
function validateInvocation(value, generation) {
  if (!value || typeof value !== "object" || Array.isArray(value) || JSON.stringify(Object.keys(value).sort()) !== JSON.stringify(invocationKeys) || value.version !== 1 || typeof value.invocationID !== "string" || !uuid.test(value.invocationID) || value.purpose !== "query" && value.purpose !== "explicitAction" || typeof value.statementID !== "string" || value.statementID.trim().length === 0 || !Number.isSafeInteger(value.generation) || value.generation !== generation) {
    throw new Error("Invalid tool invocation context");
  }
  return value;
}
function createHostToolProviders(post2, options) {
  const assertCurrent = () => {
    if (!Number.isSafeInteger(options.generation) || options.generation < 0 || typeof options.isCurrent !== "function" || !options.isCurrent()) {
      throw new Error("Presentation replaced");
    }
  };
  const nativeToolProvider = {
    callTool(name, args, invocation) {
      const body = { kind: "tool", name, args: JSON.parse(JSON.stringify(args)) };
      if (!options) return post2(body);
      assertCurrent();
      body.invocation = validateInvocation(invocation, options.generation);
      body.generation = options.generation;
      return Promise.resolve(post2(body)).then((result) => {
        assertCurrent();
        return result;
      });
    }
  };
  const reactToolProvider = {
    async callTool({ name, arguments: args = {}, hanlinInvocation }) {
      return { structuredContent: await nativeToolProvider.callTool(name, args, hanlinInvocation) };
    }
  };
  if (options) {
    const createInvocationContext = ({ purpose, statementID }) => {
      assertCurrent();
      return Object.freeze(validateInvocation({
        version: 1,
        invocationID: invocationID(options.crypto ?? globalThis.crypto),
        purpose,
        statementID,
        generation: options.generation
      }, options.generation));
    };
    nativeToolProvider.createInvocationContext = createInvocationContext;
    reactToolProvider.createInvocationContext = createInvocationContext;
  }
  return { nativeToolProvider, reactToolProvider };
}

// bridge.jsx
import { jsx as jsx2 } from "react/jsx-runtime";
var post = (body) => window.webkit.messageHandlers.hanlinOpenUI.postMessage(body);
var report = (message) => post({ kind: "error", message: String(message) }).catch(() => {
});
var mounted;
var native;
var libraryKey;
var previousState = {};
var current;
var nativeChannel;
var reactChannel;
var reactStateAcknowledgement = Promise.resolve();
var plainJSON = (value) => JSON.parse(JSON.stringify(value));
function reactProvider(input, key) {
  if (!reactChannel || reactChannel.generation !== input.generation || reactChannel.key !== key) {
    const channel = { generation: input.generation, key };
    reactChannel = channel;
    const { reactToolProvider } = createHostToolProviders(post, {
      generation: channel.generation,
      isCurrent: () => reactChannel === channel && current?.generation === channel.generation && current?.target === "react" && (current?.policy ?? "live") === "live"
    });
    channel.provider = reactToolProvider;
  }
  return reactChannel.provider;
}
function stateChanged(state, generation, previous = previousState) {
  if (current?.generation !== generation) return;
  const before = encodeState(previous);
  previousState = state;
  const encoded = encodeState(state);
  if (JSON.stringify(before) !== JSON.stringify(encoded)) {
    reactStateAcknowledgement = post({ kind: "state", generation, state: encoded, previous: before });
    reactStateAcknowledgement.catch((error) => {
      if (current?.generation === generation) report(error);
    });
  }
}
async function action2(event, generation) {
  await reactStateAcknowledgement;
  if (current?.generation !== generation) return Promise.reject(new Error("Presentation replaced"));
  return post({ kind: "action", generation, event: plainJSON(event) });
}
var sequence = (value) => Number.isSafeInteger(value) && value >= 0;
function reportNative(channel, message) {
  if (nativeChannel !== channel) return;
  post({ kind: "error", message: String(message), generation: channel.generation }).catch(() => {
  });
}
function updateNative(input, key, library) {
  const { generation, updateSequence, acknowledgedEditSequence } = input;
  const policy = input.policy ?? "live";
  const allowsPreviewAction = input.allowsPreviewAction === true;
  if (![generation, updateSequence, acknowledgedEditSequence].every(sequence)) {
    report("Invalid native bridge sequence");
    return;
  }
  if (nativeChannel && generation < nativeChannel.generation) return;
  if (!native || !nativeChannel || generation !== nativeChannel.generation || libraryKey !== key || nativeChannel.policy !== policy || nativeChannel.allowsPreviewAction !== allowsPreviewAction) {
    native?.dispose();
    const channel2 = {
      generation,
      policy,
      allowsPreviewAction,
      updateSequence: 0,
      editSequence: 0,
      eventSequence: 0,
      baseline: {}
    };
    nativeChannel = channel2;
    const emit = (body) => {
      if (nativeChannel !== channel2) return Promise.reject(new Error("Presentation replaced"));
      return post({ ...body, generation, editSequence: channel2.editSequence, eventSequence: ++channel2.eventSequence });
    };
    channel2.state = (state, force = false) => {
      if (nativeChannel !== channel2) return Promise.reject(new Error("Presentation replaced"));
      const encoded = encodeState(state);
      if (force || JSON.stringify(encoded) !== JSON.stringify(channel2.baseline)) {
        const acknowledgement = emit({ kind: "state", state: encoded, previous: channel2.baseline });
        acknowledgement.catch((error) => reportNative(channel2, error));
        return acknowledgement;
      }
      return Promise.resolve(null);
    };
    const { nativeToolProvider } = createHostToolProviders(emit, {
      generation,
      isCurrent: () => nativeChannel === channel2 && current?.generation === generation && current?.target === "swiftui" && (current?.policy ?? "live") === channel2.policy
    });
    native = new NativeRuntime({
      library,
      toolProvider: nativeToolProvider,
      policy,
      allowsPreviewAction,
      onTree: (tree) => {
        if (nativeChannel === channel2) emit({ kind: "tree", tree: encodeState(tree) }).catch((error) => reportNative(channel2, error));
      },
      onState: (state) => channel2.state(state),
      onAction: async (event) => {
        await channel2.state(native.lastState, true);
        if (nativeChannel !== channel2) throw new Error("Presentation replaced");
        return emit({ kind: "action", event: plainJSON(event) });
      },
      onError: (message) => reportNative(channel2, message)
    });
    libraryKey = key;
  }
  const channel = nativeChannel;
  if (updateSequence <= channel.updateSequence || acknowledgedEditSequence < channel.editSequence) return;
  channel.updateSequence = updateSequence;
  const restoredState = decodeState(input.state ?? {});
  channel.baseline = encodeState(restoredState);
  native.update(input.program, input.complete, restoredState);
}
window.hanlinOpenUI = {
  update(input) {
    if (current && sequence(input.generation) && input.generation < current.generation) return;
    if (current?.generation !== input.generation) reactStateAcknowledgement = Promise.resolve();
    const policy = input.policy ?? "live";
    if (policy !== "live" && policy !== "localPreview" || policy === "localPreview" && input.target !== "swiftui") {
      native?.dispose();
      native = void 0;
      nativeChannel = void 0;
      mounted?.unmount();
      mounted = void 0;
      reactChannel = void 0;
      current = input;
      report("Local preview supports the bundled native renderer only");
      return;
    }
    if (current && (current.policy ?? "live") !== policy) {
      native?.dispose();
      native = void 0;
      nativeChannel = void 0;
      mounted?.unmount();
      mounted = void 0;
      reactChannel = void 0;
    }
    current = input;
    const key = input.catalogID ?? "openui.original@1";
    const library = libraries[key];
    if (!library) {
      report(`Catalog unavailable: ${key}`);
      return;
    }
    if (input.target === "swiftui") {
      reactChannel = void 0;
      updateNative(input, key, library);
    } else {
      const restoredState = decodeState(input.state ?? {});
      mounted ??= createRoot(document.getElementById("root"));
      flushSync(() => mounted.render(/* @__PURE__ */ jsx2(ThemeProvider, { children: /* @__PURE__ */ jsx2(
        Renderer,
        {
          library,
          response: input.program,
          isStreaming: !input.complete,
          initialState: restoredState,
          onStateUpdate: (state) => stateChanged(state, input.generation),
          onAction: (event) => action2(event, input.generation),
          toolProvider: reactProvider(input, key),
          publishObservability: false
        },
        input.generation
      ) })));
      previousState = restoredState;
    }
  },
  field(id, value, generation, editSequence) {
    const channel = nativeChannel;
    if (!native || !channel || generation !== channel.generation || !sequence(editSequence) || editSequence <= channel.editSequence) return;
    channel.editSequence = editSequence;
    const before = channel.eventSequence;
    native.setField(id, decodeState(value));
    if (before === channel.eventSequence) channel.state(native.lastState, true);
    native.schedule();
  },
  action(id, generation) {
    const channel = nativeChannel;
    if (channel?.generation === generation) native?.act(id).catch((error) => reportNative(channel, error));
  },
  async commit(generation, editSequence) {
    if (!current || current.generation !== generation) throw new Error("Presentation replaced");
    if (current.target === "swiftui") {
      const channel = nativeChannel;
      if (!native || !channel || channel.generation !== generation) throw new Error("Presentation replaced");
      if (channel.editSequence !== editSequence) throw new Error("Native input changed during commit");
      await channel.state(native.lastState, true);
      if (nativeChannel !== channel) throw new Error("Presentation replaced");
      if (channel.editSequence !== editSequence) throw new Error("Native input changed during commit");
    } else {
      flushSync(() => document.activeElement?.blur());
      await reactStateAcknowledgement;
    }
    if (!current || current.generation !== generation) throw new Error("Presentation replaced");
    return { generation, editSequence };
  },
  dispose() {
    native?.dispose();
    native = void 0;
    nativeChannel = void 0;
    reactChannel = void 0;
    current = void 0;
    mounted?.unmount();
  }
};
new ResizeObserver(() => {
  if (current?.target !== "swiftui") post({ kind: "height", height: Math.ceil(document.getElementById("root").getBoundingClientRect().height) }).catch(report);
}).observe(document.getElementById("root"));
post({ kind: "ready" }).catch(report);
