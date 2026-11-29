import React from 'react';
import { createRoot } from 'react-dom/client';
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
// UI arguments remain normalized JSON; the original Host provenance checks apply.
const plainJSON = value => JSON.parse(JSON.stringify(value));
const { reactToolProvider } = createHostToolProviders(post);
function stateChanged(state, previous = previousState) {
  const before = encodeState(previous); previousState = state;
  const encoded = encodeState(state);
  if (JSON.stringify(before) !== JSON.stringify(encoded)) post({ kind: 'state', state: encoded, previous: before }).catch(report);
}
function action(event) { return post({ kind: 'action', event: plainJSON(event) }); }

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
  if (![generation, updateSequence, acknowledgedEditSequence].every(sequence)) {
    report('Invalid native bridge sequence'); return;
  }
  if (nativeChannel && generation < nativeChannel.generation) return;
  if (!native || !nativeChannel || generation !== nativeChannel.generation || libraryKey !== key) {
    native?.dispose();
    const channel = { generation, updateSequence: 0, editSequence: 0, eventSequence: 0, baseline: {} };
    nativeChannel = channel;
    const emit = body => {
      if (nativeChannel !== channel) return Promise.reject(new Error('Presentation replaced'));
      return post({ ...body, generation, editSequence: channel.editSequence, eventSequence: ++channel.eventSequence });
    };
    channel.state = (state, force = false) => {
      if (nativeChannel !== channel) return;
      const encoded = encodeState(state);
      if (force || JSON.stringify(encoded) !== JSON.stringify(channel.baseline)) {
        emit({ kind: 'state', state: encoded, previous: channel.baseline }).catch(error => reportNative(channel, error));
      }
    };
    const { nativeToolProvider } = createHostToolProviders(emit);
    native = new NativeRuntime({ library, toolProvider: nativeToolProvider,
      onTree: tree => { if (nativeChannel === channel) emit({ kind: 'tree', tree: encodeState(tree) }).catch(error => reportNative(channel, error)); },
      onState: state => channel.state(state),
      onAction: event => emit({ kind: 'action', event: plainJSON(event) }),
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
    current = input;
    const key = input.catalogID ?? 'openui.original@1';
    const library = libraries[key];
    if (!library) { report(`Catalog unavailable: ${key}`); return; }
    if (input.target === 'swiftui') {
      updateNative(input, key, library);
    } else {
      const restoredState = decodeState(input.state ?? {});
      previousState = restoredState;
      mounted ??= createRoot(document.getElementById('root'));
      mounted.render(<ThemeProvider><Renderer library={library} response={input.program} isStreaming={!input.complete}
        initialState={restoredState} onStateUpdate={stateChanged} onAction={action}
        toolProvider={reactToolProvider} publishObservability={false} /></ThemeProvider>);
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
  dispose() { native?.dispose(); native = undefined; nativeChannel = undefined; mounted?.unmount(); },
};
new ResizeObserver(() => {
  if (current?.target !== 'swiftui') post({ kind: 'height', height: Math.ceil(document.getElementById('root').getBoundingClientRect().height) }).catch(report);
}).observe(document.getElementById('root'));
post({ kind: 'ready' }).catch(report);
