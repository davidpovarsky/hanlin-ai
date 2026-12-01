(() => {
  const clone = value => JSON.parse(JSON.stringify(value));
  const same = (a, b) => {
    if (a === b) return true;
    if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false;
    if (Array.isArray(a) !== Array.isArray(b)) return false;
    const ak = Object.keys(a), bk = Object.keys(b);
    return ak.length === bk.length && ak.every(k => Object.hasOwn(b, k) && same(a[k], b[k]));
  };
  let ready;
  window.__hanlinReady = new Promise(resolve => { ready = resolve; });
  window.__hanlinProof = { state: {}, generation: 1, messages: [], actions: [], errors: [] };
  // The real WKScriptMessageHandlerWithReply endpoint forwards bridge events
  // here; the packaged runtime and window.webkit stay unchanged.
  window.__receiveHanlinProofMessage = function (body) {
    const p = window.__hanlinProof;
    p.messages.push(clone(body));
    if (body.kind === 'ready') ready();
    if (body.kind === 'error') p.errors.push(clone(body));
    if (body.kind === 'action') p.actions.push(clone(body));
    if (body.kind === 'state' && body.generation === p.generation) {
      // Exact MessageOpenUIStateStore renderer-delta rules, represented in JSON.
      for (const [key, value] of Object.entries(body.state)) {
        if (same(value, body.previous[key])) continue;
        if (!key.startsWith('$') && value && typeof value === 'object' &&
            !Array.isArray(value) && !Object.hasOwn(value, 'componentType')) {
          const fields = { ...(p.state[key] ?? {}) }, old = body.previous[key] ?? {};
          for (const [field, fieldValue] of Object.entries(value))
            if (!same(fieldValue, old[field])) fields[field] = clone(fieldValue);
          p.state[key] = fields;
        } else p.state[key] = clone(value);
      }
    }
    return null;
  };
})();
