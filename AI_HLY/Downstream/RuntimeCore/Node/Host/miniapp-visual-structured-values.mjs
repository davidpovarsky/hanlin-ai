import {createHash} from 'node:crypto';
import {createMiniAppVisualBindings} from './miniapp-visual-bindings.mjs';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
export const structuredValueLimits = Object.freeze({
  schemaDepth: 8, schemaNodes: 256, recordMembers: 64,
  valueDepth: 8, valueNodes: 1024, arrayRows: 128, valueBytes: 262144
});
const unsafeNames = new Set(['__proto__', 'prototype', 'constructor']);
const exactKeys = (value, names) => value && typeof value === 'object' && !Array.isArray(value)
  && Object.keys(value).length === names.length && names.every(name => Object.hasOwn(value, name));
const goodString = value => typeof value === 'string' && Buffer.from(value, 'utf8').toString('utf8') === value;
const goodNumber = value => typeof value === 'number' && Number.isFinite(value) && !Object.is(value, -0)
  && (!Number.isInteger(value) || Number.isSafeInteger(value));
const uniqueNames = names => names.every(name => goodString(name) && !unsafeNames.has(name))
  && new Set(names).size === names.length && new Set(names.map(name => name.normalize('NFC'))).size === names.length;

/** Shared ORIGINAL literal policy. Consumers retain the same checker and program. */
export function createMiniAppStructuredLiteralPolicy({ts, checker, sourceFile, primitiveType}) {
  const unsupported = (type, message) => ({kind: 'unsupported', type: type ? checker.typeToString(type) : 'unresolved', reason: message});
  const unresolved = type => !type || !!(type.flags & (ts.TypeFlags.Any | ts.TypeFlags.Unknown | ts.TypeFlags.Never
    | ts.TypeFlags.TypeParameter | ts.TypeFlags.IndexedAccess | ts.TypeFlags.Conditional | ts.TypeFlags.Substitution));

  const schemaFor = (type, depth = 0, budget = {left: structuredValueLimits.schemaNodes}, ancestors = new Set()) => {
    if (unresolved(type)) return unsupported(type, 'The original type is unresolved or cannot be represented as a concrete literal.');
    if (depth > structuredValueLimits.schemaDepth || --budget.left < 0) {
      budget.exceeded = true;
      return unsupported(type, 'This type exceeds the supported depth or member budget.');
    }
    if (ancestors.has(type)) return unsupported(type, 'This recursive branch requires source editing.');
    const next = new Set(ancestors); next.add(type);
    const parts = (type.isUnion() ? type.types : [type]).filter(part => !(part.flags & ts.TypeFlags.Undefined));
    if (parts.length > structuredValueLimits.schemaNodes) return unsupported(type, 'This union exceeds the supported schema budget.');
    if (!parts.length || parts.some(unresolved)) return unsupported(type, 'The original type is not a concrete value.');
    const scalarParts = parts.filter(part => primitiveType(part));
    if (scalarParts.length) {
      const shapes = scalarParts.map(part => primitiveType(part));
      const kinds = [...new Set(shapes.flatMap(shape => [...shape.kinds]))];
      const broadKinds = [...new Set(shapes.flatMap(shape => [...shape.broad]))];
      const choices = [...new Set(shapes.flatMap(shape => shape.choices))];
      if (choices.some(value => typeof value === 'number' ? !goodNumber(value) : typeof value === 'string' && !goodString(value)))
        return unsupported(type, 'This literal cannot round-trip through the original JSON transport.');
      return {kind: 'scalar', type: checker.typeToString(type), kinds, broadKinds, choices,
        unsupportedBranches: parts.filter(part => !scalarParts.includes(part)).map(part => checker.typeToString(part))};
    }
    if (parts.length !== 1) return unsupported(type, 'This object union needs source editing; no branch is chosen implicitly.');
    const concrete = parts[0];
    if (!(concrete.flags & ts.TypeFlags.Object) || checker.isTupleType(concrete))
      return unsupported(type, 'Only concrete records and homogeneous arrays are supported here.');
    if (checker.isArrayType(concrete)) {
      const arguments_ = checker.getTypeArguments(concrete);
      if (arguments_.length !== 1) return unsupported(type, 'The original array element type is unresolved.');
      const item = schemaFor(arguments_[0], depth + 1, budget, next);
      return item.kind === 'unsupported' ? unsupported(type, item.reason)
        : {kind: 'array', type: checker.typeToString(type), items: [item]};
    }
    if (concrete.objectFlags & ts.ObjectFlags.Mapped || concrete.target?.typeParameters?.length
      || checker.getIndexInfosOfType(concrete).length
      || checker.getSignaturesOfType(concrete, ts.SignatureKind.Call).length
      || checker.getSignaturesOfType(concrete, ts.SignatureKind.Construct).length)
      return unsupported(type, 'Indexed, mapped, generic and callable objects require source editing.');
    const members = checker.getPropertiesOfType(concrete);
    if (!members.length || members.length > structuredValueLimits.recordMembers || !uniqueNames(members.map(member => member.getName())))
      return unsupported(type, 'The record is empty, too large, or has keys that cannot be represented exactly.');
    const fields = members.map(member => {
      const memberType = checker.getTypeOfSymbolAtLocation(member, member.valueDeclaration ?? sourceFile);
      return {name: member.getName(), required: !(member.flags & ts.SymbolFlags.Optional),
        schema: schemaFor(memberType, depth + 1, budget, next),
        documentation: ts.displayPartsToString(member.getDocumentationComment(checker))};
    });
    if (budget.exceeded) return unsupported(type, 'This type exceeds the supported depth or member budget.');
    if (fields.some(field => field.required && field.schema.kind === 'unsupported'))
      return unsupported(type, 'A required record member cannot be edited as a literal.');
    return {kind: 'record', type: checker.typeToString(type), fields};
  };

  const scalarMatches = (schema, value) => {
    const kind = typeof value;
    return schema.kinds.includes(kind)
      && (kind === 'number' ? goodNumber(value) : kind === 'string' ? goodString(value) : kind === 'boolean')
      && (schema.broadKinds.includes(kind) || schema.choices.some(choice => typeof choice === kind && choice === value));
  };
  const validateValue = (value, schema, depth = 0, budget = {left: structuredValueLimits.valueNodes}) => {
    if (depth > structuredValueLimits.valueDepth || --budget.left < 0 || !value || value.kind !== schema.kind) return false;
    if (schema.kind === 'scalar') return exactKeys(value, ['kind', 'scalar']) && scalarMatches(schema, value.scalar);
    if (schema.kind === 'array') return exactKeys(value, ['kind', 'items']) && Array.isArray(value.items)
      && value.items.length <= structuredValueLimits.arrayRows
      && value.items.every(item => validateValue(item, schema.items[0], depth + 1, budget));
    if (schema.kind !== 'record' || !exactKeys(value, ['kind', 'members']) || !Array.isArray(value.members)
      || value.members.length > structuredValueLimits.recordMembers
      || value.members.some(member => !exactKeys(member, ['name', 'value']))
      || !uniqueNames(value.members.map(member => member.name))) return false;
    const supplied = new Set(value.members.map(member => member.name));
    return schema.fields.every(field => !field.required || supplied.has(field.name))
      && value.members.every(member => {
        const field = schema.fields.find(field => field.name === member.name);
        return field && validateValue(member.value, field.schema, depth + 1, budget);
      });
  };
  const literalValue = (node, schema, depth = 0, budget = {left: structuredValueLimits.valueNodes}) => {
    if (!node || depth > structuredValueLimits.valueDepth || --budget.left < 0) return undefined;
    if (schema.kind === 'scalar') {
      let value;
      if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) value = node.text;
      else if (ts.isNumericLiteral(node)) value = Number(node.text);
      else if (ts.isPrefixUnaryExpression(node) && node.operator === ts.SyntaxKind.MinusToken && ts.isNumericLiteral(node.operand))
        value = -Number(node.operand.text);
      else if (node.kind === ts.SyntaxKind.TrueKeyword || node.kind === ts.SyntaxKind.FalseKeyword)
        value = node.kind === ts.SyntaxKind.TrueKeyword;
      return value !== undefined && scalarMatches(schema, value) ? {kind: 'scalar', scalar: value} : undefined;
    }
    if (schema.kind === 'array' && ts.isArrayLiteralExpression(node) && node.elements.length <= structuredValueLimits.arrayRows) {
      const items = node.elements.map(item => literalValue(item, schema.items[0], depth + 1, budget));
      return items.every(Boolean) ? {kind: 'array', items} : undefined;
    }
    if (schema.kind === 'record' && ts.isObjectLiteralExpression(node) && node.properties.length <= structuredValueLimits.recordMembers) {
      const members = [];
      for (const property of node.properties) {
        if (!ts.isPropertyAssignment(property) || !(ts.isIdentifier(property.name) || ts.isStringLiteral(property.name))) return undefined;
        const name = property.name.text, field = schema.fields.find(field => field.name === name);
        const value = field && literalValue(property.initializer, field.schema, depth + 1, budget);
        if (!value) return undefined;
        members.push({name, value});
      }
      const value = {kind: 'record', members};
      return validateValue(value, schema) ? value : undefined;
    }
    return undefined;
  };
  const withinBytes = value => {
    const encoded = JSON.stringify(value);
    return typeof encoded === 'string' && Buffer.byteLength(encoded, 'utf8') <= structuredValueLimits.valueBytes;
  };

  const inherit = (node, old) => old ? ts.setTextRange(ts.setOriginalNode(node, old), old) : node;
  const expressionFor = (value, old) => {
    if (value.kind === 'scalar') {
      const scalar = value.scalar;
      const node = typeof scalar === 'string' ? ts.factory.createStringLiteral(scalar)
        : typeof scalar === 'boolean' ? scalar ? ts.factory.createTrue() : ts.factory.createFalse()
        : scalar < 0 ? ts.factory.createPrefixUnaryExpression(ts.SyntaxKind.MinusToken, ts.factory.createNumericLiteral(-scalar))
        : ts.factory.createNumericLiteral(scalar);
      return inherit(node, old);
    }
    if (value.kind === 'array') {
      const original = old && ts.isArrayLiteralExpression(old) ? old : undefined;
      const elements = value.items.map((item, index) => expressionFor(item, original?.elements[index]));
      return original ? ts.factory.updateArrayLiteralExpression(original, elements) : ts.factory.createArrayLiteralExpression(elements, true);
    }
    const original = old && ts.isObjectLiteralExpression(old) ? old : undefined;
    const members = value.members.map(member => {
      const previous = original?.properties.find(property => ts.isPropertyAssignment(property) && property.name.text === member.name);
      const expression = expressionFor(member.value, previous?.initializer);
      return previous ? ts.factory.updatePropertyAssignment(previous, previous.name, expression)
        : ts.factory.createPropertyAssignment(ts.isIdentifierText(member.name, ts.ScriptTarget.Latest)
          ? ts.factory.createIdentifier(member.name) : ts.factory.createStringLiteral(member.name), expression);
    });
    return original ? ts.factory.updateObjectLiteralExpression(original, members) : ts.factory.createObjectLiteralExpression(members, true);
  };
  const commentSequence = text => {
    const scanner = ts.createScanner(ts.ScriptTarget.Latest, false, ts.LanguageVariant.Standard, text), comments = [];
    for (let token = scanner.scan(); token !== ts.SyntaxKind.EndOfFileToken; token = scanner.scan())
      if (token === ts.SyntaxKind.SingleLineCommentTrivia || token === ts.SyntaxKind.MultiLineCommentTrivia)
        comments.push(scanner.getTokenText());
    return comments;
  };
  const topology = value => value.kind === 'scalar' ? 'scalar' : value.kind === 'array'
    ? ['array', value.items.map(topology)] : ['record', value.members.map(member => [member.name, topology(member.value)])];

  return {schemaFor, unresolved, validateValue, literalValue, withinBytes, expressionFor,
    commentSequence, topology, exactKeys};
}

/**
 * Optional structured-literal consumer of the ORIGINAL inspector/checker.
 * It uses the original SDK declarations, TypeScript factory and diagnostic
 * transaction. Ordered member envelopes are validated before any JSON object
 * dictionary is formed. There is no source execution, catalog or file write.
 */
export function createMiniAppVisualStructuredValues(context) {
  const {ts, checker, sourceFile, source, engine, visual, provenance, primitiveType, validateProposal} = context;
  // Authentication only: never enumerate binding candidates for this feature.
  const bindings = createMiniAppVisualBindings(context);
  const targets = new Map(), unsupportedProperties = [];
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  let collected = false, reasonCode, reason;
  const decline = (code, message) => { reasonCode = code; reason = message; };
  const {schemaFor, unresolved, validateValue, literalValue, withinBytes, expressionFor,
    commentSequence, topology} = createMiniAppStructuredLiteralPolicy(context);

  const collect = async ({opening, propsType, counts}) => {
    if (engine !== 'expo') return;
    if (!propsType || unresolved(propsType)) return decline('UNRESOLVED_PROPERTIES', 'The original compiler did not resolve these properties.');
    if ([...counts.values()].some(count => count > 1))
      return decline('DUPLICATE_ATTRIBUTE', 'Resolve duplicate attributes before editing structured values.');
    if (sourceFile.parseDiagnostics.some(diagnostic => diagnostic.start !== undefined && diagnostic.start <= opening.end
      && diagnostic.start + (diagnostic.length ?? 0) >= opening.getStart(sourceFile)))
      return decline('INCOMPLETE_ELEMENT', 'Complete this JSX element before editing its data.');
    const symbols = checker.getPropertiesOfType(propsType);
    if (symbols.length > structuredValueLimits.schemaNodes)
      return decline('TYPE_BUDGET', 'This component exceeds the supported property inspection budget.');
    for (const symbol of symbols) {
      const name = symbol.getName();
      if (name === 'children') continue;
      const type = checker.getTypeOfSymbolAtLocation(symbol, opening.attributes);
      if (!(type.isUnion() ? type.types : [type]).some(part => part.flags & (ts.TypeFlags.Object | ts.TypeFlags.Intersection))) continue;
      const reject = (code, message) => unsupportedProperties.push({name, reasonCode: code, reason: message});
      if (!ts.isIdentifierText(name, ts.ScriptTarget.Latest, ts.LanguageVariant.JSX) || !uniqueNames([name])) {
        reject('UNSUPPORTED_ATTRIBUTE_NAME', 'This attribute name cannot be represented exactly.'); continue;
      }
      const schema = schemaFor(type);
      if (!['array', 'record'].includes(schema.kind)) {
        reject('UNSUPPORTED_STRUCTURED_TYPE', schema.reason ?? 'Use the scalar property editor for this value.'); continue;
      }
      const origin = await provenance(symbol);
      if (!origin) { reject('UNVERIFIED_DECLARATION', 'This property is not authenticated by the original SDK.'); continue; }
      const attribute = opening.attributes.properties.find(attribute => attribute.name.getText(sourceFile) === name);
      const expression = attribute?.initializer && ts.isJsxExpression(attribute.initializer) ? attribute.initializer.expression : undefined;
      const value = attribute ? literalValue(expression, schema) : undefined;
      if (attribute && (!value || !withinBytes(value))) {
        reject('READ_ONLY_EXPRESSION', 'This value contains dynamic code, unsupported members, or exceeds the editor limits. Its source is preserved.'); continue;
      }
      const mode = attribute ? 'replace' : 'insert';
      const start = attribute ? attribute.initializer.getStart(sourceFile) : opening.attributes.end;
      const length = attribute ? attribute.initializer.end - start : 0;
      const expectedText = source.slice(start, start + length);
      const property = {name, type: checker.typeToString(type), documentation: ts.displayPartsToString(symbol.getDocumentationComment(checker)),
        required: !(symbol.flags & ts.SymbolFlags.Optional), mode, schema, start, length, expectedText, provenance: origin,
        ...(value ? {value} : {})};
      const id = digest(JSON.stringify([visual.sourceSHA256, context.file, context.version, visual.selection, property, 'structured-value']));
      property.id = id;
      targets.set(id, {property, expression, initializer: attribute?.initializer});
    }
    collected = true;
  };

  const finish = async edit => {
    const {visualBindings: metadata} = await bindings.finish();
    const supported = engine === 'expo' && collected && metadata.status === 'supported';
    const snapshot = {schemaVersion: 1, status: supported ? 'supported' : 'unsupported', context: metadata,
      limits: structuredValueLimits, properties: supported ? [...targets.values()].map(target => target.property) : [],
      unsupportedProperties: supported ? unsupportedProperties : [],
      ...(!supported ? {reasonCode: reasonCode ?? (engine !== 'expo' ? 'EXPO_ONLY' : visual.reasonCode),
        reason: reason ?? (engine !== 'expo' ? 'Select an original Expo JSX component.' : visual.reason)} : {})};
    if (edit === undefined) return {visualStructuredValues: snapshot};
    const rejected = (code, message) => ({visualStructuredValues: snapshot,
      visualStructuredValuesEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    if (!exactKeys(edit, ['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256', 'appleTypesSHA256', 'propertyID', 'value'])
      || edit.schemaVersion !== 1 || typeof edit.propertyID !== 'string')
      return rejected('STRUCTURED_INVALID_EDIT', 'The structured value request is not supported.');
    if (edit.version !== metadata.version || edit.sourceSHA256 !== metadata.sourceSHA256)
      return rejected('STRUCTURED_STALE_SOURCE', 'The source changed after the property was inspected.');
    if (edit.manifestSHA256 !== metadata.manifestSHA256 || edit.appleTypesSHA256 !== metadata.appleTypesSHA256)
      return rejected('STRUCTURED_STALE_SDK', 'The original SDK changed after the property was inspected.');
    const target = supported && targets.get(edit.propertyID);
    if (!target) return rejected('STRUCTURED_UNSUPPORTED_TARGET', 'This property is no longer an editable structured literal.');
    const {property, expression, initializer} = target;
    if (!withinBytes(edit.value) || !validateValue(edit.value, property.schema))
      return rejected('STRUCTURED_INVALID_VALUE', 'The value does not satisfy the original typed fields or editor limits.');
    if (property.value && JSON.stringify(property.value) === JSON.stringify(edit.value))
      return rejected('STRUCTURED_UNCHANGED', 'The structured value has not changed.');
    const comments = commentSequence(property.expectedText);
    if (comments.length && JSON.stringify(topology(property.value)) !== JSON.stringify(topology(edit.value)))
      return rejected('STRUCTURED_COMMENT_STRUCTURE', 'Use source editing to change this commented value’s structure.');
    const updated = expressionFor(edit.value, expression);
    const jsx = initializer ? ts.factory.updateJsxExpression(initializer, updated)
      : ts.factory.createJsxExpression(undefined, updated);
    const node = property.mode === 'insert'
      ? ts.factory.createJsxAttribute(ts.factory.createIdentifier(property.name), jsx) : jsx;
    const replacement = (property.mode === 'insert' ? ' ' : '') + printer.printNode(ts.EmitHint.Unspecified, node, sourceFile);
    if (JSON.stringify(comments) !== JSON.stringify(commentSequence(replacement)))
      return rejected('STRUCTURED_COMMENT_PRESERVATION', 'The original compiler could not preserve every comment in this edit.');
    const proposed = source.slice(0, property.start) + replacement + source.slice(property.start + property.length);
    const validation = await validateProposal(proposed, {start: property.start, length: property.length, replacement});
    if (!validation.accepted) return rejected('STRUCTURED_NEW_DIAGNOSTICS',
      'The value would introduce an original TypeScript error: ' + validation.message);
    return {visualStructuredValues: snapshot, visualStructuredValuesEdit: {schemaVersion: 1, status: 'proposed',
      propertyID: property.id, value: edit.value, source: proposed, sourceSHA256: digest(proposed),
      start: property.start, length: property.length, expectedText: property.expectedText, replacement}};
  };
  return {collect, finish};
}
