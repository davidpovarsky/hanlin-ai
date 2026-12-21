//
//  ScriptWidgetRuntime.swift
//  ScriptWidget
//
//  Created by everettjf on 2020/10/11.
//

import Foundation
import HanlinPlatformContracts
import JavaScriptCore
import Combine
import CryptoKit
#if os(iOS)
import UIKit
#endif

/// Immutable bundled support scripts are shared within a process. Keeping this
/// cache small avoids repeatedly allocating the 57 KiB compatibility library,
/// while deliberately excluding Babel's multi-megabyte bundle from permanent
/// memory unless a cache miss actually requires compilation.
enum ScriptWidgetSupportScriptCache {
    private static let cache = NSCache<NSString, NSString>()

    static func read(_ fileName: String, loader: () -> String?) -> String? {
        if let cached = cache.object(forKey: fileName as NSString) {
            return cached as String
        }
        guard let value = loader() else { return nil }
        if fileName != "core.js" {
            cache.setObject(value as NSString, forKey: fileName as NSString, cost: value.utf8.count)
            cache.totalCostLimit = 512 * 1_024
            cache.countLimit = 8
        }
        return value
    }

    static func removeAll() {
        cache.removeAllObjects()
    }
}

enum ScriptWidgetMemoryPressure {
    private static let lock = NSLock()
    private static var installed = false
    private static var observer: NSObjectProtocol?

    static func install() {
        lock.lock()
        defer { lock.unlock() }
        guard !installed else { return }
        installed = true
#if os(iOS)
        observer = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { _ in
            releaseCaches()
        }
#endif
    }

    static func releaseCaches() {
        ScriptWidgetSupportScriptCache.removeAll()
        ScriptWidgetTranspileCache.removeAllMemory()
        // Native image cache belongs to the Hanlin renderer module.
    }
}


enum ScriptWidgetRuntimeContract {
    static let apiVersion = ScriptWidgetBuildContract.nativeRuntimeAPIVersion
    static let globalAPIs = [
        "$alarms", "$bluetooth", "$calendar", "$component", "$console", "$contacts",
        "$device", "$documents", "$dynamic_island", "$element", "$error",
        "$fetch", "$file", "$getenv", "$health", "$home",
        "$http", "$icloud", "$import", "$location", "$maps",
        "$music", "$notifications", "$photos", "$reminders", "$render",
        "$runtime", "$services", "$settings", "$storage", "$system", "$weather",
        "$xml", "console", "fetch"
    ]

    static func validateSource(_ source: String, limits: HanlinScriptExecutionLimits = .unbounded) -> ScriptWidgetError? {
        validateByteCount(source.utf8.count, maximum: limits.maximumSourceBytes, label: "Source")
    }

    static func validateTranspiled(_ source: String, limits: HanlinScriptExecutionLimits = .unbounded) -> ScriptWidgetError? {
        validateByteCount(source.utf8.count, maximum: limits.maximumPreparedSourceBytes, label: "Prepared script")
    }

    private static func validateByteCount(_ count: Int, maximum: Int?, label: String) -> ScriptWidgetError? {
        guard let maximum, count > maximum else { return nil }
        return .resourceLimit("\(label) exceeds the caller-selected \(maximum)-byte limit")
    }

    static func javascriptDescriptor(limits: HanlinScriptExecutionLimits = .unbounded) -> [String: Any] {
        [
            "apiVersion": apiVersion,
            "limits": [
                "sourceBytes": limits.maximumSourceBytes.map { $0 as Any } ?? NSNull(),
                "transpiledBytes": limits.maximumPreparedSourceBytes.map { $0 as Any } ?? NSNull(),
                "executionMilliseconds": limits.timeoutMilliseconds.map { $0 as Any } ?? NSNull(),
                "compileMilliseconds": limits.compileTimeoutMilliseconds.map { $0 as Any } ?? NSNull(),
                "outputBytes": limits.maximumOutputBytes.map { $0 as Any } ?? NSNull(),
                "elementNodes": limits.maximumElementNodes.map { $0 as Any } ?? NSNull(),
                "elementDepth": limits.maximumElementDepth.map { $0 as Any } ?? NSNull(),
                "propsPerElement": limits.maximumPropertiesPerElement.map { $0 as Any } ?? NSNull(),
                "materialBackgrounds": limits.maximumMaterialBackgrounds.map { $0 as Any } ?? NSNull(),
                "systemDataQueries": NSNull(),
            ] as [String: Any],
        ]
    }

    static func validateOutput(_ roots: [ScriptWidgetRuntimeElement],
                               session: ScriptWidgetExecutionSession) -> ScriptWidgetError? {
        guard let maximum = session.limits.maximumOutputBytes else { return nil }
        var stack = roots.reversed().map { ($0, false) }
        var records: [ObjectIdentifier: [String: Any]] = [:]
        do {
            while let (element, visited) = stack.popLast() {
                guard session.isActive else { return session.failure }
                if visited {
                    let children = try HanlinOriginalScriptWidgetSession.flattenedChildValues(element.getChildren())
                    let values: [Any] = children.map { child in
                        if let element = child as? ScriptWidgetRuntimeElement { return records[ObjectIdentifier(element)]! }
                        return child
                    }
                    records[ObjectIdentifier(element)] = ["tag": element.tagAsString() ?? "",
                        "props": element.getProps(), "children": values]
                } else {
                    stack.append((element, true))
                    for child in element.childrenAsElements().reversed() { stack.append((child, false)) }
                }
            }
            let payload = roots.map { records[ObjectIdentifier($0)]! }
            let bytes = try HanlinOriginalScriptWidgetSession.jsonData(payload)
            return bytes.count <= maximum ? nil : .resourceLimit("Widget result exceeds the caller-selected output byte limit")
        } catch { return .scriptError("Foundation could not encode the widget output: " + error.localizedDescription) }
    }

    static func validateElementTree(_ root: ScriptWidgetRuntimeElement,
                                   session: ScriptWidgetExecutionSession) -> ScriptWidgetError? {
        enum Step {
            case enter(Any, Int)
            case leave(AnyObject)
        }
        let limits = session.limits
        var count = 0, materials = 0
        var active: Set<ObjectIdentifier> = []
        var stack: [Step] = [.enter(root, 1)]
        while let step = stack.popLast() {
            guard session.isActive else { return session.failure }
            switch step {
            case let .leave(value): active.remove(ObjectIdentifier(value))
            case let .enter(value, depth):
                if let element = value as? ScriptWidgetRuntimeElement {
                    let id = ObjectIdentifier(element)
                    guard active.insert(id).inserted else { return .scriptError("Element tree contains a cycle") }
                    stack.append(.leave(element))
                    if let maximum = limits.maximumElementDepth, depth > maximum {
                        return .resourceLimit("Element tree exceeds the caller-selected depth of \(maximum)")
                    }
                    count += 1
                    if let maximum = limits.maximumElementNodes, count > maximum {
                        return .resourceLimit("Element tree exceeds the caller-selected \(maximum)-node limit")
                    }
                    if let maximum = limits.maximumPropertiesPerElement, element.getProps().count > maximum {
                        return .resourceLimit("Element exceeds the caller-selected \(maximum)-property limit")
                    }
                    if element.tagAsString()?.lowercased() != "spacer",
                       ["ultraThin", "thin", "regular", "thick", "ultraThick"].contains(element.getPropString("backgroundMaterial") ?? "") {
                        materials += 1
                        if let maximum = limits.maximumMaterialBackgrounds, materials > maximum {
                            return .resourceLimit("Element tree exceeds the caller-selected \(maximum)-material limit")
                        }
                    }
                    for child in element.getChildren().reversed() { stack.append(.enter(child, depth + 1)) }
                } else if let array = value as? NSArray {
                    let id = ObjectIdentifier(array)
                    guard active.insert(id).inserted else { return .scriptError("Element child array contains a cycle") }
                    stack.append(.leave(array))
                    for index in (0..<array.count).reversed() { stack.append(.enter(array.object(at: index), depth)) }
                }
            }
        }
        return nil
    }
}

/// The original XML-to-object bridge follows caller-selected execution limits. XML input is untrusted even when
/// it comes from a declared network host or a package resource.
private final class ScriptWidgetXMLParser: NSObject, XMLParserDelegate {
    private let session: ScriptWidgetExecutionSession?
    private var limits: HanlinScriptExecutionLimits { session?.limits ?? .unbounded }
    private init(session: ScriptWidgetExecutionSession?) { self.session = session }

    private final class Node {
        let name: String
        let attributes: [String: String]
        var text = ""
        var children: [Node] = []

        init(name: String, attributes: [String: String]) {
            self.name = name
            self.attributes = attributes
        }

        var object: [String: Any] {
            var stack: [(Node, Bool)] = [(self, false)]
            var results: [ObjectIdentifier: [String: Any]] = [:]
            while let (node, visited) = stack.popLast() {
                if visited {
                    let children = node.children.map { results.removeValue(forKey: ObjectIdentifier($0))! }
                    results[ObjectIdentifier(node)] = ["name": node.name, "attributes": node.attributes,
                                                       "text": node.text, "children": children]
                } else {
                    stack.append((node, true))
                    for child in node.children.reversed() { stack.append((child, false)) }
                }
            }
            return results[ObjectIdentifier(self)]!
        }
    }

    private var stack: [Node] = []
    private var root: Node?
    private var nodeCount = 0
    private var textBytes = 0
    private var failure: String?

    static func parse(_ source: String, session: ScriptWidgetExecutionSession?) -> String {
        if let maximum = session?.limits.maximumSourceBytes, source.utf8.count > maximum {
            return response(error: "XML exceeds the caller-selected source byte limit")
        }
        // DTDs and entities are unnecessary for widget data feeds. Reject them
        // before libxml sees the input, in addition to disabling resolution.
        guard source.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil,
              source.range(of: "<!ENTITY", options: .caseInsensitive) == nil else {
            return response(error: "XML DTDs and entity declarations are not supported")
        }
        let delegate = ScriptWidgetXMLParser(session: session)
        let parser = XMLParser(data: Data(source.utf8))
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.allowedExternalEntityURLs = []
        guard parser.parse(), delegate.failure == nil, let root = delegate.root else {
            return response(error: delegate.failure ?? parser.parserError?.localizedDescription ?? "Invalid XML")
        }
        return response(value: root.object, maximumBytes: session?.limits.maximumOutputBytes)
    }

    private static func response(value: [String: Any]? = nil, error: String? = nil, maximumBytes: Int? = nil) -> String {
        var payload: [String: Any] = ["ok": error == nil]
        if let value { payload["value"] = value }
        if let error { payload["error"] = error }
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let string = String(data: data, encoding: .utf8) else {
            return "{\"ok\":false,\"error\":\"Invalid XML\"}"
        }
        if let maximumBytes, data.count > maximumBytes {
            return response(error: "XML result exceeds the caller-selected output byte limit")
        }
        return string
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String]) {
        nodeCount += 1
        guard session?.isActive ?? true,
              limits.maximumElementNodes.map({ nodeCount <= $0 }) ?? true,
              limits.maximumElementDepth.map({ stack.count < $0 }) ?? true else {
            failure = session?.isActive == false ? "XML execution was cancelled" : "XML exceeds the caller-selected element node or depth limit"
            parser.abortParsing()
            return
        }
        let node = Node(name: elementName, attributes: attributeDict)
        if let parent = stack.last { parent.children.append(node) }
        else { root = node }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        textBytes += string.utf8.count
        guard session?.isActive ?? true, limits.maximumOutputBytes.map({ textBytes <= $0 }) ?? true else {
            failure = session?.isActive == false ? "XML execution was cancelled" : "XML text exceeds the caller-selected output limit"
            parser.abortParsing()
            return
        }
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard let text = String(data: CDATABlock, encoding: .utf8) else {
            failure = "Invalid XML"
            parser.abortParsing()
            return
        }
        self.parser(parser, foundCharacters: text)
    }
}

extension JSContext {
    subscript(key: String) -> Any {
        get {
            return self.objectForKeyedSubscript(key)!
        }
        set {
            self.setObject(newValue, forKeyedSubscript: key as NSCopying & NSObjectProtocol)
        }
    }
}

/*

 // $dynamic_island is for dynamic island
 // on iPhone 14 Pro/ProMax and iOS16.1+
 // $dynamic_island({
 //     expanded: {
 //         leading: <text>leading</text>,
 //         trailing: <text>trailing</text>,
 //         center: <text>center</text>,
 //         bottom: <text>bottom</text>,
 //     },
 //     compactLeading: <text>compactLeading</text>,
 //     compactTrailing: <text>compactTrailing</text>,
 //     minimal: <text>minimal</text>,
 // });

 */


struct ScriptWidgetDynamicIslandRuntimeElement {
    struct ExpandedElement {
        public let leading: ScriptWidgetRuntimeElement?
        public let trailing: ScriptWidgetRuntimeElement?
        public let center: ScriptWidgetRuntimeElement?
        public let bottom: ScriptWidgetRuntimeElement?
    }

    public let expanded: ExpandedElement
    public let compactLeading: ScriptWidgetRuntimeElement
    public let compactTrailing: ScriptWidgetRuntimeElement
    public let minimal: ScriptWidgetRuntimeElement

    init(expanded: ExpandedElement, compactLeading: ScriptWidgetRuntimeElement, compactTrailing: ScriptWidgetRuntimeElement, minimal: ScriptWidgetRuntimeElement) {
        self.expanded = expanded
        self.compactLeading = compactLeading
        self.compactTrailing = compactTrailing
        self.minimal = minimal
    }

    init(text: String) {
        let textElement = ScriptWidgetRuntimeElement(tagString: "text", props: ["font":"footnote"], children: [text])
        self.expanded = ExpandedElement(leading: nil, trailing: nil, center: textElement, bottom: nil)
        self.compactLeading = textElement
        self.compactTrailing = textElement
        self.minimal = textElement
    }
}

enum ScriptWidgetCompiler {
    /// Bump whenever the wrapper or Babel preset changes. Keeping this value in
    /// the manifest lets Widget processes validate compiled output without
    /// reading and hashing the 2.7 MiB Babel bundle on every cold launch.
    static let fingerprint = ScriptWidgetBuildContract.compilerFingerprint

    static func wrappedSource(_ source: String, callFunction: String = "") -> String {
        var result = "async function $main() { try {"
        result += source
        // A source may end in a `//` comment without a line break; what follows
        // must not become part of that comment. A line break at the end moves
        // no line number of the source. The fingerprint is not bumped for it:
        // every artifact compiled before stays correct for its source.
        result += "\n"
        if !callFunction.isEmpty { result += "await \(callFunction)();" }
        result += "} catch(e){ console.error(e); $error(`${e}`) } }"
        return result
    }

    static func compile(
        _ source: String,
        babelContent: String,
        limits: HanlinScriptExecutionLimits = .unbounded,
        isActive: @escaping () -> Bool = { true }
    ) -> Result<String, ScriptWidgetError> {
        guard limits.maximumMemoryBytes == nil else {
            return .failure(.resourceLimit("Public JavaScriptCore does not support an enforceable per-context memory limit"))
        }
        guard let context = JSContext() else {
            return .failure(.internalError("Unable to create compiler context"))
        }
        let deadline = limits.compileTimeoutMilliseconds.map { ContinuousClock.now.advanced(by: .milliseconds($0)) }
        let withinDeadline: @convention(block) () -> Bool = {
            isActive() && (deadline.map { ContinuousClock.now < $0 } ?? true)
        }
        context["__scriptWidgetCompileActive"] = unsafeBitCast(withinDeadline, to: JSValue.self)
        guard withinDeadline() else {
            return .failure(.resourceLimit("Compilation exceeded its time limit"))
        }
        var exceptionInfo: String?
        context.exceptionHandler = { _, exception in
            exceptionInfo = ScriptWidgetRuntime.describeException(exception)
        }
        context.evaluateScript(babelContent)
        context.evaluateScript("""
            function ScriptWidgetTransform(input) {
                const guardName = '__scriptWidgetCheckExecution';
                const dynamicName = '__scriptWidgetPrepareEval';
                const indirectName = '__scriptWidgetIndirectEval';
                const resolveName = '__scriptWidgetResolveEval';
                const plugin = function({ types: t }) {
                    const check = () => t.expressionStatement(t.callExpression(t.identifier(guardName), []));
                    const guardBody = path => {
                        path.ensureBlock();
                        path.get('body').unshiftContainer('body', check());
                    };
                    return { visitor: {
                        // Reserve the guard name in ALL scopes, including catch
                        // parameters, imports and destructuring.
                        Program(path) {
                            path.traverse({
                                Identifier(identifier) {
                                    if (!__scriptWidgetCompileActive()) throw new Error('Compilation time limit exceeded');
                                    if ([guardName, dynamicName, indirectName, resolveName].includes(identifier.node.name)) {
                                        throw new Error('Reserved runtime identifier: ' + identifier.node.name);
                                    }
                                }
                            });
                        },
                        CallExpression: { exit(path) {
                            if (t.isIdentifier(path.node.callee, { name: 'eval' }) && !path.scope.getBinding('eval') && path.node.arguments.length && !t.isSpreadElement(path.node.arguments[0])) {
                                path.node.arguments[0] = t.callExpression(t.identifier(dynamicName), [path.node.arguments[0], t.identifier('eval')]);
                            }
                        } },
                        ReferencedIdentifier(path) {
                            if (path.node.name !== 'eval' || path.scope.getBinding('eval')) return;
                            if (path.parentPath.isCallExpression() && path.parentPath.node.callee === path.node) return;
                            path.replaceWith(t.callExpression(t.identifier(resolveName), [t.identifier('eval')]));
                            path.skip();
                        },
                        'Loop|Function': { exit: guardBody },
                        CatchClause: { exit(path) { path.get('body').unshiftContainer('body', check()); } },
                        TryStatement: { exit(path) {
                            if (path.node.finalizer) path.get('finalizer').unshiftContainer('body', check());
                        } }
                    } };
                };
                return Babel.transform(input, { sourceType: 'script', presets: ['scriptwidget'], plugins: [plugin] }).code;
            }
            """)
        let transformed = context.objectForKeyedSubscript("ScriptWidgetTransform")?
            .call(withArguments: [source])
        if !withinDeadline() {
            return .failure(.resourceLimit("Compilation cancelled or exceeded its caller-selected time limit"))
        }
        guard let output = transformed?.toString() else {
            return .failure(.transformError(exceptionInfo ?? "Transform result is nil"))
        }
        if let exceptionInfo { return .failure(.scriptException(exceptionInfo)) }
        if let error = ScriptWidgetRuntimeContract.validateTranspiled(output, limits: limits) { return .failure(error) }
        return .success(output)
    }
}

enum ScriptWidgetPrecompiler {
    private static let queue = DispatchQueue(label: "scriptwidget.precompiler", qos: .utility)

    static func install() {
        ScriptWidgetPrecompileCoordinator.install { package, source in
            schedule(package: package, source: source)
        }
    }

    static func schedule(package: ScriptWidgetPackage, source: String) {
        queue.async {
            _ = compileNow(package: package, source: source)
        }
    }

    @discardableResult
    static func compileNow(package: ScriptWidgetPackage, source: String) -> Result<ScriptWidgetCompiledArtifact, ScriptWidgetError> {
        if let existing = ScriptWidgetCompiledArtifactStore.load(package: package, source: source) {
            return .success(existing)
        }
        guard let babel = ScriptManager.readBundleFile(bundle: "support", fileName: "core.js") else {
            return .failure(.internalError("Babel file not found"))
        }
        let wrapped = ScriptWidgetCompiler.wrappedSource(source)
        switch ScriptWidgetCompiler.compile(wrapped, babelContent: babel) {
        case .failure(let error):
            // The previous valid artifact is deliberately preserved.
            return .failure(error)
        case .success(let output):
            guard ScriptWidgetCompiledArtifactStore.save(package: package, source: source, javaScript: output),
                  let artifact = ScriptWidgetCompiledArtifactStore.load(package: package, source: source) else {
                return .failure(.internalError("Unable to persist compiled artifact"))
            }
            return .success(artifact)
        }
    }
}


class ScriptWidgetRuntime {
    /// Native validation hosts may replace system-data APIs before user code runs.
    /// Never exposed to JavaScript; normal apps and extensions leave this nil.
    var validationHostInstaller: ((JSContext) -> Void)?

    private let runtimeContext: JSContext
    private let publisherLane = ScriptWidgetPublisherLane()

    private var environments : [String:String]
    private var package : ScriptWidgetPackage
    private var performanceTrace: ScriptWidgetRuntimeTrace?

    init(package: ScriptWidgetPackage, environments: [String:String], executionSnapshot: ScriptWidgetExecutionSnapshot? = nil, isDarkMode: Bool? = nil, isUserInitiatedAction: Bool = false, hostContext: JSContext? = nil,
         limits: HanlinScriptExecutionLimits = .unbounded) {
        self.runtimeContext = hostContext ?? JSContext()!
        let executionPackage = executionSnapshot?.package ?? package
        self.package = executionPackage
        var resolvedEnvironment = environments
        if environments["timeline-date"] == nil, let schedule = executionPackage.readManifest()?.timeline, schedule.isValid {
            let now = Date()
            let plan = ScriptWidgetTimelinePlan(schedule: schedule, now: now, fallbackReload: now.addingTimeInterval(3_600))
            resolvedEnvironment = plan.entries[0].environments(timeZone: plan.timeZone).merging(environments) { _, explicit in explicit }
        }
        self.environments = resolvedEnvironment
        // APIs like $file/$console read per-execution state from the
        // owning JSContext.
        // Capture appearance before JavaScript moves to a worker queue.
        let runningState = ScriptWidgetRunningState(
            package: executionPackage, isDarkMode: isDarkMode ?? ScriptWidgetRuntimeDevice.systemIsDarkMode,
            isTimelineProjection: resolvedEnvironment["timeline-is-projection"] == "true",
            isLiveActivityPresentation: ["live-activity","dynamic-island"].contains(resolvedEnvironment["widget-size"] ?? ""), executionSnapshot: executionSnapshot, isUserInitiatedAction: isUserInitiatedAction, limits: limits
        )
        runtimeContext.scriptWidgetRunningState = runningState
        ScriptWidgetExecutionGuard.install(on: runtimeContext, session: runningState.executionSession)
        ScriptWidgetMemoryPressure.install()
        ScriptWidgetPrecompiler.install()
    }

    /// Per-execution state attached to this runtime's JSContext. Use
    /// after `executeJSXSyncForWidget` to read captured logs.
    var runningState: ScriptWidgetRunningState? {
        runtimeContext.scriptWidgetRunningState
    }

    func cancel(_ reason: ScriptWidgetExecutionCancellation = .explicit) {
        runningState?.executionSession.cancel(reason)
    }

    /// Display-only fixed date used by scheduled native renders. This does not
    /// grant execution authority or change query permissions.
    var presentationDate: Date? {
        guard let text = environments["timeline-date"], text.utf8.count <= 128 else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    public func setEnvironment(_ key: String, _ value: String) {
        self.environments[key] = value
    }

    private func readSupportScript(_ fileName: String) -> String? {
        return ScriptWidgetSupportScriptCache.read(fileName) {
            ScriptManager.readBundleFile(bundle: "support", fileName: fileName)
        }
    }

    private func evaluateCompatibilityLibraries(for javaScript: String) {
        guard ScriptWidgetCompiledArtifactStore.inferredLibraries(source: javaScript).contains("moment"),
              let momentJS = readSupportScript("moment.min.js") else {
            performanceTrace?.increment("library.moment.skipped")
            return
        }
        performanceTrace?.measure("library.moment.evaluate") {
            runtimeContext.evaluateScript(momentJS)
        }
        performanceTrace?.increment("library.moment.loaded")
    }

    func installBaseAPIs() {
        let install = { [self] in
            runtimeContext["Promise"] = ScriptWidgetRuntimePromise.self
            runtimeContext["fetch"] = unsafeBitCast(custom_fetch, to: JSValue.self)
            runtimeContext["$fetch"] = unsafeBitCast(custom_fetch, to: JSValue.self)
            runtimeContext["$console"] = ScriptWidgetRuntimeConsole.self
            runtimeContext["console"] = ScriptWidgetRuntimeConsole.self
            runtimeContext["$element"] = ScriptWidgetRuntimeElement.self
            runtimeContext["$device"] = ScriptWidgetRuntimeDevice.self
            runtimeContext["$http"] = ScriptWidgetRuntimeHttp.self
            runtimeContext["$file"] = ScriptWidgetRuntimeFile.self
            runtimeContext["$icloud"] = ScriptWidgetRuntimeCloudJSON.self
            runtimeContext["$notifications"] = ScriptWidgetRuntimeNotifications.self
            runtimeContext["$maps"] = ScriptWidgetRuntimeMaps.self
            runtimeContext["$weather"] = ScriptWidgetRuntimeWeather.self
            runtimeContext["$alarms"] = ScriptWidgetRuntimeAlarms.self
            runtimeContext["$documents"] = ScriptWidgetRuntimeDocuments.self
            runtimeContext["$contacts"] = ScriptWidgetRuntimeContacts.self
            runtimeContext["$home"] = ScriptWidgetRuntimeHome.self
            runtimeContext["$system"] = ScriptWidgetRuntimeSystem.self
            runtimeContext["$calendar"] = ScriptWidgetRuntimeCalendar.self
            runtimeContext["$photos"] = ScriptWidgetRuntimePhotos.self
            runtimeContext["$services"] = ScriptWidgetRuntimeServices.self
            runtimeContext["$music"] = ScriptWidgetRuntimeMusic.self
            runtimeContext["$bluetooth"] = ScriptWidgetRuntimeBluetooth.self
            runtimeContext["$reminders"] = ScriptWidgetRuntimeReminders.self
            runtimeContext["$health"] = ScriptWidgetRuntimeHealth.self
            runtimeContext["$location"] = ScriptWidgetRuntimeLocation.self
            runtimeContext["$storage"] = ScriptWidgetRuntimeStorage.self
            runtimeContext["$runtime"] = ScriptWidgetRuntimeContract.javascriptDescriptor(limits: runningState?.executionSession.limits ?? .unbounded)
            runtimeContext["$dataSource"] = ScriptWidgetRuntimeDataSource.self

            // Settings 1.0: `$settings` holds the saved values checked against the
            // declarations in widget.json, read once on first use.
            let resolveSettings: @convention(block) () -> String = { [weak self] in
                let declarations = self?.package.readManifest()?.settings
                let saved: Any? = declarations == nil ? nil : ScriptWidgetRuntimeStorage.getJSON(WidgetPackageSettings.storageKey) as Any?
                let values = WidgetPackageSettings.resolve(declarations, saved: saved)
                guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.fragmentsAllowed]) else { return "{}" }
                return String(data: data, encoding: .utf8) ?? "{}"
            }
            runtimeContext["$settings_resolve"] = unsafeBitCast(resolveSettings, to: JSValue.self)
            runtimeContext.evaluateScript("""
            (function () {
              const resolve = globalThis.$settings_resolve;
              delete globalThis.$settings_resolve;
              let cached;
              Object.defineProperty(globalThis, "$settings", { configurable: false, enumerable: false, get() {
                if (cached === undefined) {
                  const values = JSON.parse(resolve());
                  for (const key of Object.keys(values)) if (values[key] && typeof values[key] === "object") Object.freeze(values[key]);
                  cached = Object.freeze(values);
                }
                return cached;
              } });
            })();
            """)

            let xmlSession = runningState?.executionSession
            let parseXML: @convention(block) (String) -> String = { source in
                ScriptWidgetXMLParser.parse(source, session: xmlSession)
            }
            runtimeContext["$xml_parse"] = unsafeBitCast(parseXML, to: JSValue.self)

            let environment = environments
            let getenv: @convention(block) (String) -> String = { key in environment[key] ?? "" }
            runtimeContext["$getenv"] = unsafeBitCast(getenv, to: JSValue.self)
            validationHostInstaller?(runtimeContext)
        }
        if let performanceTrace { performanceTrace.measure("runtime.api.install", install) }
        else { install() }
    }

    private func packagePreflightError() -> ScriptWidgetError? {
        if runningState?.executionSession.limits.maximumMemoryBytes != nil {
            return .resourceLimit("Public JavaScriptCore does not support an enforceable per-context memory limit")
        }
        if let session = runningState?.executionSession, !session.isActive { return session.failure }
        do { try runningState?.validateExecutionSnapshot() }
        catch {
            if runningState?.executionSnapshot == nil, (error as? ScriptWidgetStorageNamespaceError) == .inventoryRequired {
                return .scriptError("[package:migration_required] Open ScriptWidget to reload this widget's execution identity.")
            }
            return .scriptError("[package:identity_changed] The execution package changed or is unavailable. Reload it before running again.")
        }
        guard package.hasManifest else { return nil }
        guard let manifest = package.readManifest() else { return .scriptError("[package:invalid_manifest] widget.json is invalid.") }
        let report = WidgetPackageManifestValidator.validate(manifest, package: package, checkEntryExists: false)
        guard let issue = report.errors.first else { return nil }
        return .scriptError("[package:\(issue.code)] Review widget.json and update ScriptWidget if required.")
    }

    private func transform(_ paramJSX: String, wrapMain: Bool, callAsynFunctionName: String = "") -> AnyPublisher<String, ScriptWidgetError> {
        if wrapMain {
            do {
                try runningState?.captureManagedEntry(paramJSX)
                if let captured = runningState?.executionSnapshot { package = captured.package }
            } catch {
                return Fail(error: .scriptError("[package:identity_changed] The managed package could not be captured. Reload it before running again.")).eraseToAnyPublisher()
            }
        }
        if let error = packagePreflightError() { return Fail(error: error).eraseToAnyPublisher() }
        if wrapMain, let captured = runningState?.executionSnapshot, paramJSX != captured.source {
            return Fail(error: .scriptError("[package:source_changed] Run the captured entry or explicitly capture an editor override.")).eraseToAnyPublisher()
        }
        if let error = ScriptWidgetRuntimeContract.validateSource(paramJSX, limits: runningState?.executionSession.limits ?? .unbounded) {
            return Fail(error: error).eraseToAnyPublisher()
        }
        let JSX = wrapMain
            ? ScriptWidgetCompiler.wrappedSource(paramJSX, callFunction: callAsynFunctionName)
            : paramJSX
        return Future<String, ScriptWidgetError> { promise in
            let sourceHashStart = ContinuousClock.now

            if wrapMain, callAsynFunctionName.isEmpty,
               let artifact = ScriptWidgetCompiledArtifactStore.load(package: self.package, source: paramJSX) {
                self.performanceTrace?.increment("compiled.artifact.hit")
                self.performanceTrace?.increment("source.bytes", by: paramJSX.utf8.count)
                self.performanceTrace?.increment("transpiled.bytes", by: artifact.javaScript.utf8.count)
                if let error = ScriptWidgetRuntimeContract.validateTranspiled(artifact.javaScript, limits: self.runningState?.executionSession.limits ?? .unbounded) {
                        promise(.failure(error)); return
                    }
                    promise(.success(artifact.javaScript))
                return
            }
            self.performanceTrace?.increment("compiled.artifact.miss")

            // Babel transform output is deterministic for a given input + bundle,
            // so reuse a cached result instead of re-running Babel on every widget
            // refresh (widget processes are short-lived, hence the disk backing).
            let cacheKey = ScriptWidgetTranspileCache.key(for: JSX, babelFingerprint: ScriptWidgetCompiler.fingerprint)
            self.performanceTrace?.increment("source.bytes", by: JSX.utf8.count)
            self.performanceTrace?.increment("source.hash.nanoseconds", by: Int(sourceHashStart.duration(to: .now).components.attoseconds / 1_000_000_000))
            let cachedOutput = self.performanceTrace?.measure("transpile.cache.lookup", {
                ScriptWidgetTranspileCache.get(cacheKey)
            }) ?? ScriptWidgetTranspileCache.get(cacheKey)
            if let cached = cachedOutput {
                self.performanceTrace?.increment("transpile.cache.memory-or-disk-hit")
                if wrapMain, callAsynFunctionName.isEmpty {
                    _ = ScriptWidgetCompiledArtifactStore.save(package: self.package, source: paramJSX, javaScript: cached)
                }
                if let error = ScriptWidgetRuntimeContract.validateTranspiled(cached, limits: self.runningState?.executionSession.limits ?? .unbounded) {
                        promise(.failure(error)); return
                    }
                    promise(.success(cached))
                return
            }
            self.performanceTrace?.increment("transpile.cache.miss")

            guard let babelContent = self.performanceTrace?.measure("compiler.bundle.read", {
                self.readSupportScript("core.js")
            }) ?? self.readSupportScript("core.js") else {
                promise(.failure(.internalError("Babel file not found")))
                return
            }

            let compileResult = self.performanceTrace?.measure("transpile.execute", {
                ScriptWidgetCompiler.compile(JSX, babelContent: babelContent,
                    limits: self.runningState?.executionSession.limits ?? .unbounded,
                    isActive: { self.runningState?.executionSession.isActive ?? false })
            }) ?? ScriptWidgetCompiler.compile(JSX, babelContent: babelContent,
                    limits: self.runningState?.executionSession.limits ?? .unbounded,
                    isActive: { self.runningState?.executionSession.isActive ?? false })
            guard case .success(let jsOutput) = compileResult else {
                if wrapMain, callAsynFunctionName.isEmpty,
                   let fallback = ScriptWidgetCompiledArtifactStore.loadLastKnownGood(package: self.package) {
                    self.performanceTrace?.increment("compiled.artifact.last-known-good")
                    if let error = ScriptWidgetRuntimeContract.validateTranspiled(fallback.javaScript, limits: self.runningState?.executionSession.limits ?? .unbounded) {
                        promise(.failure(error)); return
                    }
                    promise(.success(fallback.javaScript))
                } else if case .failure(let error) = compileResult {
                    promise(.failure(error))
                }
                return
            }

            // success
            self.performanceTrace?.increment("transpiled.bytes", by: jsOutput.utf8.count)
            ScriptWidgetTranspileCache.set(cacheKey, jsOutput)
            if wrapMain, callAsynFunctionName.isEmpty {
                _ = ScriptWidgetCompiledArtifactStore.save(package: self.package, source: paramJSX, javaScript: jsOutput)
            }
            promise(.success(jsOutput))
        }
        .eraseToAnyPublisher()
    }

    public func getTypeOfValue(_ value: JSValue) -> String {
        guard let caller = self.runtimeContext.objectForKeyedSubscript("$type_of_object") else {
            return ""
        }

        guard let result = caller.call(withArguments: [value]) else {
            return ""
        }

        if !result.isString {
            return ""
        }

        return result.toString()
    }

    /// Builds a human-readable description of a JavaScriptCore exception,
    /// appending line/column and the JS stack trace when available so users
    /// can locate the failing line instead of seeing a bare message.
    static func describeException(_ exception: JSValue?) -> String {
        guard let exception = exception else { return "unknown error" }
        var message = exception.toString() ?? "unknown error"

        func field(_ name: String) -> String? {
            guard let value = exception.objectForKeyedSubscript(name),
                  !value.isUndefined, !value.isNull else { return nil }
            let string = value.toString()
            return (string?.isEmpty == false) ? string : nil
        }

        if let line = field("line") {
            if let column = field("column") {
                message += " (line \(line), column \(column))"
            } else {
                message += " (line \(line))"
            }
        }
        if let stack = field("stack") {
            message += "\n" + stack
        }
        return message
    }
}

extension ScriptWidgetRuntime {

    private func resolveWidgetElementTree(_ root: ScriptWidgetRuntimeElement) -> Result<ScriptWidgetRuntimeElement, ScriptWidgetError> {
        guard let session = runningState?.executionSession else { return .failure(.scriptError("Execution session ended")) }
        final class Frame {
            let element: ScriptWidgetRuntimeElement
            let depth: Int
            let retained: [ScriptWidgetRuntimeElement]
            let children: [Any]
            var next = 0
            var resolved: [Any] = []
            init(element: ScriptWidgetRuntimeElement, depth: Int, retained: [ScriptWidgetRuntimeElement], children: [Any]) {
                self.element = element; self.depth = depth; self.retained = retained; self.children = children
            }
        }
        var active = Set<ObjectIdentifier>()
        var count = 0
        func frame(_ input: ScriptWidgetRuntimeElement, depth: Int, unwrap: Bool) throws -> Frame {
            if let maximum = session.limits.maximumElementDepth, depth > maximum {
                throw ScriptWidgetError.resourceLimit("Element tree exceeds the caller-selected depth of \(maximum)")
            }
            var element = input
            var retained: [ScriptWidgetRuntimeElement] = []
            var componentDepth = 0
            while true {
                guard session.isActive else { throw session.failure }
                let id = ObjectIdentifier(element)
                guard active.insert(id).inserted else { throw ScriptWidgetError.scriptError("Element tree contains a component cycle") }
                retained.append(element)
                if element.tagAsString() == nil {
                    componentDepth += 1
                    if let maximum = session.limits.maximumElementDepth, componentDepth > maximum {
                        throw ScriptWidgetError.resourceLimit("Component resolution exceeds the caller-selected depth of \(maximum)")
                    }
                    guard getTypeOfValue(element.tag) == "function" else { throw ScriptWidgetError.scriptError("Invalid component tag") }
                    var arguments = element.getProps()
                    arguments["children"] = element.getChildren()
                    guard let next = element.tag.call(withArguments: [arguments])?.toObject() as? ScriptWidgetRuntimeElement else {
                        throw ScriptWidgetError.scriptError("Custom component must return a ScriptWidget element")
                    }
                    element = next
                    continue
                }
                let children = try HanlinOriginalScriptWidgetSession.flattenedChildValues(element.getChildren()) {
                    guard session.isActive else { throw session.failure }
                }
                if unwrap, element.tagAsString() == "Fragment", children.count == 1,
                   let only = children.first as? ScriptWidgetRuntimeElement {
                    element = only
                    continue
                }
                count += 1
                if let maximum = session.limits.maximumElementNodes, count > maximum {
                    throw ScriptWidgetError.resourceLimit("Element tree exceeds the caller-selected \(maximum)-node limit")
                }
                return Frame(element: element, depth: depth, retained: retained, children: children)
            }
        }
        do {
            var stack = [try frame(root, depth: 1, unwrap: true)]
            while let current = stack.last {
                guard session.isActive else { throw session.failure }
                if current.next < current.children.count {
                    let child = current.children[current.next]
                    current.next += 1
                    if let child = child as? ScriptWidgetRuntimeElement {
                        stack.append(try frame(child, depth: current.depth + 1, unwrap: false))
                    } else { current.resolved.append(child) }
                } else {
                    current.element.children = current.resolved
                    current.retained.forEach { active.remove(ObjectIdentifier($0)) }
                    stack.removeLast()
                    if let parent = stack.last { parent.resolved.append(current.element) }
                    else { return .success(current.element) }
                }
            }
            return .failure(.scriptError("Element tree produced no root"))
        } catch let error as ScriptWidgetError { return .failure(error) }
        catch { return .failure(.scriptError(error.localizedDescription)) }
    }

    func executeJSXSyncForWidget(_ JSX: String) -> (ScriptWidgetRuntimeElement? , ScriptWidgetError?) {
        let trace = ScriptWidgetRuntimeTrace(operation: "widget")
        performanceTrace = trace
        defer {
            runningState?.executionSession.finish()
            trace.finish()
            performanceTrace = nil
        }
        // A synchronous host can occupy the main thread while JSC runs on the
        // publisher lane. Capture its installed identity and Music snapshot
        // before waiting; never enqueue a Music read behind that same wait.
        if Thread.isMainThread, let state = runningState,
           state.package.readManifest()?.permissions.contains(.music) == true {
            do {
                try state.captureManagedEntry(JSX)
                if let captured = state.executionSnapshot { package = captured.package }
            } catch {
                return (nil, .scriptError("[package:identity_changed] Reload the managed widget before running again."))
            }
            if let error = packagePreflightError() { return (nil, error) }
            ScriptWidgetRuntimeMusic.prepareForSynchronousHost(state)
        }
        let result = ScriptWidgetSynchronousResult<ScriptWidgetRuntimeElement>(publisherLane: publisherLane)
        publisherLane.queue.async {
            let token = self.internalExecuteJSXForWidget(JSX)
                .sink(receiveCompletion: { result.finish($0) }, receiveValue: { result.receive($0) })
            result.install(token)
        }
        return result.wait(session: runningState!.executionSession)
    }

    private func internalExecuteJSXForWidget(_ JSX: String) -> AnyPublisher<ScriptWidgetRuntimeElement, ScriptWidgetError> {
        return transform(JSX, wrapMain: true)
            .flatMap { JavaScript -> AnyPublisher<ScriptWidgetRuntimeElement, ScriptWidgetError> in
                return self.internalExecuteJavaScriptForWidget(JavaScript)
            }
            .eraseToAnyPublisher()
    }

    /*
     load JavaScript and call render()

     const render = () => {
         return (
             <text>Hello SwiftWidget</text>
         )
     }
     */
    private func internalExecuteJavaScriptForWidget(_ JavaScript: String) -> AnyPublisher<ScriptWidgetRuntimeElement, ScriptWidgetError> {
        return Future<ScriptWidgetRuntimeElement, ScriptWidgetError> { [self] rawPromise in
            let promise = publisherLane.fulfill(rawPromise)
            guard let supportJS = self.readSupportScript("util.js") else {
                promise(.failure(.internalError("scriptwidget not found")))
                return
            }

            self.installBaseAPIs()

            let semaphore = DispatchSemaphore(value: 0)
            var resultElement: ScriptWidgetRuntimeElement?
            var rootResolutionError: ScriptWidgetError?

            let renderWidget:@convention(block) (ScriptWidgetRuntimeElement)->Void = { [weak self] rootElement in
                guard let self else { semaphore.signal(); return }
                switch self.resolveWidgetElementTree(rootElement) {
                case .success(let resolved):
                    resultElement = resolved
                case .failure(let error):
                    rootResolutionError = error
                }
                semaphore.signal()
            }
            self.runtimeContext["$render"] = unsafeBitCast(renderWidget, to: JSValue.self)

            // ignore for dynamic island
            // -begin
            let renderDynamicIsland:@convention(block) (NSDictionary)->Void = { islandInfo in
                print("not support in normal widget rendering : islandInfo = \(islandInfo)")
                semaphore.signal()
            }
            self.runtimeContext["$dynamic_island"] = unsafeBitCast(renderDynamicIsland, to: JSValue.self)
            // -end

            let componentDefine:@convention(block) (String, JSValue) -> Void = { [weak self](name, builder) in
                print("define component : \(name) , \(type(of: builder))")

                if let type = self?.getTypeOfValue(builder) {
                    print("builder type = \(type)")
                }
            }
            self.runtimeContext["$component"] = unsafeBitCast(componentDefine, to: JSValue.self)

            var exceptionInfo: String?
            self.runtimeContext.exceptionHandler = { context, exception in
                let described = ScriptWidgetRuntime.describeException(exception)
                SWLog.error("execute exception : \(described)")
                exceptionInfo = described
                semaphore.signal()
            }

            let errorWidget:@convention(block) (String)->Void = { error in
                exceptionInfo = error;
                semaphore.signal()
            }
            self.runtimeContext["$error"] = unsafeBitCast(errorWidget, to: JSValue.self)


            let importJS:@convention(block) (String) -> Bool = { [weak self] relativeFilePath in
                print("import \(relativeFilePath)")


                // read file
                guard let fileContent = self?.package.readFile(relativePath: relativeFilePath).0 else {
                    return false
                }

                // transform
                var executeResult = true
                let _ = self?.transform(fileContent, wrapMain: false)
                    .sink(receiveCompletion: { completion in
                        print("import completion : \(completion)")
                        switch completion {
                        case .failure(let error):
                            print("import execute error : \(error)")
                            executeResult = false
                        case .finished:
                            print("import execute finished")
                        }
                    }, receiveValue: { JavaScriptContent in
                        // execute
                        self?.runtimeContext.evaluateScript(JavaScriptContent)
                    })

                return executeResult
            }
            self.runtimeContext["$import"] = unsafeBitCast(importJS, to: JSValue.self)

            // Execute support js
            self.performanceTrace?.measure("runtime.support.evaluate") {
                self.runtimeContext.evaluateScript(supportJS)
            }

            self.evaluateCompatibilityLibraries(for: JavaScript)

            // Execute target code
            self.performanceTrace?.measure("runtime.user.evaluate") {
                self.runtimeContext.evaluateScript(JavaScript)
            }

            // Check render
            guard let mainEntry = self.runtimeContext.objectForKeyedSubscript("$main") else {
                promise(.failure(.internalError("$main() is not defined")))
                return
            }
            if mainEntry.isUndefined {
                promise(.failure(.undefinedRender("$main() is not defined")))
                return
            }

            // Call main
            let _ = mainEntry.call(withArguments: [])


            // Make sure $render be called
            if !JavaScript.contains("$render") {
                resultElement = ScriptWidgetRuntimeElement(tagString: "text", props: nil, children: ["#UI Not Found#"])
                semaphore.signal()
            }

            DispatchQueue.global().async {
                guard self.runningState?.executionSession.wait(for: semaphore) == true else {
                    promise(.failure(self.runningState?.executionSession.failure ?? .scriptError("Script execution ended")))
                    return
                }
                // The context retains its render block and result cell. Drop
                // the cell before publishing native elements with JSValue tags.
                let renderedElement = resultElement
                resultElement = nil
                // check javascript exception
                if let exceptionInfo = exceptionInfo {
                    promise(.failure(.scriptException(exceptionInfo)))
                    return
                }
                if let rootResolutionError {
                    promise(.failure(rootResolutionError))
                    return
                }

                guard let element = renderedElement else {
                    promise(.failure(.scriptError("Transform result is not Element : \(String(describing: resultElement))")))
                    return
                }
                if let validationError = ScriptWidgetRuntimeContract.validateElementTree(element, session: self.runningState!.executionSession) {
                    promise(.failure(validationError))
                    return
                }

                if let error = ScriptWidgetRuntimeContract.validateOutput([element], session: self.runningState!.executionSession) {
                    promise(.failure(error)); return
                }
                // success
                promise(.success(element))
            }
        }
        .eraseToAnyPublisher()
    }


}

extension ScriptWidgetRuntime {

    func executeJSXSyncForDynamicIsland(_ JSX: String) -> (ScriptWidgetDynamicIslandRuntimeElement? , ScriptWidgetError?) {
        let trace = ScriptWidgetRuntimeTrace(operation: "dynamic-island")
        performanceTrace = trace
        defer {
            runningState?.executionSession.finish()
            trace.finish()
            performanceTrace = nil
        }
        let result = ScriptWidgetSynchronousResult<ScriptWidgetDynamicIslandRuntimeElement>(publisherLane: publisherLane)
        publisherLane.queue.async {
            let token = self.internalExecuteJSXForDynamicIsland(JSX)
                .sink(receiveCompletion: { result.finish($0) }, receiveValue: { result.receive($0) })
            result.install(token)
        }
        return result.wait(session: runningState!.executionSession)
    }

    private func internalExecuteJSXForDynamicIsland(_ JSX: String) -> AnyPublisher<ScriptWidgetDynamicIslandRuntimeElement, ScriptWidgetError> {
        return transform(JSX, wrapMain: true)
            .flatMap { JavaScript -> AnyPublisher<ScriptWidgetDynamicIslandRuntimeElement, ScriptWidgetError> in
                return self.internalExecuteJavaScriptForDynamicIsland(JavaScript)
            }
            .eraseToAnyPublisher()
    }

    /*
     load JavaScript and call render()

     const render = () => {
         return (
             <text>Hello SwiftWidget</text>
         )
     }
     */
    private func internalExecuteJavaScriptForDynamicIsland(_ JavaScript: String) -> AnyPublisher<ScriptWidgetDynamicIslandRuntimeElement, ScriptWidgetError> {
        return Future<ScriptWidgetDynamicIslandRuntimeElement, ScriptWidgetError> { [self] rawPromise in
            let promise = publisherLane.fulfill(rawPromise)
            guard let supportJS = self.readSupportScript("util.js") else {
                promise(.failure(.internalError("scriptwidget not found")))
                return
            }

            self.installBaseAPIs()

            let semaphore = DispatchSemaphore(value: 0)
            var resultElement: ScriptWidgetDynamicIslandRuntimeElement?
            var componentResolutionError: ScriptWidgetError?

            // ignore for dynamic island
            let renderWidget:@convention(block) (ScriptWidgetRuntimeElement)->Void = { rootElement in
                semaphore.signal()
            }
            self.runtimeContext["$render"] = unsafeBitCast(renderWidget, to: JSValue.self)

            // ignore for dynamic island
            // -begin
            let renderDynamicIsland:@convention(block) (NSDictionary)->Void = { [weak self] islandInfo in
                guard let self else { semaphore.signal(); return }
                print("not support in normal widget rendering : islandInfo = \(islandInfo)")

                guard let minimal = islandInfo["minimal"] as? ScriptWidgetRuntimeElement,
                   let compactLeading = islandInfo["compactLeading"] as? ScriptWidgetRuntimeElement,
                   let compactTrailing = islandInfo["compactTrailing"] as? ScriptWidgetRuntimeElement,
                      let expandedInfo = islandInfo["expanded"] as? NSDictionary else {
                    print("some dynamic island fields not found")
                    semaphore.signal()
                    return
                }

                func resolveRequired(_ element: ScriptWidgetRuntimeElement) -> ScriptWidgetRuntimeElement? {
                    switch self.resolveWidgetElementTree(element) {
                    case .success(let resolved): return resolved
                    case .failure(let error):
                        componentResolutionError = error
                        return nil
                    }
                }

                func resolveOptional(_ element: ScriptWidgetRuntimeElement?) -> ScriptWidgetRuntimeElement? {
                    guard let element else { return nil }
                    return resolveRequired(element)
                }

                guard let resolvedMinimal = resolveRequired(minimal),
                      let resolvedCompactLeading = resolveRequired(compactLeading),
                      let resolvedCompactTrailing = resolveRequired(compactTrailing) else {
                    semaphore.signal()
                    return
                }

                let expandedLeading = resolveOptional(expandedInfo["leading"] as? ScriptWidgetRuntimeElement)
                let expandedTrailing = resolveOptional(expandedInfo["trailing"] as? ScriptWidgetRuntimeElement)
                let expandedCenter = resolveOptional(expandedInfo["center"] as? ScriptWidgetRuntimeElement)
                let expandedBottom = resolveOptional(expandedInfo["bottom"] as? ScriptWidgetRuntimeElement)

                guard componentResolutionError == nil else {
                    semaphore.signal()
                    return
                }

                let resultExpanded = ScriptWidgetDynamicIslandRuntimeElement.ExpandedElement(leading: expandedLeading, trailing: expandedTrailing, center: expandedCenter, bottom: expandedBottom)

                resultElement = ScriptWidgetDynamicIslandRuntimeElement(
                    expanded: resultExpanded,
                    compactLeading: resolvedCompactLeading,
                    compactTrailing: resolvedCompactTrailing,
                    minimal: resolvedMinimal
                )

                semaphore.signal()
            }
            self.runtimeContext["$dynamic_island"] = unsafeBitCast(renderDynamicIsland, to: JSValue.self)
            // -end

            let componentDefine:@convention(block) (String, JSValue) -> Void = { [weak self](name, builder) in
                print("define component : \(name) , \(type(of: builder))")

                if let type = self?.getTypeOfValue(builder) {
                    print("builder type = \(type)")
                }
            }
            self.runtimeContext["$component"] = unsafeBitCast(componentDefine, to: JSValue.self)

            var exceptionInfo: String?
            self.runtimeContext.exceptionHandler = { context, exception in
                let described = ScriptWidgetRuntime.describeException(exception)
                SWLog.error("execute exception : \(described)")
                exceptionInfo = described
                semaphore.signal()
            }

            let errorWidget:@convention(block) (String)->Void = { error in
                exceptionInfo = error;
                semaphore.signal()
            }
            self.runtimeContext["$error"] = unsafeBitCast(errorWidget, to: JSValue.self)


            let importJS:@convention(block) (String) -> Bool = { [weak self] relativeFilePath in
                print("import \(relativeFilePath)")


                // read file
                guard let fileContent = self?.package.readFile(relativePath: relativeFilePath).0 else {
                    return false
                }

                // transform
                var executeResult = true
                let _ = self?.transform(fileContent, wrapMain: false)
                    .sink(receiveCompletion: { completion in
                        print("import completion : \(completion)")
                        switch completion {
                        case .failure(let error):
                            print("import execute error : \(error)")
                            executeResult = false
                        case .finished:
                            print("import execute finished")
                        }
                    }, receiveValue: { JavaScriptContent in
                        // execute
                        self?.runtimeContext.evaluateScript(JavaScriptContent)
                    })

                return executeResult
            }
            self.runtimeContext["$import"] = unsafeBitCast(importJS, to: JSValue.self)

            // Execute support js
            self.performanceTrace?.measure("runtime.support.evaluate") {
                self.runtimeContext.evaluateScript(supportJS)
            }

            self.evaluateCompatibilityLibraries(for: JavaScript)

            // Execute target code
            self.performanceTrace?.measure("runtime.user.evaluate") {
                self.runtimeContext.evaluateScript(JavaScript)
            }

            // Check render
            guard let mainEntry = self.runtimeContext.objectForKeyedSubscript("$main") else {
                promise(.failure(.internalError("$main() is not defined")))
                return
            }
            if mainEntry.isUndefined {
                promise(.failure(.undefinedRender("$main() is not defined")))
                return
            }

            // Call main
            let _ = mainEntry.call(withArguments: [])


            // Make sure $dynamic_island be called
            if !JavaScript.contains("$dynamic_island") {
                resultElement = ScriptWidgetDynamicIslandRuntimeElement(text: "$dynamic_island call not found")
                semaphore.signal()
            }

            DispatchQueue.global().async {
                guard self.runningState?.executionSession.wait(for: semaphore) == true else {
                    promise(.failure(self.runningState?.executionSession.failure ?? .scriptError("Script execution ended")))
                    return
                }
                // The context retains its render block and result cell. Drop
                // the cell before publishing native elements with JSValue tags.
                let renderedElement = resultElement
                resultElement = nil
                // check javascript exception
                if let exceptionInfo = exceptionInfo {
                    promise(.failure(.scriptException(exceptionInfo)))
                    return
                }
                if let componentResolutionError {
                    promise(.failure(componentResolutionError))
                    return
                }

                guard let element = renderedElement else {
                    promise(.failure(.scriptError("Transform result is not Element : \(String(describing: resultElement))")))
                    return
                }
                let roots = [
                    element.expanded.leading,
                    element.expanded.trailing,
                    element.expanded.center,
                    element.expanded.bottom,
                    element.compactLeading,
                    element.compactTrailing,
                    element.minimal,
                ].compactMap { $0 }
                if let validationError = roots.compactMap({ ScriptWidgetRuntimeContract.validateElementTree($0, session: self.runningState!.executionSession) }).first {
                    promise(.failure(validationError))
                    return
                }

                if let error = ScriptWidgetRuntimeContract.validateOutput(roots, session: self.runningState!.executionSession) {
                    promise(.failure(error)); return
                }
                // success
                promise(.success(element))
            }
        }
        .eraseToAnyPublisher()
    }

}

extension ScriptWidgetRuntime {

    func executeJSXSyncForFunction(_ JSX: String, _ functionName: String) -> (String? , ScriptWidgetError?) {
        let trace = ScriptWidgetRuntimeTrace(operation: "function")
        performanceTrace = trace
        defer {
            runningState?.executionSession.finish()
            trace.finish()
            performanceTrace = nil
        }
        let result = ScriptWidgetSynchronousResult<String>(publisherLane: publisherLane)
        publisherLane.queue.async {
            let token = self.internalExecuteJSXForFunction(JSX, functionName)
                .sink(receiveCompletion: { result.finish($0) }, receiveValue: { result.receive($0) })
            result.install(token)
        }
        return result.wait(session: runningState!.executionSession)
    }

    private func internalExecuteJSXForFunction(_ JSX: String, _ functionName: String) -> AnyPublisher<String, ScriptWidgetError> {
        return transform(JSX, wrapMain: true, callAsynFunctionName: functionName)
            .flatMap { JavaScript -> AnyPublisher<String, ScriptWidgetError> in
                return self.internalExecuteJavaScriptForFunction(JavaScript)
            }
            .eraseToAnyPublisher()
    }

    /*
     load JavaScript and call function()

     const onButtonClick = () => {
        return "result string";
     }
     */
    private func internalExecuteJavaScriptForFunction(_ JavaScript: String) -> AnyPublisher<String, ScriptWidgetError> {
        return Future<String, ScriptWidgetError> { [self] rawPromise in
            let promise = publisherLane.fulfill(rawPromise)
            guard let supportJS = self.readSupportScript("util.js") else {
                promise(.failure(.internalError("scriptwidget not found")))
                return
            }

            self.installBaseAPIs()

            let semaphore = DispatchSemaphore(value: 0)

            // Rendering is feedback, not completion: the declared action may
            // still be awaiting a system write after the entry rendered.
            let renderWidget:@convention(block) (ScriptWidgetRuntimeElement)->Void = { _ in }
            self.runtimeContext["$render"] = unsafeBitCast(renderWidget, to: JSValue.self)

            // ignore for dynamic island
            // -begin
            let renderDynamicIsland:@convention(block) (NSDictionary)->Void = { _ in }
            self.runtimeContext["$dynamic_island"] = unsafeBitCast(renderDynamicIsland, to: JSValue.self)
            // -end


            var exceptionInfo: String?
            self.runtimeContext.exceptionHandler = { context, exception in
                let described = ScriptWidgetRuntime.describeException(exception)
                SWLog.error("execute exception : \(described)")
                exceptionInfo = described
                semaphore.signal()
            }

            let errorWidget:@convention(block) (String)->Void = { error in
                exceptionInfo = error;
                semaphore.signal()
            }
            self.runtimeContext["$error"] = unsafeBitCast(errorWidget, to: JSValue.self)


            let importJS:@convention(block) (String) -> Bool = { [weak self] relativeFilePath in
                print("import \(relativeFilePath)")


                // read file
                guard let fileContent = self?.package.readFile(relativePath: relativeFilePath).0 else {
                    return false
                }

                // transform
                var executeResult = true
                let _ = self?.transform(fileContent, wrapMain: false)
                    .sink(receiveCompletion: { completion in
                        print("import completion : \(completion)")
                        switch completion {
                        case .failure(let error):
                            print("import execute error : \(error)")
                            executeResult = false
                        case .finished:
                            print("import execute finished")
                        }
                    }, receiveValue: { JavaScriptContent in
                        // execute
                        self?.runtimeContext.evaluateScript(JavaScriptContent)
                    })

                return executeResult
            }
            self.runtimeContext["$import"] = unsafeBitCast(importJS, to: JSValue.self)

            // Execute support js
            self.performanceTrace?.measure("runtime.support.evaluate") {
                self.runtimeContext.evaluateScript(supportJS)
            }

            self.evaluateCompatibilityLibraries(for: JavaScript)

            // Execute target code
            self.performanceTrace?.measure("runtime.user.evaluate") {
                self.runtimeContext.evaluateScript(JavaScript)
            }

            // Check render
            guard let mainEntry = self.runtimeContext.objectForKeyedSubscript("$main") else {
                promise(.failure(.internalError("$main() is not defined")))
                return
            }
            if mainEntry.isUndefined {
                promise(.failure(.undefinedRender("$main() is not defined")))
                return
            }

            // Call main
            let complete: @convention(block) (JSValue) -> Void = { _ in semaphore.signal() }
            let failed: @convention(block) (JSValue) -> Void = { error in
                exceptionInfo = error.toString() ?? "Action failed"
                semaphore.signal()
            }
            guard let mainResult = mainEntry.call(withArguments: []),
                  let then = mainResult.objectForKeyedSubscript("then"), !then.isUndefined else {
                promise(.failure(.internalError("The action entry did not return an asynchronous result")))
                return
            }
            mainResult.invokeMethod("then", withArguments: [unsafeBitCast(complete, to: JSValue.self), unsafeBitCast(failed, to: JSValue.self)])

            DispatchQueue.global().async {
                guard self.runningState?.executionSession.wait(for: semaphore) == true else {
                    promise(.failure(self.runningState?.executionSession.failure ?? .scriptError("Script execution ended")))
                    return
                }
                // check javascript exception
                if let exceptionInfo = exceptionInfo {
                    promise(.failure(.scriptException(exceptionInfo)))
                    return
                }

                // success
                promise(.success(""))
            }
        }
        .eraseToAnyPublisher()
    }


}

/// Caches Babel(JSX) transpile output keyed by source content.
///
/// The transpiler is by far the most expensive step of a widget refresh and its
/// output is a pure function of (source, Babel bundle, preset). Widget extension
/// processes are short-lived, so the cache is also persisted to the shared app
/// group container to survive across refreshes.
enum ScriptWidgetTranspileCache {

    // Bump when the transform output format changes in a way unrelated to the
    // Babel bundle bytes (e.g. how `transform()` wraps the source).
    private static let formatVersion = "1"

    private static let queue = DispatchQueue(label: "scriptwidget.transpilecache")
    private static let memory = NSCache<NSString, NSString>()
    private static var babelFingerprintCache: String?
    static let maximumDiskBytes = 32 * 1_024 * 1_024
    static let maximumDiskEntries = 256

    static var memoryCostLimit: Int {
        get { memory.totalCostLimit }
        set { memory.totalCostLimit = max(0, newValue) }
    }

    static var memoryCountLimit: Int {
        get { memory.countLimit }
        set { memory.countLimit = max(0, newValue) }
    }

    private static func configureMemoryIfNeeded() {
        if memory.totalCostLimit == 0 { memory.totalCostLimit = 4 * 1_024 * 1_024 }
        if memory.countLimit == 0 { memory.countLimit = 16 }
    }

    private static let directory: URL? = {
        guard let base = HanlinOriginalScriptWidgetEnvironment.containerURL else {
            return nil
        }
        let dir = base.appendingPathComponent("__TranspileCache")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Fingerprint of the Babel bundle, computed once per process. A different
    /// bundle (shipped in an app update) produces a different fingerprint and
    /// therefore different cache keys, so stale entries are never reused.
    static func fingerprint(of babelContent: String) -> String {
        if let cached = queue.sync(execute: { babelFingerprintCache }) {
            return cached
        }
        let digest = SHA256.hash(data: Data(babelContent.utf8))
        let value = digest.map { String(format: "%02x", $0) }.joined()
        queue.sync { babelFingerprintCache = value }
        return value
    }

    static func key(for source: String, babelFingerprint: String) -> String {
        let combined = "\(formatVersion)|\(babelFingerprint)|\(source)"
        let digest = SHA256.hash(data: Data(combined.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func get(_ key: String) -> String? {
        configureMemoryIfNeeded()
        if let value = memory.object(forKey: key as NSString) {
            return value as String
        }
        guard let file = directory?.appendingPathComponent(key),
              let data = try? Data(contentsOf: file),
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        memory.setObject(value as NSString, forKey: key as NSString, cost: value.utf8.count)
        return value
    }

    static func set(_ key: String, _ value: String) {
        configureMemoryIfNeeded()
        memory.setObject(value as NSString, forKey: key as NSString, cost: value.utf8.count)
        guard let file = directory?.appendingPathComponent(key) else { return }
        try? Data(value.utf8).write(to: file, options: .atomic)
        trim(directory: file.deletingLastPathComponent(), maximumBytes: maximumDiskBytes, maximumEntries: maximumDiskEntries)
    }

    static func removeAllMemory() {
        memory.removeAllObjects()
    }

    /// LRU-style bounded disk storage. This is deliberately synchronous with a
    /// cache write so a widget extension cannot leave unbounded state behind if
    /// it is suspended immediately afterwards.
    static func trim(directory: URL, maximumBytes: Int, maximumEntries: Int) {
        guard maximumBytes >= 0, maximumEntries >= 0,
              let urls = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else { return }
        var entries = urls.compactMap { url -> (URL, Date, Int)? in
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true else { return nil }
            return (url, values.contentModificationDate ?? .distantPast, max(0, values.fileSize ?? 0))
        }.sorted { $0.1 > $1.1 }
        var total = entries.reduce(0) { $0 + $1.2 }
        while entries.count > maximumEntries || total > maximumBytes {
            let oldest = entries.removeLast()
            if (try? FileManager.default.removeItem(at: oldest.0)) != nil {
                total -= oldest.2
            }
        }
    }
}
