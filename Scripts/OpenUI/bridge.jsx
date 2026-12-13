import React from 'react';
import { createRoot } from 'react-dom/client';
import { flushSync } from 'react-dom';
import { Renderer } from '@openuidev/react-lang';
import { ThemeProvider } from '@openuidev/react-ui';
import { libraries } from './catalogs.jsx';
import { NativeRuntime } from './native-runtime.mjs';
import { encodeState, decodeState } from './state-wire.mjs';
import { createHostToolProviders } from './tool-wire.mjs';
import '@openuidev/react-ui/index.css';
import './bridge.css';

const post = body => window.webkit.messageHandlers.hanlinOpenUI.postMessage(body);
const report = message => post({ kind: 'error', message: String(message) }).catch(() => {});
let mounted, native, libraryKey;
let previousState = {};
let current;
let nativeChannel;
let reactChannel;
let reactStateAcknowledgement = Promise.resolve();
// UI arguments remain normalized JSON; the original Host provenance checks apply.
const plainJSON = value => JSON.parse(JSON.stringify(value));
function reactProvider(input, key) {
  if (!reactChannel || reactChannel.generation !== input.generation || reactChannel.key !== key) {
    const channel = { generation: input.generation, key };
    reactChannel = channel;
    const { reactToolProvider } = createHostToolProviders(post, {
      generation: channel.generation,
      isCurrent: () => reactChannel === channel && current?.generation === channel.generation &&
        current?.target === 'react' && (current?.policy ?? 'live') === 'live',
    });
    channel.provider = reactToolProvider;
  }
  return reactChannel.provider;
}
function stateChanged(state, generation, previous = previousState) {
  if (current?.generation !== generation) return;
  const before = encodeState(previous); previousState = state;
  const encoded = encodeState(state);
  if (JSON.stringify(before) !== JSON.stringify(encoded)) {
    reactStateAcknowledgement = post({ kind: 'state', generation, state: encoded, previous: before });
    reactStateAcknowledgement.catch(error => { if (current?.generation === generation) report(error); });
  }
}
async function action(event, generation) {
  await reactStateAcknowledgement;
  if (current?.generation !== generation) return Promise.reject(new Error('Presentation replaced'));
  return post({ kind: 'action', generation, event: plainJSON(event) });
}

// A host snapshot is an acknowledgement of native edits, not permission to
// restore a prefix while newer keystrokes are still crossing the WK bridge.
// A new generation is an intentional source/state-store replacement (including
// Undo/reset). Old commands and callbacks never cross that boundary.
const sequence = value => Number.isSafeInteger(value) && value >= 0;
function reportNative(channel, message) {
  if (nativeChannel !== channel) return;
  post({ kind: 'error', message: String(message), generation: channel.generation }).catch(() => {});
}
function updateNative(input, key, library) {
  const { generation, updateSequence, acknowledgedEditSequence } = input;
  const policy = input.policy ?? 'live';
  const allowsPreviewAction = input.allowsPreviewAction === true;
  if (![generation, updateSequence, acknowledgedEditSequence].every(sequence)) {
    report('Invalid native bridge sequence'); return;
  }
  if (nativeChannel && generation < nativeChannel.generation) return;
  if (!native || !nativeChannel || generation !== nativeChannel.generation || libraryKey !== key ||
      nativeChannel.policy !== policy || nativeChannel.allowsPreviewAction !== allowsPreviewAction) {
    native?.dispose();
    const channel = { generation, policy, allowsPreviewAction,
      updateSequence: 0, editSequence: 0, eventSequence: 0, baseline: {} };
    nativeChannel = channel;
    const emit = body => {
      if (nativeChannel !== channel) return Promise.reject(new Error('Presentation replaced'));
      return post({ ...body, generation, editSequence: channel.editSequence, eventSequence: ++channel.eventSequence });
    };
    channel.state = (state, force = false) => {
      if (nativeChannel !== channel) return Promise.reject(new Error('Presentation replaced'));
      const encoded = encodeState(state);
      if (force || JSON.stringify(encoded) !== JSON.stringify(channel.baseline)) {
        const acknowledgement = emit({ kind: 'state', state: encoded, previous: channel.baseline });
        acknowledgement.catch(error => reportNative(channel, error));
        return acknowledgement;
      }
      return Promise.resolve(null);
    };
    const { nativeToolProvider } = createHostToolProviders(emit, {
      generation,
      isCurrent: () => nativeChannel === channel && current?.generation === generation &&
        current?.target === 'swiftui' && (current?.policy ?? 'live') === channel.policy,
    });
    native = new NativeRuntime({ library, toolProvider: nativeToolProvider, policy, allowsPreviewAction,
      onTree: (tree, status) => { if (nativeChannel === channel) emit({
        kind: 'tree', tree: encodeState(tree), updateSequence: channel.updateSequence,
        complete: status.complete, valid: status.valid, readOnly: status.readOnly,
      }).catch(error => reportNative(channel, error)); },
      onState: state => channel.state(state),
      onAction: async event => {
        await channel.state(native.lastState, true);
        if (nativeChannel !== channel) throw new Error('Presentation replaced');
        return emit({ kind: 'action', event: plainJSON(event) });
      },
      onError: message => reportNative(channel, message) });
    libraryKey = key;
  }
  const channel = nativeChannel;
  if (updateSequence <= channel.updateSequence || acknowledgedEditSequence < channel.editSequence) return;
  channel.updateSequence = updateSequence;
  const restoredState = decodeState(input.state ?? {});
  // Keep the last host-applied baseline until its acknowledgement arrives.
  // The newest burst snapshot therefore still contains every unacknowledged
  // field change if older callbacks are superseded on the native side.
  channel.baseline = encodeState(restoredState);
  native.update(input.program, input.complete, restoredState);
}

window.hanlinOpenUI = {
  update(input) {
    if (current && sequence(input.generation) && input.generation < current.generation) return;
    if (current?.generation !== input.generation) reactStateAcknowledgement = Promise.resolve();
    const policy = input.policy ?? 'live';
    if (policy !== 'live' && policy !== 'localPreview' ||
        policy === 'localPreview' && input.target !== 'swiftui') {
      native?.dispose(); native = undefined; nativeChannel = undefined;
      mounted?.unmount(); mounted = undefined; reactChannel = undefined;
      current = input;
      report('Local preview supports the bundled native renderer only'); return;
    }
    if (current && (current.policy ?? 'live') !== policy) {
      native?.dispose(); native = undefined; nativeChannel = undefined;
      mounted?.unmount(); mounted = undefined; reactChannel = undefined;
    }
    current = input;
    const key = input.catalogID ?? 'openui.original@1';
    const library = libraries[key];
    if (!library) { report(`Catalog unavailable: ${key}`); return; }
    if ((key === 'hanlin.motion@1' || key === 'hanlin.motion@2') && input.target !== 'swiftui') {
      native?.dispose(); native = undefined; nativeChannel = undefined;
      mounted?.unmount(); mounted = undefined; reactChannel = undefined;
      report('The Motion catalog requires its original native SwiftUI components'); return;
    }
    if (input.target === 'swiftui') {
      reactChannel = undefined;
      updateNative(input, key, library);
    } else {
      const restoredState = decodeState(input.state ?? {});
      mounted ??= createRoot(document.getElementById('root'));
      // The original Renderer restores ordinary form keys before its $bindings.
      // Finish that hydration against the prior renderer baseline before a newer
      // shared host snapshot becomes the baseline for subsequent user changes.
      flushSync(() => mounted.render(<ThemeProvider><Renderer key={input.generation} library={library} response={input.program} isStreaming={!input.complete}
        initialState={restoredState} onStateUpdate={state => stateChanged(state, input.generation)}
        onAction={event => action(event, input.generation)}
        toolProvider={reactProvider(input, key)} publishObservability={false} /></ThemeProvider>));
      previousState = restoredState;
    }
  },
  field(id, value, generation, editSequence) {
    const channel = nativeChannel;
    if (!native || !channel || generation !== channel.generation ||
        !sequence(editSequence) || editSequence <= channel.editSequence) return;
    channel.editSequence = editSequence;
    const before = channel.eventSequence;
    native.setField(id, decodeState(value));
    // Equal-value edits also need an acknowledgement; otherwise the native
    // control would retain a pending value indefinitely.
    if (before === channel.eventSequence) channel.state(native.lastState, true);
    native.schedule();
  },
  action(id, generation) {
    const channel = nativeChannel;
    if (channel?.generation === generation) native?.act(id).catch(error => reportNative(channel, error));
  },
  async commit(generation, editSequence, validateForms = false) {
    if (!current || current.generation !== generation) throw new Error('Presentation replaced');
    // null explicitly means this renderer cannot validate native Form rules.
    // Ordinary ACK-only callers retain their original reply and behavior.
    let formsValid = null;
    if (current.target === 'swiftui') {
      const channel = nativeChannel;
      if (!native || !channel || channel.generation !== generation) throw new Error('Presentation replaced');
      if (channel.editSequence !== editSequence) throw new Error('Native input changed during commit');
      // The reply resolves only after the native state store and the document's
      // synchronous onChange have accepted the full original-interpreter value.
      const acknowledgedState = validateForms ? JSON.stringify(encodeState(native.lastState)) : null;
      await channel.state(native.lastState, true);
      if (nativeChannel !== channel) throw new Error('Presentation replaced');
      if (channel.editSequence !== editSequence) throw new Error('Native input changed during commit');
      if (validateForms) {
        // Local Set/Reset or host updates can change state without a native edit
        // sequence. Rules must describe the same state that crossed this ACK.
        if (JSON.stringify(encodeState(native.lastState)) !== acknowledgedState) throw new Error('Form state changed during commit');
        formsValid = native.validateFormRules();
        if (JSON.stringify(encodeState(native.lastState)) !== acknowledgedState) throw new Error('Form state changed during commit');
      }
    } else {
      // An explicit external save boundary is a supported React integration
      // point. Blur uses the original component's editing behavior; no action
      // button, canonical mutation or second table implementation is invoked.
      flushSync(() => document.activeElement?.blur());
      await reactStateAcknowledgement;
    }
    if (!current || current.generation !== generation) throw new Error('Presentation replaced');
    return validateForms ? { generation, editSequence, formsValid } : { generation, editSequence };
  },
  dispose() { native?.dispose(); native = undefined; nativeChannel = undefined; reactChannel = undefined; current = undefined; mounted?.unmount(); },
};
new ResizeObserver(() => {
  // Initial layout can arrive before document admission or after disposal. Only
  // an active original React renderer owns a height message or its late reply.
  const channel = reactChannel;
  if (!channel || !sequence(channel.generation) || current?.target !== 'react' ||
      current.generation !== channel.generation) return;
  post({ kind: 'height', generation: channel.generation,
    height: Math.ceil(document.getElementById('root').getBoundingClientRect().height) }).catch(error => {
    if (reactChannel !== channel || current?.target !== 'react' || current.generation !== channel.generation) return;
    post({ kind: 'error', generation: channel.generation, message: String(error) }).catch(() => {});
  });
}).observe(document.getElementById('root'));
post({ kind: 'ready' }).catch(report);
