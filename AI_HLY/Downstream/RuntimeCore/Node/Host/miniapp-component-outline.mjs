import {createHash} from 'node:crypto';

/**
 * Navigation only. Candidate syntax comes from the already-created TypeScript
 * program; component/property identity is supplied by the original visual
 * inspector. This module never resolves another SDK, evaluates source, edits a
 * file, or grants permission to apply a property.
 */
export async function inspectMiniAppComponentOutline({
  ts, sourceFile, source, file, version, engine, runtimeKind, inspect
}) {
  const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
  const outline = {
    schemaVersion: 1, file, version, engine, sourceSHA256: digest(source),
    status: 'unsupported', nodes: [], unsupportedNodeCount: 0
  };
  if (runtimeKind !== undefined || !['expo', 'nativescript'].includes(engine)) {
    outline.reasonCode = 'UNSUPPORTED_ENGINE';
    return outline;
  }
  if (!sourceFile || sourceFile.text !== source || !Number.isSafeInteger(version) || version < 0
      || typeof inspect !== 'function') {
    outline.reasonCode = 'PROGRAM_UNAVAILABLE';
    return outline;
  }

  const candidates = [];
  const visit = (node, parent) => {
    let candidate;
    if (engine === 'expo' && (ts.isJsxElement(node) || ts.isJsxSelfClosingElement(node))) {
      const opening = ts.isJsxElement(node) ? node.openingElement : node;
      candidate = {
        position: opening.tagName.getStart(sourceFile),
        start: node.getStart(sourceFile), length: node.end - node.getStart(sourceFile),
        parent
      };
    } else if (engine === 'nativescript' && ts.isBinaryExpression(node)
        && node.operatorToken.kind === ts.SyntaxKind.EqualsToken
        && ts.isPropertyAccessExpression(node.left)) {
      candidate = {
        position: node.left.name.getStart(sourceFile),
        start: node.getStart(sourceFile), length: node.end - node.getStart(sourceFile),
        parent: undefined
      };
    }
    if (candidate) candidates.push(candidate);
    ts.forEachChild(node, child => visit(child, candidate ?? parent));
  };
  visit(sourceFile, undefined);

  const accepted = new Map();
  for (const candidate of candidates) {
    // This callback invokes inspectVisualMiniApp using the SAME service/program.
    // A syntactic component alone cannot become an editable/verified component.
    const result = await inspect(candidate.position);
    const visual = result?.visual;
    const selection = visual?.selection;
    const kind = engine === 'expo' ? 'expo-jsx' : 'nativescript-property';
    // A failed inspection can retain an earlier selection after authenticating
    // its declaration. It must not become a completed outline item.
    if (visual?.sourceSHA256 !== outline.sourceSHA256 || visual.engine !== engine
        || visual.reasonCode === 'INSPECTION_FAILED'
        || selection?.kind !== kind || selection.start !== candidate.start
        || selection.length !== candidate.length || !selection.provenance) {
      outline.unsupportedNodeCount += 1;
      continue;
    }
    let parent = candidate.parent;
    while (parent && !accepted.has(parent)) parent = parent.parent;
    const parentID = parent ? accepted.get(parent) : undefined;
    const id = digest(JSON.stringify([
      outline.sourceSHA256, file, version, selection.kind,
      selection.start, selection.length, selection.provenance
    ]));
    const entry = {
      id, kind, name: selection.name, start: selection.start, length: selection.length,
      selectionStart: candidate.position,
      packageName: selection.provenance.packageName,
      packageVersion: selection.provenance.packageVersion,
      editablePropertyCount: visual.properties.length,
      unsupportedPropertyCount: visual.unsupportedProperties.length,
      ...(parentID ? {parentID} : {})
    };
    outline.nodes.push(entry);
    accepted.set(candidate, id);
  }
  outline.status = 'supported';
  return outline;
}
