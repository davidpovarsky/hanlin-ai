import {createHash} from 'node:crypto';
import {createMiniAppVisualBindings} from './miniapp-visual-bindings.mjs';
import {createMiniAppStructuredLiteralPolicy, createMiniAppVisualStructuredValues, structuredValueLimits} from './miniapp-visual-structured-values.mjs';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');

/**
 * An opt-in consumer of an ORIGINAL authenticated NativeScript assignment.
 * The original checker supplies every alternative; the shared literal policy
 * supplies schemas, values and factory nodes. No constructors, imports, source
 * statements, catalogs, execution or persistence are introduced here.
 */
export function createMiniAppVisualNativeValues(context) {
  const {ts, checker, sourceFile, source, engine, visual, provenance, isWritable, validateProposal} = context;
  const policy = createMiniAppStructuredLiteralPolicy(context);
  // Retain the original Expo DTO/rejection contract for existing callers.
  const originalStructuredValues = createMiniAppVisualStructuredValues(context);
  const bindings = createMiniAppVisualBindings(context); // Authentication only; append is never called.
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  let target, collected = false, reasonCode, reason;
  const unsupportedTypes = [];
  const decline = (code, message) => { reasonCode = code; reason = message; };

  // Inspect only the concrete portions the ORIGINAL schema permits. This is a
  // runtime-object exclusion, not another schema builder. It shares the one
  // aggregate budget with alternatives and the original schema traversal.
  const literalOnly = async (type, schema, budget, seen = new Set()) => {
    if (--budget.left < 0) { budget.exceeded = true; return false; }
    if (schema.kind === 'scalar' || schema.kind === 'unsupported') return true;
    const parts = (type.isUnion() ? type.types : [type]).filter(part => !(part.flags & ts.TypeFlags.Undefined));
    if (parts.length !== 1) return false;
    const concrete = parts[0];
    if (seen.has(concrete)) return false;
    const next = new Set(seen); next.add(concrete);
    if (concrete.objectFlags & ts.ObjectFlags.Class
      || (concrete.getSymbol()?.getDeclarations() ?? []).some(node => ts.isClassDeclaration(node) || ts.isClassExpression(node))
      || checker.getSignaturesOfType(concrete, ts.SignatureKind.Construct).length) return false;
    if (schema.kind === 'array') {
      const item = checker.getTypeArguments(concrete)[0];
      return !!item && await literalOnly(item, schema.items[0], budget, next);
    }
    if (schema.kind !== 'record' || !await provenance(concrete.aliasSymbol ?? concrete.getSymbol())) return false;
    for (const field of schema.fields) {
      const member = checker.getPropertyOfType(concrete, field.name);
      if (!member || !await literalOnly(checker.getTypeOfSymbolAtLocation(member, member.valueDeclaration ?? sourceFile),
        field.schema, budget, next)) return false;
    }
    return true;
  };

  // Original type-reference comments preserve unit semantics that the checker
  // erases when an alias resolves to number. Only authenticated SDK symbols
  // contribute documentation, and traversal shares the schema budget.
  const referencedDocumentation = async (symbol, budget) => {
    const notes = [], seenNodes = new Set(), seenSymbols = new Set([symbol]);
    const visit = async (node, aliasDepth = 0) => {
      if (!node || seenNodes.has(node)) return;
      seenNodes.add(node);
      if (aliasDepth > structuredValueLimits.schemaDepth || --budget.left < 0) {
        budget.exceeded = true; return;
      }
      if (ts.isTypeReferenceNode(node)) {
        let referenced = checker.getSymbolAtLocation(node.typeName);
        if (referenced?.flags & ts.SymbolFlags.Alias) referenced = checker.getAliasedSymbol(referenced);
        if (!referenced || seenSymbols.has(referenced)) return;
        seenSymbols.add(referenced);
        if (!await provenance(referenced)) return;
        const documentation = ts.displayPartsToString(referenced.getDocumentationComment(checker));
        if (documentation) notes.push(node.typeName.getText(node.getSourceFile()) + '\n' + documentation);
        for (const declaration of referenced.getDeclarations() ?? []) {
          if (ts.isTypeAliasDeclaration(declaration)) await visit(declaration.type, aliasDepth + 1);
        }
      }
      const children = [];
      ts.forEachChild(node, child => { children.push(child); });
      for (const child of children) await visit(child, aliasDepth);
    };
    for (const declaration of symbol.getDeclarations() ?? []) {
      if (ts.isTypeAliasDeclaration(declaration)) await visit(declaration.type);
      else if (ts.isTypeLiteralNode(declaration)) await visit(declaration);
    }
    return [...new Set(notes)];
  };

  const append = async ({name, symbol, type, valueNode, spanNode, jsx = false}) => {
    if (engine !== 'nativescript' || jsx) return;
    collected = true;
    if (!symbol || policy.unresolved(type)) return decline('UNRESOLVED_PROPERTY', 'The original compiler did not resolve this property.');
    if (!isWritable(symbol)) return decline('READ_ONLY_PROPERTY', 'The original declaration does not expose a writable public property.');
    const assignment = valueNode?.parent;
    if (!assignment || !ts.isBinaryExpression(assignment) || assignment.operatorToken.kind !== ts.SyntaxKind.EqualsToken
      || !ts.isPropertyAccessExpression(assignment.left) || assignment.right !== valueNode || spanNode !== valueNode
      || checker.getSymbolAtLocation(assignment.left.name) !== symbol
      || visual.selection?.kind !== 'nativescript-property'
      || visual.selection.start !== assignment.getStart(sourceFile)
      || visual.selection.length !== assignment.end - assignment.getStart(sourceFile))
      return decline('UNVERIFIED_ASSIGNMENT', 'Select one complete original NativeScript property assignment.');
    if (sourceFile.parseDiagnostics.some(item => item.start !== undefined && item.start <= assignment.end
      && item.start + (item.length ?? 0) >= assignment.getStart(sourceFile)))
      return decline('INCOMPLETE_ASSIGNMENT', 'Complete the property assignment before editing its value.');
    const origin = await provenance(symbol);
    if (!origin) return decline('UNVERIFIED_DECLARATION', 'This property is not authenticated by the original SDK.');
    const start = valueNode.getStart(sourceFile), length = valueNode.end - start;
    if (length <= 0) return decline('EMPTY_VALUE', 'The property needs an existing explicit value.');
    const expectedText = source.slice(start, start + length);
    const budget = {left: structuredValueLimits.schemaNodes};
    const parts = type.isUnion() ? type.types : [type];
    if (parts.length > structuredValueLimits.schemaNodes)
      return decline('TYPE_BUDGET', 'This type exceeds the original supported schema budget.');
    const branches = [];
    for (const part of parts) {
      if (--budget.left < 0) { budget.exceeded = true; break; }
      const label = checker.typeToString(part);
      if (!(part.flags & (ts.TypeFlags.Object | ts.TypeFlags.Intersection))) {
        unsupportedTypes.push({type: label, reason: 'This scalar, template or other type form remains in the source editor.'});
        continue;
      }
      const schema = policy.schemaFor(part, 0, budget);
      if (!['record', 'array'].includes(schema.kind)) {
        unsupportedTypes.push({type: label, reason: schema.reason ?? 'This type is not a concrete record or array.'});
        continue;
      }
      if (!await literalOnly(part, schema, budget)) {
        unsupportedTypes.push({type: label, reason: 'Runtime classes, constructors, foreign declarations and opaque values require source editing.'});
        continue;
      }
      const declaration = part.aliasSymbol ?? part.getSymbol();
      // Homogeneous arrays may use the compiler's standard Array symbol;
      // their exact declaration remains the authenticated original property.
      const branchOrigin = declaration ? await provenance(declaration) : null;
      if (!branchOrigin && !checker.isArrayType(part)) {
        unsupportedTypes.push({type: label, reason: 'The original SDK could not authenticate this concrete alternative.'});
        continue;
      }
      const directDocumentation = declaration ? ts.displayPartsToString(declaration.getDocumentationComment(checker)) : '';
      const referenceDocumentation = branchOrigin && declaration ? await referencedDocumentation(declaration, budget) : [];
      const branch = {type: label, schema, provenance: branchOrigin ?? origin,
        documentation: [directDocumentation, ...referenceDocumentation].filter(Boolean).join('\n\n')};
      branch.id = digest(JSON.stringify([visual.sourceSHA256, context.file, context.version, visual.selection,
        name, start, length, origin, branch, 'native-value-alternative']));
      branches.push(branch);
    }
    if (budget.exceeded) return decline('TYPE_BUDGET', 'This type exceeds the original aggregate schema budget; no alternatives were truncated.');
    if (!branches.length) return decline('NO_STRUCTURED_ALTERNATIVES', 'This property has no editable concrete record or array alternative.');
    if (new Set(branches.map(branch => branch.id)).size !== branches.length)
      return decline('AMBIGUOUS_ALTERNATIVES', 'The original alternatives do not have distinct identities.');
    const matching = branches.flatMap(branch => {
      const value = policy.literalValue(valueNode, branch.schema);
      return value && policy.withinBytes(value) ? [{branch, value}] : [];
    });
    let opening;
    if (matching.length === 1) opening = {kind: 'branch', branchID: matching[0].branch.id, value: matching[0].value};
    else if (matching.length > 1)
      return decline('AMBIGUOUS_OPENING', 'This literal matches several original alternatives; choose its type in the source editor.');
    else {
      const scalarSchema = policy.schemaFor(type, 0, budget);
      const value = scalarSchema.kind === 'scalar' ? policy.literalValue(valueNode, scalarSchema) : undefined;
      if (value && policy.withinBytes(value)) opening = {kind: 'scalar', schema: scalarSchema, value};
    }
    if (budget.exceeded) return decline('TYPE_BUDGET', 'This type exceeds the original aggregate schema budget.');
    if (!opening) return decline('READ_ONLY_EXPRESSION',
      'This value contains a binding, dynamic code or unsupported data. Its source is preserved.');
    const property = {name, type: checker.typeToString(type),
      documentation: ts.displayPartsToString(symbol.getDocumentationComment(checker)),
      start, length, expectedText, provenance: origin, branches, opening};
    property.id = digest(JSON.stringify([visual.sourceSHA256, context.file, context.version,
      visual.selection, property, 'native-structured-value']));
    target = {property, valueNode};
  };

  const finish = async edit => {
    const originalResult = await originalStructuredValues.finish(edit?.branchID === undefined ? edit : undefined);
    const {visualBindings: metadata} = await bindings.finish();
    const supported = engine === 'nativescript' && collected && metadata.status === 'supported';
    const snapshot = {schemaVersion: 1, status: supported ? 'supported' : 'unsupported', context: metadata,
      limits: structuredValueLimits, ...(supported && target ? {property: target.property} : {}),
      unsupportedTypes: supported ? unsupportedTypes : [],
      ...(!target || !supported ? {reasonCode: reasonCode ?? visual.reasonCode ?? 'NATIVESCRIPT_ASSIGNMENT_REQUIRED',
        reason: reason ?? visual.reason ?? 'Select an original NativeScript property assignment.'} : {})};
    if (edit === undefined) return {...originalResult, visualNativeValues: snapshot};
    const rejected = (code, message) => ({...originalResult, visualNativeValues: snapshot,
      visualNativeValuesEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    if (!policy.exactKeys(edit, ['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256',
      'appleTypesSHA256', 'propertyID', 'branchID', 'value']) || edit.schemaVersion !== 1
      || typeof edit.propertyID !== 'string' || typeof edit.branchID !== 'string')
      return rejected('NATIVE_VALUES_INVALID_EDIT', 'The native value request is not supported.');
    if (edit.version !== metadata.version || edit.sourceSHA256 !== metadata.sourceSHA256)
      return rejected('NATIVE_VALUES_STALE_SOURCE', 'The source changed after the property was inspected.');
    if (edit.manifestSHA256 !== metadata.manifestSHA256 || edit.appleTypesSHA256 !== metadata.appleTypesSHA256)
      return rejected('NATIVE_VALUES_STALE_SDK', 'The original SDK changed after the property was inspected.');
    const property = supported ? target?.property : undefined;
    const branch = property?.id === edit.propertyID ? property.branches.find(item => item.id === edit.branchID) : undefined;
    if (!branch) return rejected('NATIVE_VALUES_UNSUPPORTED_TARGET', 'The original compiler no longer identifies that editable alternative.');
    if (!policy.withinBytes(edit.value) || !policy.validateValue(edit.value, branch.schema))
      return rejected('NATIVE_VALUES_INVALID_VALUE', 'The value does not satisfy this original alternative or the editor limits.');
    if (property.opening.branchID === branch.id && JSON.stringify(property.opening.value) === JSON.stringify(edit.value))
      return rejected('NATIVE_VALUES_UNCHANGED', 'The native value has not changed.');
    const comments = policy.commentSequence(property.expectedText);
    if (comments.length && JSON.stringify(policy.topology(property.opening.value)) !== JSON.stringify(policy.topology(edit.value)))
      return rejected('NATIVE_VALUES_COMMENT_STRUCTURE', 'Use source editing to change this commented value’s structure.');
    const replacement = printer.printNode(ts.EmitHint.Expression, policy.expressionFor(edit.value, target.valueNode), sourceFile);
    if (JSON.stringify(comments) !== JSON.stringify(policy.commentSequence(replacement)))
      return rejected('NATIVE_VALUES_COMMENT_PRESERVATION', 'The original compiler could not preserve every comment in this edit.');
    const proposed = source.slice(0, property.start) + replacement + source.slice(property.start + property.length);
    const validation = await validateProposal(proposed, {start: property.start, length: property.length, replacement});
    if (!validation.accepted) return rejected('NATIVE_VALUES_NEW_DIAGNOSTICS',
      'The value would introduce an original TypeScript error: ' + validation.message);
    return {...originalResult, visualNativeValues: snapshot, visualNativeValuesEdit: {schemaVersion: 1, status: 'proposed',
      propertyID: property.id, branchID: branch.id, value: edit.value, source: proposed, sourceSHA256: digest(proposed),
      start: property.start, length: property.length, expectedText: property.expectedText, replacement}};
  };
  return {append, finish};
}
