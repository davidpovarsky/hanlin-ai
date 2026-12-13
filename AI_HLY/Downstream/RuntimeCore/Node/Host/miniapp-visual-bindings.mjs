import {createHash} from 'node:crypto';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');

/**
 * An optional consumer of the ORIGINAL visual inspector. This module receives
 * its existing checker, AST, SDK provenance and writable-property policy.
 * It never parses a source file, loads a compiler, resolves a catalog, evaluates
 * user code or writes a file. The caller owns the single-span save transaction.
 */
export function createMiniAppVisualBindings({ts, checker, sourceFile, source, file, version,
  engine, compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance, isWritable,
  validateProposal}) {
  const properties = [], unsupportedProperties = [], targets = new Map(), handled = new Set();
  const sourceSHA256 = digest(source);
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  const concrete = (type, seen = new Set(), budget = {left: 256}) => {
    if (!type || type.flags & (ts.TypeFlags.Any | ts.TypeFlags.Unknown | ts.TypeFlags.Never
      | ts.TypeFlags.TypeParameter | ts.TypeFlags.IndexedAccess | ts.TypeFlags.Conditional
      | ts.TypeFlags.Substitution)) return false;
    if (seen.has(type)) return true;
    if (--budget.left < 0) return false;
    seen.add(type);
    if (type.isUnionOrIntersection()) return type.types.every(part => concrete(part, seen, budget));
    if (type.flags & ts.TypeFlags.Object) {
      for (const signature of [...checker.getSignaturesOfType(type, ts.SignatureKind.Call),
        ...checker.getSignaturesOfType(type, ts.SignatureKind.Construct)]) {
        if (signature.typeParameters?.length
          || !concrete(checker.getReturnTypeOfSignature(signature), seen, budget)
          || signature.parameters.some(parameter =>
            !concrete(checker.getTypeOfSymbolAtLocation(parameter,
              parameter.valueDeclaration ?? sourceFile), seen, budget))) return false;
      }
      for (const index of checker.getIndexInfosOfType(type)) {
        if (!concrete(index.keyType, seen, budget) || !concrete(index.type, seen, budget)) return false;
      }
      return checker.getPropertiesOfType(type).every(property =>
        concrete(checker.getTypeOfSymbolAtLocation(property,
          property.valueDeclaration ?? sourceFile), seen, budget));
    }
    return !!(type.flags & (ts.TypeFlags.StringLike | ts.TypeFlags.NumberLike
      | ts.TypeFlags.BooleanLike | ts.TypeFlags.BigIntLike | ts.TypeFlags.ESSymbolLike
      | ts.TypeFlags.Null | ts.TypeFlags.Undefined | ts.TypeFlags.Void | ts.TypeFlags.EnumLike));
  };
  const readyDeclaration = (declaration, position) => {
    if (declaration.getSourceFile() !== sourceFile || !declaration.name
      || !ts.isIdentifier(declaration.name)) return false;
    if (ts.isImportSpecifier(declaration)) return !declaration.isTypeOnly && !declaration.parent.parent.isTypeOnly;
    if (ts.isImportClause(declaration) || ts.isImportEqualsDeclaration(declaration)) return !declaration.isTypeOnly;
    if (ts.isNamespaceImport(declaration)) return !declaration.parent.isTypeOnly;
    if (ts.isFunctionDeclaration(declaration)) return !!declaration.body;
    let root = declaration;
    while (ts.isBindingElement(root) || ts.isObjectBindingPattern(root) || ts.isArrayBindingPattern(root)) root = root.parent;
    if (ts.isVariableDeclaration(root)) return !!root.initializer && root.end <= position;
    if (ts.isParameter(root)) return root.end <= position;
    if (ts.isClassDeclaration(root) || ts.isEnumDeclaration(root)) return root.end <= position;
    return false;
  };
  const append = async ({name, symbol, type, valueNode, spanNode, implicit = false, jsx = false}) => {
    handled.add(name);
    const reject = (reasonCode, reason) => unsupportedProperties.push({name, reasonCode, reason});
    if (!symbol || !type) return reject('UNRESOLVED_PROPERTY', 'The original compiler did not resolve this property.');
    if (!jsx && !isWritable(symbol))
      return reject('READ_ONLY_PROPERTY', 'The original declaration does not expose a writable public property.');
    if (!concrete(type))
      return reject('UNRESOLVED_BINDING_TYPE', 'A binding requires a concrete original property type.');
    const origin = await provenance(symbol);
    if (!origin) return reject('UNVERIFIED_DECLARATION', 'The property declaration is not from this engine’s original SDK.');
    const start = implicit ? spanNode.end : spanNode.getStart(sourceFile);
    const length = implicit ? 0 : spanNode.end - start;
    const expectedText = source.slice(start, start + length);
    const id = digest(JSON.stringify([sourceSHA256, file, version, visual.selection.kind,
      name, start, length, origin, visual.selection.provenance, 'named-binding']));
    const candidates = [];
    const names = new Set();
    for (const candidate of checker.getSymbolsInScope(spanNode, ts.SymbolFlags.Value | ts.SymbolFlags.Alias)) {
      const declarations = (candidate.getDeclarations() ?? []).filter(declaration => readyDeclaration(declaration, start));
      const declaration = declarations[0];
      if (!declaration) continue;
      const candidateName = declaration.name.text;
      if (names.has(candidateName) || checker.resolveName(candidateName, spanNode, ts.SymbolFlags.Value, false) !== candidate) continue;
      const candidateType = checker.getTypeOfSymbolAtLocation(candidate, spanNode);
      if (!concrete(candidateType) || !checker.isTypeAssignableTo(candidateType, type)) continue;
      const candidateTypeText = checker.typeToString(candidateType);
      const expression = ts.factory.createIdentifier(candidateName);
      const replacement = (implicit ? '=' : '') + printer.printNode(jsx ? ts.EmitHint.Unspecified : ts.EmitHint.Expression,
        jsx ? ts.factory.createJsxExpression(undefined, expression) : expression, sourceFile);
      const candidateID = digest(JSON.stringify([id, candidateName, candidateTypeText, replacement,
        declarations.map(item => [item.kind, item.getStart(sourceFile), item.end])]));
      candidates.push({id: candidateID, name: candidateName, type: candidateTypeText,
        kind: checker.getSignaturesOfType(candidateType, ts.SignatureKind.Call).length ? 'handler' : 'value',
        replacement});
      names.add(candidateName);
    }
    candidates.sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
    const property = {id, name, type: checker.typeToString(type),
      documentation: ts.displayPartsToString(symbol.getDocumentationComment(checker)),
      start, length, expectedText, provenance: origin,
      ...(valueNode && ts.isIdentifier(valueNode) ? {currentName: valueNode.text} : {}), candidates};
    properties.push(property);
    targets.set(id, property);
  };
  const finish = async edit => {
    const authenticated = !!visual.selection && (visual.status === 'supported' || visual.reasonCode === 'NO_EDITABLE_PROPERTIES');
    const snapshot = {schemaVersion: 1, file, version, engine, sourceSHA256, compilerVersion,
      manifestSHA256, appleTypesSHA256, status: authenticated ? 'supported' : 'unsupported',
      ...(authenticated ? {selection: visual.selection} : {reasonCode: visual.reasonCode, reason: visual.reason}),
      properties: authenticated ? properties : [],
      unsupportedProperties: authenticated ? [...unsupportedProperties,
        ...visual.unsupportedProperties.filter(property => !handled.has(property.name))] : []};
    if (edit === undefined) return {visualBindings: snapshot};
    const rejected = (code, message) => ({visualBindings: snapshot,
      visualBindingEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    const fields = new Set(['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256',
      'appleTypesSHA256', 'propertyID', 'candidateID']);
    if (!edit || typeof edit !== 'object' || Array.isArray(edit) || Object.keys(edit).some(key => !fields.has(key))
      || edit.schemaVersion !== 1 || typeof edit.propertyID !== 'string' || typeof edit.candidateID !== 'string')
      return rejected('MINIAPP_BINDING_INVALID_EDIT', 'The binding edit request is not supported.');
    if (edit.version !== version || edit.sourceSHA256 !== sourceSHA256)
      return rejected('MINIAPP_BINDING_STALE_SOURCE', 'The source changed after the binding was inspected.');
    if (edit.manifestSHA256 !== manifestSHA256 || edit.appleTypesSHA256 !== appleTypesSHA256)
      return rejected('MINIAPP_BINDING_STALE_SDK', 'The original SDK changed after the binding was inspected.');
    const property = authenticated ? targets.get(edit.propertyID) : undefined;
    const candidate = property?.candidates.find(value => value.id === edit.candidateID);
    if (!property || !candidate)
      return rejected('MINIAPP_BINDING_UNSUPPORTED_TARGET', 'The original compiler no longer identifies that compatible binding.');
    const proposed = source.slice(0, property.start) + candidate.replacement + source.slice(property.start + property.length);
    // The same language service must accept this exact proposal before it can
    // reach the original compare-before-save path. Inspection itself is read-only.
    const validation = await validateProposal(proposed, {
      start: property.start, length: property.length, replacement: candidate.replacement
    });
    if (!validation.accepted) return rejected('MINIAPP_BINDING_NEW_DIAGNOSTICS',
      'The binding would introduce an original TypeScript error: ' + validation.message);
    return {visualBindings: snapshot, visualBindingEdit: {schemaVersion: 1, status: 'proposed',
      propertyID: property.id, candidateID: candidate.id, source: proposed, sourceSHA256: digest(proposed),
      start: property.start, length: property.length, expectedText: property.expectedText,
      replacement: candidate.replacement}};
  };
  return {append, finish};
}

/** Compare original compiler diagnostics across one edit, retaining unrelated
 * existing errors and mapping their UTF-16 positions through that edit. */
export function bindingDiagnosticDelta(ts, before, after, file, edit) {
  const errors = values => values.filter(value => value.category === ts.DiagnosticCategory.Error);
  const key = (diagnostic, map) => {
    let start = diagnostic.start, length = diagnostic.length;
    if (map && diagnostic.file?.fileName === file && start !== undefined) {
      const end = start + (length ?? 0), editEnd = edit.start + edit.length;
      if ((edit.length === 0 && start <= edit.start && end > edit.start)
        || (edit.length > 0 && start < editEnd && end > edit.start)
        || (length === 0 && start === edit.start)) return null;
      if (start >= editEnd) start += edit.replacement.length - edit.length;
    }
    return JSON.stringify([diagnostic.file?.fileName, diagnostic.code, start, length,
      ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n')]);
  };
  const existing = new Map();
  for (const diagnostic of errors(before)) {
    const value = key(diagnostic, true);
    if (value !== null) existing.set(value, (existing.get(value) ?? 0) + 1);
  }
  return errors(after).filter(diagnostic => {
    const value = key(diagnostic, false), count = existing.get(value) ?? 0;
    if (count) { existing.set(value, count - 1); return false; }
    return true;
  });
}
