import {createHash} from 'node:crypto';
import {createMiniAppVisualBindings} from './miniapp-visual-bindings.mjs';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');

/**
 * Adds a missing property to an ORIGINAL authenticated Expo JSX element.
 * The existing bindings collector owns type, scope and SDK authentication.
 * The caller supplies the original primitive-type policy and validates the
 * proposal with its existing language service. No parser, catalog or execution.
 */
export function createMiniAppVisualPropertyInsertion(context) {
  const {ts, checker, sourceFile, source, engine, visual, primitiveType, validateProposal} = context;
  const bindings = createMiniAppVisualBindings(context);
  const capabilities = new Map(), excluded = [];
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  let collected = false, reasonCode, reason;
  const unavailable = (code, message) => { reasonCode = code; reason = message; };
  const collect = async ({opening, propsType, counts}) => {
    if (engine !== 'expo') return;
    if (!propsType || propsType.flags & (ts.TypeFlags.Any | ts.TypeFlags.Unknown | ts.TypeFlags.Never)) {
      unavailable('UNRESOLVED_PROPERTIES', 'The original compiler did not resolve this component’s properties.');
      return;
    }
    if ([...counts.values()].some(count => count > 1)) {
      unavailable('DUPLICATE_ATTRIBUTE', 'Resolve duplicate attributes before adding a property.');
      return;
    }
    if (sourceFile.parseDiagnostics.some(diagnostic => diagnostic.start !== undefined
      && diagnostic.start <= opening.end
      && diagnostic.start + (diagnostic.length ?? 0) >= opening.getStart(sourceFile))) {
      unavailable('INCOMPLETE_ELEMENT', 'Complete this JSX element before adding a property.');
      return;
    }
    // This is the real compiler-owned JSXAttributes node. Its end is a
    // zero-length insertion anchor; no synthetic tree is inspected.
    for (const symbol of checker.getPropertiesOfType(propsType)) {
      const name = symbol.getName();
      if (counts.has(name)) continue;
      if (name === 'children') {
        excluded.push({name, reasonCode: 'CHILDREN_NOT_INSERTABLE',
          reason: 'Child content is preserved and cannot be added as an attribute here.'});
        continue;
      }
      if (!ts.isIdentifierText(name, ts.ScriptTarget.Latest, ts.LanguageVariant.JSX)) {
        excluded.push({name, reasonCode: 'UNSUPPORTED_ATTRIBUTE_NAME',
          reason: 'This declaration does not expose a supported JSX attribute name.'});
        continue;
      }
      const type = checker.getTypeOfSymbolAtLocation(symbol, opening.attributes);
      await bindings.append({name, symbol, type, spanNode: opening.attributes, implicit: true, jsx: true});
      const shape = primitiveType(type);
      capabilities.set(name, {
        required: !(symbol.flags & ts.SymbolFlags.Optional),
        literalKinds: shape ? [...shape.kinds] : [],
        broadLiteralKinds: shape ? [...shape.broad] : [],
        choices: shape ? shape.choices.filter(value => typeof value !== 'number' || Number.isFinite(value)) : []
      });
    }
    collected = true;
  };
  const finish = async edit => {
    const {visualBindings: metadata} = await bindings.finish();
    const supported = engine === 'expo' && collected && metadata.status === 'supported';
    const snapshot = {
      schemaVersion: 1, status: supported ? 'supported' : 'unsupported', bindings: metadata,
      capabilities: supported ? metadata.properties.map(property =>
        ({propertyID: property.id, ...capabilities.get(property.name)})) : [],
      unsupportedProperties: supported ? [...metadata.unsupportedProperties, ...excluded] : [],
      ...(!supported ? {
        reasonCode: reasonCode ?? (engine !== 'expo' ? 'EXPO_ONLY' : visual.reasonCode),
        reason: reason ?? (engine !== 'expo'
          ? 'Select an original Expo JSX component to add a property.'
          : visual.reason ?? 'The original compiler could not authenticate this selection.')
      } : {})
    };
    if (edit === undefined) return {visualPropertyInsertion: snapshot};
    const rejected = (code, message) => ({visualPropertyInsertion: snapshot,
      visualPropertyInsertionEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    const fields = new Set(['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256',
      'appleTypesSHA256', 'propertyID', 'mode', 'candidateID', 'literalKind', 'value']);
    if (!edit || typeof edit !== 'object' || Array.isArray(edit)
      || Object.keys(edit).some(key => !fields.has(key)) || edit.schemaVersion !== 1
      || typeof edit.propertyID !== 'string' || !['literal', 'binding'].includes(edit.mode)
      || (edit.mode === 'binding' && (typeof edit.candidateID !== 'string'
        || Object.hasOwn(edit, 'literalKind') || Object.hasOwn(edit, 'value')))
      || (edit.mode === 'literal' && (Object.hasOwn(edit, 'candidateID')
        || !Object.hasOwn(edit, 'value') || !['string', 'number', 'boolean'].includes(edit.literalKind))))
      return rejected('MINIAPP_PROPERTY_INVALID_EDIT', 'The property insertion request is not supported.');
    if (edit.version !== metadata.version || edit.sourceSHA256 !== metadata.sourceSHA256)
      return rejected('MINIAPP_PROPERTY_STALE_SOURCE', 'The source changed after the component was inspected.');
    if (edit.manifestSHA256 !== metadata.manifestSHA256 || edit.appleTypesSHA256 !== metadata.appleTypesSHA256)
      return rejected('MINIAPP_PROPERTY_STALE_SDK', 'The original SDK changed after the component was inspected.');
    const property = supported ? metadata.properties.find(value => value.id === edit.propertyID) : undefined;
    const capability = property && capabilities.get(property.name);
    if (!property || !capability)
      return rejected('MINIAPP_PROPERTY_UNSUPPORTED_TARGET', 'The original compiler no longer identifies that missing property.');
    let expression, applied;
    if (edit.mode === 'binding') {
      const candidate = property.candidates.find(value => value.id === edit.candidateID);
      if (!candidate)
        return rejected('MINIAPP_PROPERTY_UNSUPPORTED_BINDING', 'The original compiler no longer identifies that compatible value or handler.');
      expression = ts.factory.createIdentifier(candidate.name);
      applied = {candidateID: candidate.id};
    } else {
      const kind = edit.literalKind;
      if (typeof edit.value !== kind || !capability.literalKinds.includes(kind)
        || (kind === 'number' && !Number.isFinite(edit.value))
        || (!capability.broadLiteralKinds.includes(kind)
          && !capability.choices.some(value => typeof value === kind && value === edit.value)))
        return rejected('MINIAPP_PROPERTY_INVALID_VALUE', 'The value does not satisfy the original property type.');
      expression = kind === 'string' ? ts.factory.createStringLiteral(edit.value)
        : kind === 'boolean' ? edit.value ? ts.factory.createTrue() : ts.factory.createFalse()
        : edit.value < 0 ? ts.factory.createPrefixUnaryExpression(ts.SyntaxKind.MinusToken, ts.factory.createNumericLiteral(-edit.value))
        : ts.factory.createNumericLiteral(edit.value);
      applied = {literalKind: kind, value: edit.value};
    }
    const attribute = ts.factory.createJsxAttribute(ts.factory.createIdentifier(property.name),
      ts.factory.createJsxExpression(undefined, expression));
    const replacement = ' ' + printer.printNode(ts.EmitHint.Unspecified, attribute, sourceFile);
    const proposed = source.slice(0, property.start) + replacement + source.slice(property.start);
    const validation = await validateProposal(proposed, {start: property.start, length: 0, replacement});
    if (!validation.accepted) return rejected('MINIAPP_PROPERTY_NEW_DIAGNOSTICS',
      'The property would introduce an original TypeScript error: ' + validation.message);
    return {visualPropertyInsertion: snapshot, visualPropertyInsertionEdit: {
      schemaVersion: 1, status: 'proposed', propertyID: property.id, mode: edit.mode, ...applied,
      source: proposed, sourceSHA256: digest(proposed), start: property.start, length: 0,
      expectedText: '', replacement
    }};
  };
  return {collect, finish};
}
