import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRichDocument, decodeRichDocument, encodeRichDocument, richDocumentLimits, reidentifyRichDocument} from '../rich_document.mjs';

const identity = {appID: 'lorvex', conversationID: '00000000-0000-7000-8000-000000000001', messageID: '00000000-0000-7000-8000-000000000002'};
const source = 'הכנות\n\n```openui-lang renderTarget=swiftui\n$packing = {}\nroot = Stack([CheckBoxGroup("packing", [CheckBoxItem("מסמכים", "", "documents")], null, $packing)])\n```';
const create = more => createRichDocument({...identity, source, plainText: 'הכנות: מסמכים', ...more});
test('portable authoring round-trips original Hanlin catalog and UTF8 prose', () => {
  const doc = create();
  assert.deepEqual(decodeRichDocument(encodeRichDocument(doc), identity), doc);
  const original = JSON.parse(readFileSync(new URL('../../../Packages/HanlinPresentationSDK/Tests/HanlinPresentationKitTests/Fixtures/rich-document-v1.json', import.meta.url), 'utf8'));
  assert.deepEqual(doc.snapshot.profile.catalogs, original.snapshot.profile.catalogs);
  assert.ok(doc.snapshot.profile.catalogs[0].componentNames.includes('EditableTable'));
  assert.deepEqual(doc.snapshot.profile.capabilities, []);
});
test('same identity retains independent control state while never accepting stored grants', () => {
  const prior = create(); prior.snapshot.values.packing = {documents: true};
  prior.snapshot.profile.capabilities = ['untrusted'];
  const changed = create({source: source + '\nעוד טקסט', previousDocument: encodeRichDocument(prior)});
  assert.deepEqual(changed.snapshot.values, {packing: {documents: true}});
  assert.deepEqual(changed.snapshot.profile.capabilities, []);
  changed.snapshot.values.packing.documents = false;
  assert.equal(prior.snapshot.values.packing.documents, true);
});
test('foreign identity and future schema reject without rewriting the supplied document', () => {
  const prior = create(), raw = encodeRichDocument(prior);
  assert.throws(() => create({appID: 'gsd', previousDocument: raw}), /identity_mismatch/);
  assert.equal(encodeRichDocument(prior), raw);
  assert.throws(() => decodeRichDocument('{"schemaVersion":2}'), /unsupported_schema_version/);
  assert.throws(() => create({messageID: 'not-a-uuid'}), /invalid_message_identity/);
});
test('UUID case and JSON dictionary ordering do not change identity or catalog references', () => {
  const expected = {...identity, messageID: 'AAAAAAAA-0000-7000-8000-000000000002'};
  const doc = create({...expected, messageID: expected.messageID.toLowerCase()});
  doc.snapshot.profile.profile.catalogIDs = [{version: 1, id: 'openui.original'}];
  assert.equal(decodeRichDocument(encodeRichDocument(doc), expected).snapshot.identity.messageID, expected.messageID);
});
test('bounds count UTF8 bytes and preserve the callers draft on failure', () => {
  const draft = 'א'.repeat(richDocumentLimits.sourceBytes / 2 + 1);
  assert.throws(() => create({source: draft}), /source_too_large/);
  assert.equal(draft.length, richDocumentLimits.sourceBytes / 2 + 1);
  const doc = create(); doc.snapshot.values.big = 'x'.repeat(richDocumentLimits.stateBytes);
  assert.throws(() => encodeRichDocument(doc), /state_too_large/);
});
test('fence budget respects ordinary examples and actual rich parts', () => {
  const block = '```openui-lang renderTarget=swiftui\nroot = Stack([])\n```';
  assert.throws(() => create({source: Array(129).fill(block).join('\n')}), /too_many_parts/);
  const ordinary = '````markdown\n' + Array(129).fill(block).join('\n') + '\n````';
  assert.equal(create({source: ordinary}).source, ordinary);
});
test('catalog and render target mismatches reject before host mutation', () => {
  const doc = create(); doc.snapshot.profile.profile.catalogIDs = [];
  assert.throws(() => encodeRichDocument(doc), /catalog_mismatch/);
  const other = create(); other.snapshot.profile.renderTargets = ['react'];
  assert.throws(() => encodeRichDocument(other), /unsupported_render_target/);
});
test('explicit same-app recurrence copy receives a separate identity and independent state', () => {
  const previous = create(); previous.snapshot.values.checked = true;
  const next = {...identity, messageID:'00000000-0000-7000-8000-000000000003'};
  const copy = reidentifyRichDocument(previous, next);
  assert.equal(copy.snapshot.identity.messageID, next.messageID);
  copy.snapshot.values.checked = false;
  assert.equal(previous.snapshot.values.checked, true);
  assert.throws(() => reidentifyRichDocument(previous, {...next, appID:'gsd'}), /identity_mismatch/);
});
