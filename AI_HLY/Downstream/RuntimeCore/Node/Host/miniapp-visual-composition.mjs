import {createHash} from 'node:crypto';
import path from 'node:path';
import {createMiniAppVisualBindings} from './miniapp-visual-bindings.mjs';

const digest = value => createHash('sha256').update(value, 'utf8').digest('hex');
const hash = value => digest(JSON.stringify(value));
const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const isDigest = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const importOperation = 'TypeScript.codefix.createImportAdder.addImportFromExportedSymbol';

/**
 * An optional consumer of the ORIGINAL SDK exports, checker, import-fix producer
 * and JSX factory. There is no parser, module resolver, catalog or execution
 * engine here. The caller owns the one language service and its snapshot.
 */
export function createMiniAppVisualComposition({ts, checker, sourceFile, source, file, absoluteFile,
  version, engine, compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance,
  isWritable, primitiveType, publicModule, serviceHost, originalPackages, withSourceSnapshot,
  inspectCandidate, validateProposal, componentID}) {
  const context = createMiniAppVisualBindings({ts, checker, sourceFile, source, file, version, engine,
    compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance, isWritable, validateProposal});
  const sourceSHA256 = digest(source);
  const printer = ts.createPrinter({newLine: ts.NewLineKind.LineFeed});
  const components = [], targets = new Map();
  let catalog, anchor, selected, opening, detail, detailCollector, problem;
  const fail = (reasonCode, reason) => { problem = {reasonCode, reason}; };
  const unsafe = type => !type || !!(type.flags & (ts.TypeFlags.Any | ts.TypeFlags.Unknown
    | ts.TypeFlags.Never | ts.TypeFlags.TypeParameter | ts.TypeFlags.Conditional
    | ts.TypeFlags.IndexedAccess | ts.TypeFlags.Substitution));
  const unalias = (symbol, currentChecker = checker) =>
    symbol?.flags & ts.SymbolFlags.Alias ? currentChecker.getAliasedSymbol(symbol) : symbol;
  const symbolIdentity = symbol => {
    const value = unalias(symbol);
    return value && [value.name, (value.getDeclarations() ?? []).map(declaration =>
      [declaration.getSourceFile().fileName, declaration.kind, declaration.getStart(), declaration.end])];
  };
  const identifier = name => typeof name === 'string' && name !== 'default'
    && ts.isIdentifierText(name, ts.ScriptTarget.Latest) && /^[A-Z_$]/.test(name);
  const rawPackageName = name => typeof name !== 'string' || !name || name.startsWith('.')
    || path.isAbsolute(name) || name.includes('\\') || name.includes('\0') ? null
    : name.startsWith('@') ? name.split('/').slice(0, 2).join('/') : name.split('/')[0];
  const tag = name => name.split('.').map(part => ts.factory.createIdentifier(part))
    .reduce((left, right) => left ? ts.factory.createPropertyAccessExpression(left, right) : right);
  const literal = value => typeof value === 'string' ? ts.factory.createStringLiteral(value)
    : typeof value === 'boolean' ? value ? ts.factory.createTrue() : ts.factory.createFalse()
    : value < 0 ? ts.factory.createPrefixUnaryExpression(ts.SyntaxKind.MinusToken, ts.factory.createNumericLiteral(-value))
    : ts.factory.createNumericLiteral(value);

  function existingName(target) {
    for (const symbol of checker.getSymbolsInScope(opening, ts.SymbolFlags.Value | ts.SymbolFlags.Alias)) {
      for (const declaration of symbol.getDeclarations() ?? []) {
        if (declaration.getSourceFile() !== sourceFile || !declaration.name
          || !ts.isIdentifier(declaration.name)
          || checker.resolveName(declaration.name.text, opening, ts.SymbolFlags.Value, false) !== symbol) continue;
        const ordinary = ts.isImportSpecifier(declaration)
          ? !declaration.isTypeOnly && !declaration.parent.parent.isTypeOnly
          : ts.isImportClause(declaration) && !declaration.isTypeOnly;
        if (ordinary && unalias(symbol) === target.symbol) return declaration.name.text;
        if (ts.isNamespaceImport(declaration) && !declaration.parent.isTypeOnly) {
          const module = unalias(symbol);
          const exported = checker.getExportsOfModule(module).find(value =>
            value.name === target.component.name && unalias(value) === target.symbol);
          if (exported) return declaration.name.text + '.' + exported.name;
        }
      }
    }
    return undefined;
  }

  function checkedChanges(changes) {
    if (!Array.isArray(changes) || changes.length !== 1 || changes[0].isNewFile
      || path.resolve(changes[0].fileName ?? '') !== path.resolve(absoluteFile)
      || !Array.isArray(changes[0].textChanges) || !changes[0].textChanges.length) return undefined;
    const imports = sourceFile.statements.filter(ts.isImportDeclaration);
    const firstOther = sourceFile.statements.find(statement => !ts.isImportDeclaration(statement));
    const limit = firstOther?.getStart(sourceFile) ?? source.length;
    const result = [];
    for (const change of changes[0].textChanges) {
      const start = change.span?.start, length = change.span?.length;
      if (!Number.isSafeInteger(start) || !Number.isSafeInteger(length) || start < 0 || length < 0
        || start > source.length || length > source.length - start || typeof change.newText !== 'string'
        || (length === 0 && !change.newText.length)) return undefined;
      const inImport = imports.some(node => start >= node.getStart(sourceFile) && start + length <= node.end);
      const boundary = length === 0 && start <= limit && (start === 0 || start === limit
        || imports.some(node => start === node.end)
        || sourceFile.statements.some(node => start === node.getFullStart()));
      if (!inImport && !boundary) return undefined;
      result.push({start, length, expectedText: source.slice(start, start + length), replacement: change.newText});
    }
    result.sort((a, b) => a.start - b.start);
    if (result.some((item, index) => index > 0
      && item.start <= result[index - 1].start + result[index - 1].length)) return undefined;
    return result;
  }

  function importRecords(fileNode) {
    const records = [];
    for (const declaration of fileNode.statements.filter(ts.isImportDeclaration)) {
      if (!ts.isStringLiteral(declaration.moduleSpecifier)) return undefined;
      const module = declaration.moduleSpecifier.text;
      const attributes = declaration.attributes?.getText(fileNode) ?? '';
      const clause = declaration.importClause;
      if (!clause) { records.push({module, attributes, imported: '', local: '', typeOnly: false}); continue; }
      if (clause.name) records.push({module, attributes, imported: 'default', local: clause.name.text,
        typeOnly: !!clause.isTypeOnly, node: clause.name});
      if (clause.namedBindings && ts.isNamespaceImport(clause.namedBindings)) {
        records.push({module, attributes, imported: '*', local: clause.namedBindings.name.text,
          typeOnly: !!clause.isTypeOnly, node: clause.namedBindings.name});
      } else for (const item of clause.namedBindings?.elements ?? []) {
        records.push({module, attributes, imported: item.propertyName?.text ?? item.name.text,
          local: item.name.text, typeOnly: !!clause.isTypeOnly || !!item.isTypeOnly, node: item.name});
      }
    }
    return records;
  }
  const recordKey = item => JSON.stringify([item.module, item.attributes, item.imported, item.local, item.typeOnly]);
  const withoutTypeKey = item => JSON.stringify([item.module, item.attributes, item.imported, item.local]);
  const changedSource = changes => [...changes].sort((a, b) => b.start - a.start)
    .reduce((text, change) => text.slice(0, change.start) + change.replacement + text.slice(change.start + change.length), source);

  async function authenticateImports(changes, target, localName) {
    if (!changes.length) return true;
    const originalRecords = importRecords(sourceFile);
    if (!originalRecords) return false;
    return withSourceSnapshot(changedSource(changes), async ({program, checker: currentChecker, sourceFile: currentFile}) => {
      if (!currentFile || currentFile.parseDiagnostics.length) return false;
      const statements = node => node.statements.filter(value => !ts.isImportDeclaration(value))
        .map(value => [value.kind, value.getText(node)]);
      if (!same(statements(sourceFile), statements(currentFile))) return false;
      const records = importRecords(currentFile);
      if (!records) return false;
      const originalCounts = new Map(), nextCounts = new Map();
      for (const item of originalRecords) originalCounts.set(recordKey(item), (originalCounts.get(recordKey(item)) ?? 0) + 1);
      for (const item of records) nextCounts.set(recordKey(item), (nextCounts.get(recordKey(item)) ?? 0) + 1);
      for (const item of originalRecords) {
        const exact = nextCounts.get(recordKey(item)) ?? 0;
        if (exact) { nextCounts.set(recordKey(item), exact - 1); continue; }
        // Only the selected component may be promoted by the ORIGINAL import fix.
        const promoted = item.typeOnly && item.local === localName && records.find(next =>
          !next.typeOnly && withoutTypeKey(next) === withoutTypeKey(item));
        if (!promoted) return false;
      }
      let added = 0;
      for (const item of records) {
        const old = originalCounts.get(recordKey(item)) ?? 0;
        if (old) { originalCounts.set(recordKey(item), old - 1); continue; }
        const packageName = rawPackageName(item.module);
        if (!item.node || item.typeOnly || item.local !== localName || !packageName
          || !originalPackages.has(packageName) || item.attributes) return false;
        const resolved = serviceHost.resolveModuleNames([item.module], absoluteFile)[0];
        if (!resolved || !program.getSourceFile(resolved.resolvedFileName)) return false;
        const symbol = unalias(currentChecker.getSymbolAtLocation(item.node), currentChecker);
        const origin = await provenance(symbol);
        if (!origin || !same(origin, target.component.provenance)
          || !same(symbolIdentity(symbol), target.identity)) return false;
        added += 1;
      }
      return added === 1;
    });
  }

  async function importsFor(target) {
    const existing = existingName(target);
    if (existing) return {localName: existing, operation: 'existing-binding', changes: []};
    if (checker.resolveName(target.component.name, opening, ts.SymbolFlags.Value | ts.SymbolFlags.Alias, false)) {
      return {reasonCode: 'COMPONENT_NAME_CONFLICT', reason: 'This component name is already bound in this scope.'};
    }
    if (typeof ts.codefix?.createImportAdder !== 'function'
      || typeof ts.textChanges?.ChangeTracker?.with !== 'function'
      || typeof ts.formatting?.getFormatContext !== 'function') {
      return {reasonCode: 'ORIGINAL_IMPORT_API_UNAVAILABLE', reason: 'This compiler does not expose its original explicit-symbol import producer.'};
    }
    const preferences = {importModuleSpecifierPreference: 'non-relative', allowTextChangesInNewFiles: false};
    const adder = ts.codefix.createImportAdder(sourceFile, serviceHost.getProgram(), preferences,
      serviceHost, serviceHost.getCancellationToken?.());
    adder.addImportFromExportedSymbol(target.exported, false);
    if (!adder.hasFixes()) return {reasonCode: 'ORIGINAL_IMPORT_UNAVAILABLE', reason: 'The original compiler did not provide an import for this SDK component.'};
    const actions = ts.textChanges.ChangeTracker.with({host: serviceHost, preferences,
      formatContext: ts.formatting.getFormatContext({}, serviceHost)}, tracker => adder.writeFixes(tracker));
    const changes = checkedChanges(actions);
    if (!changes || !await authenticateImports(changes, target, target.component.name)) {
      return {reasonCode: 'UNSUPPORTED_IMPORT_EDIT', reason: 'The original import action is not a same-file, authenticated SDK import.'};
    }
    return {localName: target.component.name, operation: importOperation, changes};
  }

  const collect = async ({selected: selectedNode, opening: openingNode, propsType, counts}) => {
    selected = selectedNode; opening = openingNode;
    try {
      if (engine !== 'expo' || !visual.selection || !sourceFile || !checker) return;
      if ([...counts.values()].some(count => count !== 1)) return fail('DUPLICATE_ATTRIBUTE', 'Resolve duplicate attributes before adding a child.');
      if (sourceFile.parseDiagnostics.some(diagnostic => diagnostic.start >= selected.getStart(sourceFile)
        && diagnostic.start <= selected.end)) return fail('INCOMPLETE_JSX', 'Complete this JSX element before adding a child.');
      if (opening.attributes.properties.some(attribute => attribute.name?.getText(sourceFile) === 'children')) {
        return fail('EXPLICIT_CHILDREN_PROPERTY', 'This parent supplies children through a property; use its original source editor.');
      }
      const children = propsType?.getProperty('children');
      const childrenType = children && checker.getTypeOfSymbolAtLocation(children, opening);
      const jsxType = checker.getTypeAtLocation(selected);
      if (unsafe(childrenType) || unsafe(jsxType)) return fail('NO_TYPED_CHILD_SLOT', 'The original component does not expose a resolved JSX child slot.');
      const elementType = checker.getIndexTypeOfType(childrenType, ts.IndexKind.Number);
      if (!checker.isTypeAssignableTo(jsxType, childrenType)
        && (unsafe(elementType) || !checker.isTypeAssignableTo(jsxType, elementType))) {
        return fail('INCOMPATIBLE_CHILD_SLOT', 'The original children type does not accept a JSX component.');
      }
      if (ts.isJsxSelfClosingElement(selected)) {
        if (source.slice(selected.end - 2, selected.end) !== '/>') return fail('INCOMPLETE_JSX', 'The original self-closing element is incomplete.');
        anchor = {start: selected.end - 2, length: 2, expectedText: '/>', kind: 'self-closing',
          closingText: printer.printNode(ts.EmitHint.Unspecified, ts.factory.createJsxClosingElement(opening.tagName), sourceFile)};
      } else {
        anchor = {start: selected.closingElement.getStart(sourceFile), length: 0, expectedText: '', kind: 'children', closingText: ''};
      }
      const moduleFile = typeof publicModule === 'string' ? serviceHost.getProgram()?.getSourceFile(publicModule) : undefined;
      const moduleSymbol = moduleFile && checker.getSymbolAtLocation(moduleFile);
      const moduleOrigin = await provenance(moduleSymbol);
      if (!moduleSymbol || !moduleOrigin) return fail('SDK_EXPORTS_UNAVAILABLE', 'The original public Expo SDK exports are unavailable in this program.');
      catalog = {moduleName: '@hanlin/expo-ui', provenance: moduleOrigin};
      for (const exported of checker.getExportsOfModule(moduleSymbol)) {
        if (!identifier(exported.name)) continue;
        const symbol = unalias(exported), type = checker.getTypeOfSymbolAtLocation(exported, opening);
        const signatures = checker.getSignaturesOfType(type, ts.SignatureKind.Call);
        if (signatures.length !== 1 || signatures[0].typeParameters?.length || signatures[0].parameters.length > 1) continue;
        const signature = signatures[0], returned = checker.getNonNullableType(checker.getReturnTypeOfSignature(signature));
        if (unsafe(returned) || !checker.isTypeAssignableTo(returned, jsxType)) continue;
        const origin = await provenance(symbol);
        if (!origin) continue;
        const identity = symbolIdentity(symbol), typeText = checker.typeToString(type);
        const component = {id: hash([sourceSHA256, file, version, visual.selection, catalog, exported.name, origin, identity, typeText]),
          name: exported.name, type: typeText, documentation: ts.displayPartsToString(symbol.getDocumentationComment(checker)), provenance: origin};
        const props = signature.parameters[0] && checker.getTypeOfSymbolAtLocation(signature.parameters[0],
          signature.parameters[0].valueDeclaration ?? moduleFile);
        components.push(component); targets.set(component.id, {component, exported, symbol, identity, props});
      }
      components.sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
      if (componentID === undefined) return;
      const target = targets.get(componentID);
      if (!target) return fail('UNKNOWN_COMPONENT', 'The selected original SDK export is no longer available.');
      const imports = await importsFor(target);
      if (imports.reasonCode) {
        detail = {componentID, status: 'unsupported', reasonCode: imports.reasonCode, reason: imports.reason};
        return;
      }
      if (target.props && unsafe(target.props)) {
        detail = {componentID, status: 'unsupported', reasonCode: 'UNRESOLVED_PROPS', reason: 'The original component requires unresolved properties.'}; return;
      }
      detailCollector = createMiniAppVisualBindings({ts, checker, sourceFile, source, file, version, engine,
        compilerVersion, manifestSHA256, appleTypesSHA256, visual, provenance, isWritable, validateProposal});
      const capabilities = [], fieldTypes = new Map(), unsupported = [];
      let content;
      for (const property of target.props?.getProperties() ?? []) {
        const type = checker.getTypeOfSymbolAtLocation(property, property.valueDeclaration ?? opening);
        const required = !(property.flags & ts.SymbolFlags.Optional);
        if (property.name === 'children') {
          const origin = await provenance(property);
          const acceptsText = !!origin && !unsafe(type) && checker.isTypeAssignableTo(checker.getStringType(), type);
          content = {required, acceptsText, type: checker.typeToString(type), ...(origin ? {provenance: origin} : {})};
          if (required && (!acceptsText || !origin)) unsupported.push({name: 'children', reasonCode: 'UNSUPPORTED_REQUIRED_CHILDREN',
            reason: 'The required original children type cannot be supplied as text in this insertion.'});
          continue;
        }
        if (!required) continue;
        if (!/^[A-Za-z_$][\w$]*$/.test(property.name)) {
          unsupported.push({name: property.name, reasonCode: 'UNSUPPORTED_PROPERTY_NAME', reason: 'This required property cannot be printed as a supported JSX attribute.'}); continue;
        }
        await detailCollector.append({name: property.name, symbol: property, type,
          spanNode: opening.attributes, implicit: true, jsx: true});
        fieldTypes.set(property.name, {type, shape: primitiveType(type)});
      }
      detail = {componentID, status: 'supported', localName: imports.localName, importOperation: imports.operation,
        imports: imports.changes, anchor, content, capabilities, unsupported, fieldTypes};
    } catch (error) { fail('COMPOSITION_INSPECTION_FAILED', 'The original compiler could not inspect child composition: ' + error.message); }
  };

  const finish = async edit => {
    if (engine !== 'expo') fail('UNSUPPORTED_ENGINE', 'Child composition supports original Expo JSX.');
    const base = (await context.finish()).visualBindings;
    const authenticated = base.status === 'supported' && engine === 'expo' && !problem && !!anchor && !!catalog;
    const snapshot = {schemaVersion: 1, status: authenticated ? 'supported' : 'unsupported', context: base,
      ...(authenticated ? {catalog, components, anchor} : {components: [], ...problem,
        ...(!problem ? {reasonCode: base.reasonCode, reason: base.reason} : {})})};
    const reject = (code, message) => ({visualComposition: snapshot,
      visualCompositionEdit: {schemaVersion: 1, status: 'rejected', code, message}});
    if (authenticated && detail) {
      if (detail.status === 'supported') {
        const fields = (await detailCollector.finish()).visualBindings;
        for (const property of fields.properties) {
          const shape = detail.fieldTypes.get(property.name)?.shape;
          detail.capabilities.push({propertyID: property.id, required: true,
            literalKinds: [...(shape?.kinds ?? [])], broadLiteralKinds: [...(shape?.broad ?? [])], choices: shape?.choices ?? []});
          if (!shape && !property.candidates.length) detail.unsupported.push({name: property.name,
            reasonCode: 'NO_REQUIRED_VALUE', reason: 'No supported literal or compatible existing value supplies this required property.'});
        }
        detail.unsupported.push(...fields.unsupportedProperties.filter(item => detail.fieldTypes.has(item.name)));
        const properties = {schemaVersion: 1, status: 'supported', bindings: fields,
          capabilities: detail.capabilities, unsupportedProperties: detail.unsupported};
        const {fieldTypes, capabilities, unsupported, ...visible} = detail;
        snapshot.detail = {...visible, fields: properties,
          ...(unsupported.length ? {status: 'unsupported', reasonCode: 'UNSUPPORTED_REQUIRED_VALUE',
            reason: 'Supply this component’s unsupported required values in its original source editor.'} : {})};
        snapshot.detail.id = hash(snapshot.detail);
      } else snapshot.detail = {...detail, id: hash(detail)};
    }
    if (edit === undefined) return {visualComposition: snapshot};
    const keys = new Set(['schemaVersion', 'version', 'sourceSHA256', 'manifestSHA256', 'appleTypesSHA256',
      'componentID', 'detailID', 'inputs', 'content']);
    if (!isObject(edit) || Object.keys(edit).some(key => !keys.has(key)) || edit.schemaVersion !== 1
      || !isDigest(edit.componentID) || !isDigest(edit.detailID) || !Array.isArray(edit.inputs)
      || (edit.content !== undefined && typeof edit.content !== 'string')) {
      return reject('MINIAPP_COMPOSITION_INVALID_EDIT', 'The child composition request is not supported.');
    }
    if (edit.version !== version || edit.sourceSHA256 !== sourceSHA256)
      return reject('MINIAPP_COMPOSITION_STALE_SOURCE', 'The source changed after composition was inspected.');
    if (edit.manifestSHA256 !== manifestSHA256 || edit.appleTypesSHA256 !== appleTypesSHA256)
      return reject('MINIAPP_COMPOSITION_STALE_SDK', 'The original SDK changed after composition was inspected.');
    const actual = snapshot.detail, target = targets.get(edit.componentID);
    if (!authenticated || !actual || actual.status !== 'supported' || !target
      || actual.componentID !== edit.componentID || actual.id !== edit.detailID)
      return reject('MINIAPP_COMPOSITION_UNSUPPORTED_TARGET', 'The original component, required values or import action changed.');
    const properties = actual.fields.bindings.properties;
    if (edit.inputs.length !== properties.length || new Set(edit.inputs.map(value => value?.propertyID)).size !== properties.length)
      return reject('MINIAPP_COMPOSITION_REQUIRED_VALUES', 'Supply each original required property exactly once.');
    const inputKeys = new Set(['propertyID', 'mode', 'candidateID', 'literalKind', 'value']);
    const attributes = [];
    for (const property of properties) {
      const input = edit.inputs.find(value => value?.propertyID === property.id);
      if (!isObject(input) || Object.keys(input).some(key => !inputKeys.has(key)))
        return reject('MINIAPP_COMPOSITION_INVALID_VALUE', 'The property input is not supported.');
      let expression;
      if (input.mode === 'literal') {
        const shape = detail.fieldTypes.get(property.name)?.shape;
        if (!shape || input.candidateID !== undefined || input.literalKind !== typeof input.value
          || !shape.kinds.has(input.literalKind) || (input.literalKind === 'number' && !Number.isFinite(input.value))
          || (!shape.broad.has(input.literalKind) && !shape.choices.some(value => value === input.value)))
          return reject('MINIAPP_COMPOSITION_INVALID_VALUE', 'The literal does not satisfy the original property type.');
        expression = literal(input.value);
      } else if (input.mode === 'binding') {
        const candidate = property.candidates.find(value => value.id === input.candidateID);
        if (!candidate || input.literalKind !== undefined || input.value !== undefined)
          return reject('MINIAPP_COMPOSITION_INVALID_VALUE', 'The original compatible value is no longer available.');
        expression = ts.factory.createIdentifier(candidate.name);
      } else return reject('MINIAPP_COMPOSITION_INVALID_VALUE', 'Choose a literal or an existing compatible value.');
      attributes.push(ts.factory.createJsxAttribute(ts.factory.createIdentifier(property.name),
        ts.factory.createJsxExpression(undefined, expression)));
    }
    if ((actual.content?.required && edit.content === undefined)
      || (edit.content !== undefined && !actual.content?.acceptsText))
      return reject('MINIAPP_COMPOSITION_REQUIRED_CHILDREN', 'The original children type does not accept this content.');
    const name = tag(actual.localName), attrs = ts.factory.createJsxAttributes(attributes);
    const child = edit.content === undefined ? ts.factory.createJsxSelfClosingElement(name, undefined, attrs)
      : ts.factory.createJsxElement(ts.factory.createJsxOpeningElement(name, undefined, attrs),
        [ts.factory.createJsxExpression(undefined, ts.factory.createStringLiteral(edit.content))],
        ts.factory.createJsxClosingElement(name));
    const printed = printer.printNode(ts.EmitHint.Unspecified, child, sourceFile);
    const parentClose = anchor.closingText;
    const prefix = anchor.kind === 'self-closing' ? '>\n' : '\n';
    const replacement = prefix + printed + '\n' + (anchor.kind === 'self-closing' ? parentClose : '');
    const childChange = {...anchor, replacement};
    const changes = [...actual.imports, childChange].sort((a, b) => a.start - b.start);
    if (changes.some((item, index) => index > 0 && item.start <= changes[index - 1].start + changes[index - 1].length))
      return reject('MINIAPP_COMPOSITION_OVERLAPPING_EDITS', 'The original import and JSX edits overlap.');
    const proposed = changedSource(changes), start = changes[0].start;
    const end = Math.max(...changes.map(change => change.start + change.length));
    const delta = changes.reduce((sum, change) => sum + change.replacement.length - change.length, 0);
    const boundedReplacement = proposed.slice(start, end + delta);
    const validation = await validateProposal(proposed, {start, length: end - start, replacement: boundedReplacement});
    if (!validation.accepted) return reject('MINIAPP_COMPOSITION_NEW_DIAGNOSTICS',
      'The child would introduce an original TypeScript error: ' + validation.message);
    const importDelta = actual.imports.filter(item => item.start < anchor.start)
      .reduce((sum, item) => sum + item.replacement.length - item.length, 0);
    const caret = anchor.start + importDelta + prefix.length + 1;
    const inspected = await withSourceSnapshot(proposed, async () => inspectCandidate(caret));
    if (!inspected.visual?.selection || !same(inspected.visual.selection.provenance, target.component.provenance)
      || inspected.visual.selection.name !== actual.localName
      || !['supported', 'unsupported'].includes(inspected.visual.status)
      || (inspected.visual.status === 'unsupported' && inspected.visual.reasonCode !== 'NO_EDITABLE_PROPERTIES')) {
      return reject('MINIAPP_COMPOSITION_UNVERIFIED_RESULT', 'The original inspector did not authenticate the inserted SDK component.');
    }
    return {visualComposition: snapshot, visualCompositionEdit: {schemaVersion: 1, status: 'proposed',
      componentID: edit.componentID, detailID: edit.detailID, inputs: edit.inputs,
      ...(edit.content !== undefined ? {content: edit.content} : {}), importOperation: actual.importOperation,
      imports: actual.imports, childChange, caret, source: proposed, sourceSHA256: digest(proposed),
      start, length: end - start, expectedText: source.slice(start, end), replacement: boundedReplacement}};
  };
  return {collect, finish};
}
