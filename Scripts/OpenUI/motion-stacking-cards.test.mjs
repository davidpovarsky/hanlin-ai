import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { NativeRuntime } from './native-runtime.mjs';

// This exercises the actual original evaluator and shared data owner.
// It does not emulate native scrolling or inspect card-stacking pixels.
const output = new URL('./.motion-stacking-cards-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({
  stdin: {
    contents: 'export { motionV3Library } from "./catalogs.jsx"; export { motionStackingCardsProps } from "./motion-v3.jsx";',
    resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    sourcefile: 'motion-stacking-cards-test-entry.mjs', loader: 'js',
  },
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic',
});
await writeFile(output, outputFiles[0].contents);
const { motionV3Library, motionStackingCardsProps } = await import(output.href);
after(() => unlink(output));
const nodes = value => !value || typeof value !== 'object' ? []
  : [...(value.typeName ? [value] : []), ...Object.values(value).flatMap(nodes)];
const settle = async () => { await new Promise(resolve => setImmediate(resolve)); await new Promise(resolve => setImmediate(resolve)); };

function mount(program, { complete = true, policy = 'localPreview', state = {} } = {}) {
  const h = { tree: undefined, state: {}, errors: [], calls: [], events: [] };
  h.runtime = new NativeRuntime({
    library: motionV3Library, policy, allowsPreviewAction: true,
    toolProvider: { callTool: async (...args) => { h.calls.push(args); throw Error('Unexpected tool call'); } },
    onTree: tree => { h.tree = tree; }, onState: next => { h.state = next; },
    onError: error => h.errors.push(error), onAction: event => h.events.push(event),
  });
  h.runtime.update(program, complete, state);
  h.find = (type, label) => nodes(h.tree).find(node => node.typeName === type
    && (label === undefined || node.props.label === label));
  return h;
}

const words = locale => {
  const he = locale === 'he';
  const cards = [
    { id: '\u00e9', title: he ? 'מקור ראשון' : 'First source',
      body: he ? '**טקסט מילולי** — ללא עיצוב Markdown.' : '**Literal text** — no Markdown rendering.' },
    { id: 'e\u0301', title: he ? 'מקור שני' : 'Second source',
      body: '<a href="https://example.invalid">Literal link only</a>' },
    { id: 'third', title: he ? 'מקור שלישי' : 'Third source',
      body: he ? 'כרטיס נוסף לקריאה.' : 'Another card to read.' },
  ];
  return { label: he ? 'כרטיסי מקורות' : 'Source cards', cards,
    updated: [
      { ...cards[1], title: he ? 'כותרת מעודכנת' : 'Updated title', body: he ? 'תוכן מעודכן' : 'Updated body' },
      cards[0],
      { id: 'new-card', title: he ? 'מקור חדש' : 'New source', body: he ? 'תוכן חדש' : 'New body' },
    ] };
};
const programFor = locale => {
  const w = words(locale);
  return [
    '$note = "keep"',
    '$cards = ' + JSON.stringify(w.cards),
    '$height = 240',
    'deck = MotionStackingCards(' + JSON.stringify(w.label) + ',$cards,$height)',
    'change = Button("Set cards",@Set($cards,' + JSON.stringify(w.updated) + '))',
    'reset = Button("Reset cards",@Reset($cards))',
    'changeHeight = Button("Set viewport",@Set($height,320.5))',
    'resetHeight = Button("Reset viewport",@Reset($height))',
    'root = Stack([deck,change,reset,changeHeight,resetHeight])',
  ].join('\n');
};

for (const locale of ['en', 'he']) {
  test('original deck projects literal localized cards with exact stable IDs: ' + locale, async () => {
    const w = words(locale), h = mount(programFor(locale));
    try {
      await settle();
      assert.deepEqual(h.errors, []);
      const deck = h.find('MotionStackingCards');
      assert.ok(deck); assert.equal(deck.enabled, true);
      assert.equal(deck.props.label, w.label);
      assert.deepEqual(deck.props.cards, w.cards);
      assert.equal(deck.props.height, 240);
      assert.notEqual(deck.props.cards[0].id, deck.props.cards[1].id);
      assert.equal(deck.props.cards[0].id.normalize('NFC'), deck.props.cards[1].id.normalize('NFC'),
        'Canonically equivalent but byte-distinct IDs must both survive unchanged');
      for (const key of ['name', 'value', 'currentValue', 'selectedID', 'hasAction']) {
        assert.equal(deck.props[key], undefined, key + ' must not create a deck-owned field/action');
      }
      assert.deepEqual(h.runtime.store.getSnapshot().$cards, w.cards);
      assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
      assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  });
}

test('original Set, Reset and hydration update card text, membership, order and viewport', async () => {
  const program = programFor('he'), w = words('he'), h = mount(program);
  try {
    await settle();
    const deckID = h.find('MotionStackingCards').id;
    await h.runtime.act(h.find('Button', 'Set cards').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$cards, w.updated);
    assert.deepEqual(h.find('MotionStackingCards').props.cards, w.updated);
    assert.equal(h.find('MotionStackingCards').id, deckID);
    assert.deepEqual(h.find('MotionStackingCards').props.cards.map(card => card.id),
      ['e\u0301', '\u00e9', 'new-card']);
    await h.runtime.act(h.find('Button', 'Set viewport').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$height, 320.5);
    assert.equal(h.find('MotionStackingCards').props.height, 320.5);
    const saved = structuredClone(h.runtime.store.getSnapshot());
    await h.runtime.act(h.find('Button', 'Reset cards').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$cards, w.cards);
    assert.deepEqual(h.find('MotionStackingCards').props.cards, w.cards);
    await h.runtime.act(h.find('Button', 'Reset viewport').id); await settle();
    assert.equal(h.runtime.store.getSnapshot().$height, 240);
    assert.equal(h.find('MotionStackingCards').props.height, 240);
    h.runtime.update(program, true, saved); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot().$cards, w.updated);
    assert.deepEqual(h.find('MotionStackingCards').props.cards, w.updated);
    assert.equal(h.runtime.store.getSnapshot().$height, 320.5);
    assert.equal(h.find('MotionStackingCards').props.height, 320.5);
    assert.equal(h.find('MotionStackingCards').id, deckID);
    assert.equal(h.runtime.store.getSnapshot().$note, 'keep');
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('the scrollable deck acquires no implicit selection field or host action', async () => {
  for (const policy of ['localPreview', 'live']) {
    const h = mount(programFor('en'), { policy });
    try {
      await settle();
      const deck = h.find('MotionStackingCards'), before = structuredClone(h.runtime.store.getSnapshot());
      assert.ok(deck);
      h.runtime.setField(deck.id, 'third'); await settle();
      await h.runtime.act(deck.id); await settle();
      assert.deepEqual(h.runtime.store.getSnapshot(), before);
      assert.deepEqual(h.find('MotionStackingCards').props.cards, words('en').cards);
      assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
    } finally { h.runtime.dispose(); }
  }
});

test('streaming retains original card data without admitting control edits', async () => {
  const h = mount(programFor('he'), { complete: false });
  try {
    await settle();
    const deck = h.find('MotionStackingCards');
    assert.ok(deck); assert.equal(deck.enabled, false);
    assert.deepEqual(deck.props.cards, words('he').cards);
    const before = structuredClone(h.runtime.store.getSnapshot());
    h.runtime.setField(deck.id, 'third');
    await h.runtime.act(deck.id);
    await h.runtime.act(h.find('Button', 'Set cards').id); await settle();
    assert.deepEqual(h.runtime.store.getSnapshot(), before);
    assert.deepEqual(h.find('MotionStackingCards').props.cards, words('he').cards);
    assert.deepEqual(h.errors, []); assert.deepEqual(h.calls, []); assert.deepEqual(h.events, []);
  } finally { h.runtime.dispose(); }
});

test('registered production schema bounds actual card inputs and rejects duplicate IDs', () => {
  const card = { id: 'one', title: 'First', body: 'Literal **text**' };
  const valid = { label: 'Cards', cards: [card] };
  assert.equal(motionStackingCardsProps.safeParse(valid).success, true);
  assert.equal(motionStackingCardsProps.safeParse({ ...valid, height: 240.5 }).success, true);
  assert.equal(motionStackingCardsProps.safeParse({ label: '🙂'.repeat(80), height: 480,
    cards: [{ id: '🙂'.repeat(40), title: '🙂'.repeat(80), body: '🙂'.repeat(500) }] }).success, true);
  assert.equal(motionStackingCardsProps.safeParse({ label: 'A', height: 120,
    cards: Array.from({ length: 12 }, (_, i) => ({ id: 'card-' + i, title: 'A'.repeat(160), body: 'A'.repeat(1000) })) }).success, true);
  const distinct = [{ ...card, id: '\u00e9' }, { ...card, id: 'e\u0301' }];
  assert.equal(motionStackingCardsProps.safeParse({ ...valid, cards: distinct }).success, true);
  for (const [index, bad] of [
    { ...valid, label: '' }, { ...valid, label: '🙂'.repeat(81) },
    { ...valid, cards: [] },
    { ...valid, cards: Array.from({ length: 13 }, (_, i) => ({ ...card, id: 'card-' + i })) },
    { ...valid, cards: [card, { ...card, title: 'Duplicate exact ID' }] },
    { ...valid, cards: [null] }, { ...valid, cards: ['plain string'] }, { ...valid, cards: [4] },
    { ...valid, cards: [{ title: 'Missing ID', body: 'Body' }] },
    { ...valid, cards: [{ ...card, id: '' }] },
    { ...valid, cards: [{ ...card, id: '🙂'.repeat(41) }] },
    { ...valid, cards: [{ ...card, title: '' }] },
    { ...valid, cards: [{ ...card, title: '🙂'.repeat(81) }] },
    { ...valid, cards: [{ ...card, body: '' }] },
    { ...valid, cards: [{ ...card, body: '🙂'.repeat(501) }] },
    { ...valid, cards: [{ ...card, body: { text: 'Not plain text' } }] },
    ...[119, 481, NaN, Infinity, -Infinity, '240'].map(height => ({ ...valid, height })),
  ].entries()) {
    assert.equal(motionStackingCardsProps.safeParse(bad).success, false,
      'Invalid schema fixture ' + index + ': ' + JSON.stringify(bad));
  }
  const parsed = motionStackingCardsProps.parse({ ...valid, selectedID: 'one', action: 'unregistered',
    cards: [{ ...card, action: 'unregistered' }] });
  assert.deepEqual(parsed, valid, 'Undeclared selection/action props must not enter the registered deck');
});
