window.__runHanlinHydrationSuite = async function () {
  await window.__hanlinReady;
  const api = window.hanlinOpenUI, p = window.__hanlinProof;
  const field = '$doc_52673724ba4a4069a910b8b88d4b0476_field0';
  const table = 'doc_hydration_table';
  const clone = value => JSON.parse(JSON.stringify(value));
  const rows = value => [{ id: 'row0', values: ['Travel', value] }];
  const tableState = value => ({ [table]: { [table]: { value: rows(value), componentType: 'EditableTable' } } });
  const program = field + ' = ""\nroot = Stack([EditableTable("' + table +
    '", [{type: "text", key: "label", header: "Item"}, {type: "text", key: "value", header: "Value"}], ' +
    '[{id: "row0", values: ["Travel", "25"]}]), TextContent(' + field + ')])';
  let generation = 1, updateSequence = 0;
  const results = [];
  const check = (condition, message, detail) => {
    if (!condition) throw new Error(message + (detail === undefined ? '' : ': ' + JSON.stringify(detail)));
  };
  const frame = () => new Promise(resolve => requestAnimationFrame(resolve));
  const waitFor = async (predicate, message) => {
    const end = performance.now() + 5000;
    while (!predicate()) {
      if (performance.now() >= end) throw new Error('DOM condition not reached: ' + message);
      await frame();
    }
  };
  const record = async (name, operation) => {
    const start = p.messages.length;
    try {
      const detail = await operation();
      results.push({ name, passed: true, detail, messages: clone(p.messages.slice(start)) });
    } catch (error) {
      results.push({ name, passed: false, error: String(error), messages: clone(p.messages.slice(start)) });
    }
  };
  const update = (state, replacement = false, nextProgram = program) => {
    if (replacement) { generation++; updateSequence = 0; }
    p.generation = generation;
    p.state = clone(state);
    api.update({ program: nextProgram, complete: true, target: 'react',
      catalogID: 'openui.original@1', generation, updateSequence: ++updateSequence,
      acknowledgedEditSequence: 0, state: clone(state) });
  };
  const commit = () => api.commit(generation, 0);
  const dataCell = value => [...document.querySelectorAll('.openui-editable-table-display-text')]
    .find(el => el.textContent === value);
  const actualTableValue = () => p.state[table]?.[table]?.value?.[0]?.values?.[1];
  async function editTable(from, to) {
    const cell = dataCell(from);
    check(cell, 'Original table cell missing', from);
    cell.click(); await frame(); cell.click();
    await waitFor(() => document.querySelector('input.openui-editable-table-cell-input'), 'original table input');
    const input = document.querySelector('input.openui-editable-table-cell-input');
    const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
    setter.call(input, to);
    input.dispatchEvent(new Event('input', { bubbles: true }));
    input.dispatchEvent(new Event('change', { bubbles: true }));
    await frame();
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true }));
    await waitFor(() => [...document.querySelectorAll('button')].some(b => b.textContent.trim() === 'Save Changes'),
      'original Save Changes');
    [...document.querySelectorAll('button')].find(b => b.textContent.trim() === 'Save Changes').click();
    await waitFor(() => actualTableValue() === to, 'original table onStateUpdate');
    await commit();
  }

  await record('original packaged first mount restores table and native sibling snapshot', async () => {
    update({ [field]: 'Persisted ans', ...tableState('75') });
    await waitFor(() => dataCell('75'), 'restored table75');
    await commit();
    check(p.state[field] === 'Persisted ans', 'first mount changed sibling', p.state);
    check(actualTableValue() === '75', 'first mount table mismatch', p.state);
    return { field: p.state[field], table: actualTableValue() };
  });

  await record('newest native sibling survives original React hydration and immediate commit', async () => {
    const desired = { [field]: 'Persisted answer', ...tableState('75') };
    update(desired);
    const renderedBeforeReturn = document.body.textContent.includes('Persisted answer');
    await commit(); await frame();
    check(p.state[field] === 'Persisted answer', 'React hydration rolled back native sibling', p.state[field]);
    check(renderedBeforeReturn, 'pinned React hydration effects did not finish inside update');
    return { field: p.state[field], renderedBeforeReturn, table: actualTableValue() };
  });

  await record('burst Hebrew and composed Unicode updates retain the newest sibling', async () => {
    for (const value of ['דוד', 'דוד כהן', 'Cafe\u0301 👩🏽‍💻']) {
      update({ [field]: value, ...tableState('75') });
      await commit();
      check(p.state[field] === value, 'updated sibling changed', p.state[field]);
    }
    return { field: p.state[field] };
  });

  await record('genuine original EditableTable Save Changes still persists its delta', async () => {
    update({ [field]: 'Persisted answer', ...tableState('75') });
    await commit(); await waitFor(() => dataCell('75'), 'table75 before real edit');
    await editTable('75', '80');
    check(p.state[field] === 'Persisted answer', 'table edit changed sibling', p.state[field]);
    check(actualTableValue() === '80', 'table edit was dropped', actualTableValue());
    check(p.actions.some(a => a.event?.type || a.event), 'original Save Changes action absent');
    return { field: p.state[field], table: actualTableValue() };
  });

  await record('explicit native empty-string clear survives table restoration', async () => {
    update({ [field]: '', ...tableState('80') });
    await commit(); await frame();
    check(p.state[field] === '', 'explicit clear was undone', p.state[field]);
    check(actualTableValue() === '80', 'clear changed table', actualTableValue());
    return { field: p.state[field], table: actualTableValue() };
  });

  await record('genuine original table cell clearing is not suppressed', async () => {
    await waitFor(() => dataCell('80'), 'table80 before clear');
    await editTable('80', '');
    check(actualTableValue() === '', 'table clear was dropped', actualTableValue());
    check(p.state[field] === '', 'table clear resurrected native input', p.state[field]);
    return { field: p.state[field], table: actualTableValue() };
  });

  await record('authoritative Undo restores earlier native and table values', async () => {
    update({ [field]: 'Persisted ans', ...tableState('75') }, true);
    await commit(); await waitFor(() => dataCell('75'), 'Undo table75');
    check(p.state[field] === 'Persisted ans', 'Undo field mismatch', p.state[field]);
    check(actualTableValue() === '75', 'Undo table mismatch', actualTableValue());
    return { generation, field: p.state[field], table: actualTableValue() };
  });

  await record('replacement document cannot emit values from the old document', async () => {
    const other = '$doc_other_field0';
    const otherProgram = other + ' = ""\nroot = Stack([Input("other", "Other", "text", null, ' + other + ')])';
    update({ [other]: 'Different document' }, true, otherProgram);
    await commit();
    await waitFor(() => document.querySelector('input')?.value === 'Different document', 'replacement input');
    const input = document.querySelector('input');
    input.focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, 'Changed different document');
    input.dispatchEvent(new Event('input', { bubbles: true }));
    input.dispatchEvent(new Event('change', { bubbles: true }));
    input.blur(); await frame(); await commit();
    check(p.state[other] === 'Changed different document', 'replacement edit not delivered', p.state);
    check(!Object.hasOwn(p.state, field) && !Object.hasOwn(p.state, table),
      'old document state leaked across replacement', p.state);
    return { generation, state: clone(p.state) };
  });

  return {
    suite: 'original-packaged-React-hydration',
    passed: results.every(r => r.passed) && p.errors.length === 0,
    counts: { pass: results.filter(r => r.passed).length, fail: results.filter(r => !r.passed).length, skip: 0 },
    cases: results, runtimeErrors: p.errors,
    scope: 'Actual packaged original renderer in WKWebView; JSON host endpoint models original delta merge; no Simulator/UI acceptance claim'
  };
};
