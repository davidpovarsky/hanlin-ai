import {createHash} from 'node:crypto';
import {createMiniAppVisualBindings} from './miniapp-visual-bindings.mjs';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const isDigest = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

/**
 * Structural edits consume the SAME original TypeScript program and canonical
 * outline. Only direct AST children are actionable: navigational outline
 * parentage alone never permits moving an expression's nested component.
 */
export function createMiniAppVisualStructure({ts, checker, sourceFile, source, file, version, engine,
  compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance, isWritable,
  inspectOutline, validateProposal, withSourceSnapshot, inspectCandidate}) {
  const context = createMiniAppVisualBindings({ts, checker, sourceFile, source, file, version, engine,
    compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance, isWritable, validateProposal});
  const sourceSHA256 = digest(source), rows = [], targets = new Map();
  let outline, parent, selected, slot, problem;
  const fail = (reasonCode, reason) => { problem ??= {reasonCode, reason}; };
  const unsafe = type => !type || !!(type.flags & (ts.TypeFlags.Any | ts.TypeFlags.Unknown
    | ts.TypeFlags.Never | ts.TypeFlags.TypeParameter | ts.TypeFlags.Conditional
    | ts.TypeFlags.IndexedAccess | ts.TypeFlags.Substitution));
  const openingOf = node => ts.isJsxElement(node) ? node.openingElement : node;
  const hasParseError = node => (sourceFile.parseDiagnostics ?? []).some(diagnostic =>
    diagnostic.start !== undefined && diagnostic.start <= node.end
      && diagnostic.start + (diagnostic.length ?? 0) >= node.getStart(sourceFile));
  const originalComponent = node => ts.isJsxElement(node) || ts.isJsxSelfClosingElement(node);

  const collect = async ({selected: node, opening, propsType, counts}) => {
    selected = node;
    if (engine !== 'expo' || !sourceFile || sourceFile.text !== source || !checker
      || !Number.isSafeInteger(version) || version < 0 || typeof inspectOutline !== 'function') {
      fail('PROGRAM_UNAVAILABLE', 'The original Expo source program is unavailable.'); return;
    }
    if (!visual.selection || !originalComponent(node) || hasParseError(node)
      || source.slice(opening.end - 1, opening.end) !== '>'
      || (ts.isJsxSelfClosingElement(node) && source.slice(node.end - 2, node.end) !== '/>')
      || (ts.isJsxElement(node) && (source.slice(node.end - 1, node.end) !== '>'
        || opening.tagName.getText(sourceFile) !== node.closingElement.tagName.getText(sourceFile)))) {
      fail('INCOMPLETE_PARENT', 'Complete the selected JSX component before editing its children.'); return;
    }
    if (opening.attributes.properties.some(ts.isJsxSpreadAttribute)
      || [...counts.values()].some(count => count > 1) || counts.has('children')) {
      fail('AMBIGUOUS_CHILDREN', 'Spread, duplicate or explicit children attributes require the original source editor.'); return;
    }
    const symbol = propsType?.getProperty('children');
    const type = symbol && checker.getTypeOfSymbolAtLocation(symbol, opening);
    const origin = symbol && await provenance(symbol);
    if (unsafe(propsType) || unsafe(type) || (type?.isUnion() && type.types.some(unsafe)) || !origin) {
      fail('UNRESOLVED_CHILDREN', 'The original SDK does not expose a resolved, authenticated children slot.'); return;
    }
    outline = await inspectOutline();
    if (outline?.status !== 'supported' || outline.engine !== 'expo' || outline.file !== file
      || outline.version !== version || outline.sourceSHA256 !== sourceSHA256 || !Array.isArray(outline.nodes)) {
      fail('OUTLINE_UNAVAILABLE', 'The original component outline is unavailable.'); return;
    }
    const start = node.getStart(sourceFile), length = node.end - start;
    parent = outline.nodes.find(entry => entry.kind === 'expo-jsx' && entry.start === start
      && entry.length === length && entry.name === visual.selection.name
      && entry.packageName === visual.selection.provenance.packageName
      && entry.packageVersion === visual.selection.provenance.packageVersion);
    if (!parent) { fail('UNVERIFIED_PARENT', 'The original outline did not authenticate this parent.'); return; }
    const bodyStart = ts.isJsxElement(node) ? opening.end : node.end - 2;
    const bodyEnd = ts.isJsxElement(node) ? node.closingElement.getStart(sourceFile) : bodyStart;
    slot = {start: bodyStart, length: bodyEnd - bodyStart, expectedText: source.slice(bodyStart, bodyEnd),
      type: checker.typeToString(type), provenance: origin, kind: ts.isJsxElement(node) ? 'children' : 'self-closing'};
    for (const child of ts.isJsxElement(node) ? node.children : []) {
      // This flag is produced by the original JSX parser. Every other child is
      // retained as an explicit barrier; do not parse or trim source ourselves.
      if (ts.isJsxText(child) && child.containsOnlyTriviaWhiteSpaces) continue;
      const childStart = child.getStart(sourceFile), childLength = child.end - childStart;
      const entry = originalComponent(child) && outline.nodes.find(value => value.kind === 'expo-jsx'
        && value.start === childStart && value.length === childLength && value.parentID === parent.id);
      const raw = source.slice(childStart, child.end);
      if (entry) {
        const row = {id: entry.id, kind: 'component', name: entry.name,
          start: childStart, length: childLength, expectedText: raw};
        rows.push(row); targets.set(entry.id, {row, node: child, entry});
      } else {
        const reasonCode = ts.isJsxFragment(child) ? 'FRAGMENT_CHILD'
          : ts.isJsxExpression(child) ? child.expression ? 'DYNAMIC_CHILD' : 'COMMENT_CHILD'
          : ts.isJsxText(child) ? 'TEXT_CHILD'
          : originalComponent(child) ? 'UNVERIFIED_CHILD' : 'UNSUPPORTED_CHILD';
        rows.push({id: digest(JSON.stringify([sourceSHA256, file, version, 'structure-barrier',
          childStart, childLength, child.kind])), kind: 'barrier', reasonCode,
          start: childStart, length: childLength, expectedText: raw});
      }
    }
    for (let index = 0; index < rows.length; index += 1) {
      const row = rows[index];
      if (row.kind !== 'component') continue;
      if (rows[index - 1]?.kind === 'component') row.previousID = rows[index - 1].id;
      if (rows[index + 1]?.kind === 'component') row.nextID = rows[index + 1].id;
    }
  };

  const finish = async edit => {
    const base = (await context.finish()).visualBindings;
    const authenticated = engine === 'expo' && base.status === 'supported' && !problem && !!parent && !!slot;
    const reason = problem ?? (engine !== 'expo'
      ? {reasonCode: 'UNSUPPORTED_ENGINE', reason: 'Direct child editing requires an original Expo JSX component.'}
      : {reasonCode: base.reasonCode ?? 'NO_SUPPORTED_PARENT', reason: base.reason ?? 'Select an original Expo parent component.'});
    const snapshot = {schemaVersion: 1, status: authenticated ? 'supported' : 'unsupported', context: base,
      rows: authenticated ? rows : [],
      ...(authenticated ? {outline, parentID: parent.id, slot} : reason)};
    if (authenticated) snapshot.id = digest(JSON.stringify([sourceSHA256, file, version, compilerVersion,
      manifestSHA256, appleTypesSHA256, parent.id, slot, rows]));
    const reject = (code, message) => ({visualStructure: snapshot,
      visualStructureEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    if (edit === undefined) return {visualStructure: snapshot};
    const fields = new Set(['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256', 'appleTypesSHA256',
      'structureID', 'parentID', 'childID', 'action', 'neighborID']);
    if (!isObject(edit) || Object.keys(edit).some(key => !fields.has(key)) || edit.schemaVersion !== 1
      || !isDigest(edit.structureID) || !isDigest(edit.parentID) || !isDigest(edit.childID)
      || !['move-up', 'move-down', 'remove'].includes(edit.action)
      || (edit.neighborID !== undefined && !isDigest(edit.neighborID))) {
      return reject('MINIAPP_STRUCTURE_INVALID_EDIT', 'The child edit request is not supported.');
    }
    if (edit.version !== version || edit.sourceSHA256 !== sourceSHA256)
      return reject('MINIAPP_STRUCTURE_STALE_SOURCE', 'The source changed after its children were inspected.');
    if (edit.manifestSHA256 !== manifestSHA256 || edit.appleTypesSHA256 !== appleTypesSHA256)
      return reject('MINIAPP_STRUCTURE_STALE_SDK', 'The original SDK changed after its children were inspected.');
    const target = targets.get(edit.childID);
    if (!authenticated || snapshot.id !== edit.structureID || parent.id !== edit.parentID || !target)
      return reject('MINIAPP_STRUCTURE_UNSUPPORTED_TARGET', 'The original parent or direct child is no longer available.');
    const neighborID = edit.action === 'move-up' ? target.row.previousID
      : edit.action === 'move-down' ? target.row.nextID : undefined;
    if (edit.neighborID !== neighborID || (edit.action !== 'remove' && !neighborID))
      return reject('MINIAPP_STRUCTURE_BLOCKED_MOVE', 'This child cannot move across the original source boundary.');
    let change, caret, expectedStart, expectedLength, expectedName, expectedOrigin;
    const row = target.row;
    if (edit.action === 'remove') {
      change = {start: row.start, length: row.length, expectedText: row.expectedText, replacement: ''};
      caret = parent.selectionStart;
      expectedStart = parent.start; expectedLength = parent.length - row.length;
      expectedName = parent.name; expectedOrigin = visual.selection.provenance;
    } else {
      const neighbor = targets.get(neighborID)?.row;
      if (!neighbor) return reject('MINIAPP_STRUCTURE_BLOCKED_MOVE', 'The adjacent original component is unavailable.');
      const first = row.start < neighbor.start ? row : neighbor, second = first === row ? neighbor : row;
      const between = source.slice(first.start + first.length, second.start);
      const start = first.start, length = second.start + second.length - first.start;
      change = {start, length, expectedText: source.slice(start, start + length),
        replacement: second.expectedText + between + first.expectedText};
      expectedStart = edit.action === 'move-up' ? start : start + second.length + between.length;
      caret = expectedStart + target.entry.selectionStart - row.start;
      expectedLength = row.length; expectedName = row.name;
      expectedOrigin = await provenance(checker.getSymbolAtLocation(openingOf(target.node).tagName));
    }
    if (!expectedOrigin) return reject('MINIAPP_STRUCTURE_UNVERIFIED_RESULT', 'The original component declaration is unavailable.');
    const proposed = source.slice(0, change.start) + change.replacement + source.slice(change.start + change.length);
    if (proposed === source) return reject('MINIAPP_STRUCTURE_NO_CHANGE', 'These children produce the same source in either order.');
    const validation = await validateProposal(proposed, change);
    if (!validation.accepted) return reject('MINIAPP_STRUCTURE_NEW_DIAGNOSTICS',
      'The child edit would introduce an original TypeScript error: ' + validation.message);
    const inspected = await withSourceSnapshot(proposed, () => inspectCandidate(caret));
    const selection = inspected.visual?.selection;
    if (!selection || selection.start !== expectedStart || selection.length !== expectedLength
      || selection.name !== expectedName || !same(selection.provenance, expectedOrigin)
      || (inspected.visual.status !== 'supported' && inspected.visual.reasonCode !== 'NO_EDITABLE_PROPERTIES')) {
      return reject('MINIAPP_STRUCTURE_UNVERIFIED_RESULT', 'The original inspector did not authenticate the resulting component.');
    }
    return {visualStructure: snapshot, visualStructureEdit: {schemaVersion: 1, status: 'proposed',
      structureID: edit.structureID, parentID: edit.parentID, childID: edit.childID, action: edit.action,
      ...(neighborID ? {neighborID} : {}), ...change, caret, source: proposed, sourceSHA256: digest(proposed)}};
  };
  return {collect, finish};
}
