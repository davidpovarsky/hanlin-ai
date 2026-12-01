// Portable authoring contract for HanlinRichDocument. Rendering and OpenUI
// evaluation remain exclusively in the original Hanlin presentation runtime.
import {readFileSync} from 'node:fs';

export const richDocumentLimits = Object.freeze({
  sourceBytes: 64 * 1024, plainTextBytes: 64 * 1024,
  stateBytes: 64 * 1024, documentBytes: 128 * 1024, parts: 128
});
const template = JSON.parse(readFileSync(new URL('./Fixtures/RichDocument/catalog-template.json', import.meta.url), 'utf8'));
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const bytes = value => Buffer.byteLength(value, 'utf8');
const clone = value => JSON.parse(JSON.stringify(value));

export function richDocumentCatalog() {
  return {catalogs: clone(template.catalogs), renderTargets: [...template.renderTargets], limits: {...richDocumentLimits}};
}

export class RichDocumentError extends Error {
  constructor(code) { super(code); this.name = 'RichDocumentError'; this.code = code; }
}
const require = (condition, code) => { if (!condition) throw new RichDocumentError(code); };

export function richDocumentIdentity({appID, conversationID, messageID}) {
  require(typeof appID === 'string' && appID.length > 0 && bytes(appID) <= 160, 'invalid_app_identity');
  require(typeof conversationID === 'string' && uuid.test(conversationID), 'invalid_conversation_identity');
  require(typeof messageID === 'string' && uuid.test(messageID), 'invalid_message_identity');
  return {appID, conversationID: conversationID.toUpperCase(), messageID: messageID.toUpperCase()};
}

function sameIdentity(lhs, rhs) {
  const a = richDocumentIdentity(lhs), b = richDocumentIdentity(rhs);
  return a.appID === b.appID && a.conversationID === b.conversationID && a.messageID === b.messageID;
}

// This counts the original inline fence framing, without interpreting its DSL.
// Ordinary fenced examples stay prose, including examples containing OpenUI.
function partTargets(source) {
  const targets = [];
  let markdown = '', target = null, fenceLength = 0, ordinaryCharacter = null, ordinaryLength = 0;
  const lines = source.split('\n');
  for (const [index, line] of lines.entries()) {
    const original = line + (index < lines.length - 1 ? '\n' : '');
    const indentation = line.match(/^ */)[0].length;
    const trimmed = line.slice(indentation);
    const ticks = trimmed.match(/^`*/)[0].length, tildes = trimmed.match(/^~*/)[0].length;
    if (target !== null) {
      if (indentation <= 3 && ticks >= fenceLength && trimmed.slice(ticks).trim() === '') {
        targets.push(target); target = null; fenceLength = 0;
      }
      continue;
    }
    if (ordinaryCharacter !== null) {
      markdown += original;
      const count = ordinaryCharacter === '`' ? ticks : tildes;
      if (indentation <= 3 && count >= ordinaryLength && trimmed.slice(count).trim() === '') ordinaryCharacter = null;
      continue;
    }
    if (indentation <= 3 && ticks >= 3) {
      const words = trimmed.slice(ticks).trim().split(/\s+/);
      if (words[0] === 'openui-lang') {
        if (markdown !== '') { targets.push('markdown'); markdown = ''; }
        target = words.includes('renderTarget=swiftui') ? 'swiftui' : 'react'; fenceLength = ticks;
        continue;
      }
      ordinaryCharacter = '`'; ordinaryLength = ticks;
    } else if (indentation <= 3 && tildes >= 3) { ordinaryCharacter = '~'; ordinaryLength = tildes; }
    markdown += original;
  }
  if (target !== null) targets.push(target);
  if (markdown !== '') targets.push('markdown');
  return targets;
}

function validate(document, expectedIdentity) {
  require(object(document), 'invalid_document');
  // Preserve callers' ability to distinguish future formats from corrupt v1.
  require(document.schemaVersion === 1, 'unsupported_schema_version');
  for (const [field, limit] of [['source', richDocumentLimits.sourceBytes], ['plainText', richDocumentLimits.plainTextBytes]]) {
    require(typeof document[field] === 'string', 'invalid_' + field);
    require(bytes(document[field]) <= limit, field + '_too_large');
  }
  if (document.plainTextBaseBytes !== undefined && document.plainTextBaseBytes !== null) {
    const boundary = document.plainTextBaseBytes, buffer = Buffer.from(document.plainText, 'utf8');
    require(Number.isInteger(boundary) && boundary >= 0 && boundary <= buffer.length, 'invalid_plain_text_boundary');
    const prefix = buffer.subarray(0, boundary), decoded = prefix.toString('utf8');
    require(Buffer.compare(Buffer.from(decoded, 'utf8'), prefix) === 0, 'invalid_plain_text_boundary');
  }
  const snapshot = document.snapshot;
  require(object(snapshot) && object(snapshot.identity) && object(snapshot.profile), 'invalid_snapshot');
  const identity = richDocumentIdentity(snapshot.identity);
  if (expectedIdentity) require(sameIdentity(identity, expectedIdentity), 'identity_mismatch');
  const profile = snapshot.profile;
  require(profile.appID === identity.appID && object(profile.profile), 'profile_identity_mismatch');
  require(Array.isArray(profile.catalogs) && Array.isArray(profile.profile.catalogIDs), 'invalid_catalogs');
  const refs = profile.catalogs.map(catalog => catalog.reference);
  require(refs.length > 0 && refs.every(reference => object(reference) && typeof reference.id === 'string' && Number.isInteger(reference.version)), 'invalid_catalogs');
  require(refs.length === profile.profile.catalogIDs.length && refs.every((ref, i) =>
    ref.id === profile.profile.catalogIDs[i]?.id && ref.version === profile.profile.catalogIDs[i]?.version), 'catalog_mismatch');
  require(Array.isArray(profile.renderTargets) && profile.renderTargets.length > 0 && profile.renderTargets.every(t => ['react', 'swiftui'].includes(t)), 'invalid_render_targets');
  require(object(snapshot.values) && Array.isArray(snapshot.expandedActivityIDs) && snapshot.expandedActivityIDs.every(id => typeof id === 'string'), 'invalid_state');
  require(bytes(JSON.stringify({values: snapshot.values, expandedActivityIDs: snapshot.expandedActivityIDs})) <= richDocumentLimits.stateBytes, 'state_too_large');
  const targets = partTargets(document.source);
  require(targets.length <= richDocumentLimits.parts, 'too_many_parts');
  require(targets.every(target => target === 'markdown' || profile.renderTargets.includes(target)), 'unsupported_render_target');
  require(bytes(JSON.stringify(document)) <= richDocumentLimits.documentBytes, 'document_too_large');
  return document;
}

export function decodeRichDocument(raw, expectedIdentity) {
  require(typeof raw === 'string', 'invalid_document_json');
  require(bytes(raw) <= richDocumentLimits.documentBytes, 'document_too_large');
  let value;
  try { value = JSON.parse(raw); } catch { throw new RichDocumentError('invalid_document_json'); }
  return validate(value, expectedIdentity);
}

export function encodeRichDocument(document, expectedIdentity) {
  return JSON.stringify(validate(document, expectedIdentity));
}

// Explicit host operation for duplicating/recurring records in the same app.
export function reidentifyRichDocument(raw, expectedIdentity) {
  const document = typeof raw === 'string' ? decodeRichDocument(raw) : clone(validate(raw));
  const identity = richDocumentIdentity(expectedIdentity);
  require(document.snapshot.identity.appID === identity.appID, 'identity_mismatch');
  document.snapshot.identity = identity;
  document.snapshot.profile.appID = identity.appID;
  return validate(document, identity);
}

export function createRichDocument({appID, conversationID, messageID, source, plainText, previousDocument = null}) {
  const identity = richDocumentIdentity({appID, conversationID, messageID});
  let prior = null;
  if (previousDocument !== null && previousDocument !== '') {
    prior = typeof previousDocument === 'string'
      ? decodeRichDocument(previousDocument, identity) : validate(previousDocument, identity);
  }
  const profile = clone(template);
  profile.appID = appID;
  // Stored content never confers authority. Hosts decide their available actions.
  profile.capabilities = []; profile.profile.capabilities = [];
  const document = {schemaVersion: 1, source, plainText, snapshot: {
    identity, profile, values: clone(prior?.snapshot.values ?? {}),
    expandedActivityIDs: clone(prior?.snapshot.expandedActivityIDs ?? [])
  }};
  return projectRichDocumentState(validate(document, identity));
}


// A bounded fallback from original typed field state, not a DSL interpreter or
// another component renderer. The generated suffix is replaced after reopening.
function humanValue(value, depth = 0) {
  if (depth >= 12 || value === null || typeof value === 'boolean') return '';
  if (typeof value === 'string') return value.trim();
  if (typeof value === 'number') return Number.isFinite(value) ? JSON.stringify(value) : '';
  if (Array.isArray(value)) return value.slice(0, 256).map(v => humanValue(v, depth + 1)).filter(Boolean).join(' · ');
  if (!object(value)) return '';
  if (value.componentType !== undefined && Object.hasOwn(value, 'value')) return humanValue(value.value, depth + 1);
  if (typeof value.__hanlinOpenUIDate === 'string') return value.__hanlinOpenUIDate;
  return Object.keys(value).sort().filter(k => k !== 'id' && k !== 'componentType' && !k.startsWith('__hanlin'))
    .slice(0, 256).map(k => humanValue(value[k], depth + 1)).filter(Boolean).join(' · ');
}
function fittingText(value, rawBudget, jsonBudget) {
  if (rawBudget <= 0 || jsonBudget <= 0) return '';
  if (bytes(value) <= rawBudget && bytes(JSON.stringify(value)) - 2 <= jsonBudget) return value;
  if (rawBudget < 3 || jsonBudget < 3) return '';
  let result = '', raw = 0, encoded = 0;
  for (const scalar of value) {
    const nextRaw = bytes(scalar), nextJSON = bytes(JSON.stringify(scalar)) - 2;
    if (raw + nextRaw + 3 > rawBudget || encoded + nextJSON + 3 > jsonBudget) break;
    result += scalar; raw += nextRaw; encoded += nextJSON;
  }
  return result + '…';
}
export function projectRichDocumentState(document, values) {
  validate(document);
  const next = clone(document);
  next.snapshot.values = clone(values === undefined ? document.snapshot.values : values);
  const base = document.plainTextBaseBytes == null ? document.plainText
    : Buffer.from(document.plainText, 'utf8').subarray(0, document.plainTextBaseBytes).toString('utf8');
  next.plainText = base;
  delete next.plainTextBaseBytes;
  // Validate source/state before projection. They are never trimmed for a summary.
  validate(next);
  next.plainTextBaseBytes = bytes(base);
  const baseSize = bytes(JSON.stringify(next));
  if (baseSize > richDocumentLimits.documentBytes) {
    delete next.plainTextBaseBytes;
    return validate(next);
  }
  let rawBudget = richDocumentLimits.plainTextBytes - bytes(base);
  let jsonBudget = richDocumentLimits.documentBytes - baseSize;
  const seen = new Set();
  for (const key of Object.keys(next.snapshot.values).sort().slice(0, 256)) {
    const fragment = humanValue(next.snapshot.values[key]);
    if (!fragment || seen.has(fragment) || base.includes(fragment)) continue;
    seen.add(fragment);
    const separator = next.plainText ? '\n' : '';
    const fitted = fittingText(fragment, rawBudget - bytes(separator), jsonBudget - (separator ? 2 : 0));
    if (!fitted) break;
    const addition = separator + fitted;
    next.plainText += addition;
    rawBudget -= bytes(addition); jsonBudget -= bytes(JSON.stringify(addition)) - 2;
    if (fitted !== fragment) break;
  }
  return validate(next);
}
