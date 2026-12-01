import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRichDocument, decodeRichDocument, encodeRichDocument, richDocumentLimits, reidentifyRichDocument, projectRichDocumentState} from '../rich_document.mjs';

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


test('human fallback replaces current-value suffix across edits and reopening without technical IDs', () => {
  const first = create({plainText: 'רשימה'});
  const values = {$name:'משה', grid:{componentType:'EditableTable',value:[{id:'internal_row_01',values:['Passport','2']} ]}};
  const projected = projectRichDocumentState(first, values);
  assert.equal(projected.plainText, 'רשימה\nמשה\nPassport · 2');
  assert.equal(projected.plainText.includes('internal_row_01'), false);
  assert.equal(projected.plainText.includes('EditableTable'), false);
  const reopened = decodeRichDocument(encodeRichDocument(projected));
  const updated = projectRichDocumentState(reopened, {...values,$name:'דוד'});
  assert.equal(updated.plainText, 'רשימה\nדוד\nPassport · 2');
  assert.deepEqual(updated.snapshot.values, {...values,$name:'דוד'});
  assert.equal(updated.source, first.source);
  assert.deepEqual(projectRichDocumentState(updated), updated);
  assert.throws(() => projectRichDocumentState({schemaVersion:99}), /unsupported_schema_version/);
});
test('fallback truncation is Unicode-safe while full source and state stay intact', () => {
  const initial = create({source:'x'.repeat(10000),plainText:'Notes'});
  const value = 'אב"'.repeat(9000);
  const projected = projectRichDocumentState(initial, {$long:value});
  assert.ok(projected.plainText.endsWith('…'));
  assert.ok(Buffer.byteLength(projected.plainText)<=richDocumentLimits.plainTextBytes);
  assert.ok(Buffer.byteLength(encodeRichDocument(projected))<=richDocumentLimits.documentBytes);
  assert.equal(projected.snapshot.values.$long,value);
  assert.equal(projected.source,initial.source);
  assert.equal(projected.plainText.includes('�'),false);
});
test('fallback UTF8 boundaries reject damaged projections', () => {
  const doc=create({plainText:'שלום'});doc.plainTextBaseBytes=1;
  assert.throws(()=>encodeRichDocument(doc),/invalid_plain_text_boundary/);
});
if (process.env.HANLIN_RICH_PROJECTION_OUTPUT) {
  test('actual Swift projected document reopens through the original portable helper unchanged',()=>{
    const raw=readFileSync(process.env.HANLIN_RICH_PROJECTION_OUTPUT,'utf8');
    const document=decodeRichDocument(raw);
    assert.equal(document.plainText,'רשימה\nדוד\nPassport · 2');
    assert.deepEqual(projectRichDocumentState(document),document);
  });
}
