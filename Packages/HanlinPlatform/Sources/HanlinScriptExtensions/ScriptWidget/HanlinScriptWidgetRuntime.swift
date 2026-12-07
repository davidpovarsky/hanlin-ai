import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import JavaScriptCore
@preconcurrency import HanlinScriptWidgetOriginal

public struct HanlinScriptWidgetError: Error, LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public struct HanlinScriptWidgetExecution: Sendable {
    public let node: HanlinScriptWidgetPreparedNode
    public let values: [String: HanlinValue]
    public let presentationEffect: HanlinNativePresentationEffect
    public let dynamicIsland: HanlinScriptWidgetDynamicIsland?
    public init(node: HanlinScriptWidgetPreparedNode, values: [String: HanlinValue],
                presentationEffect: HanlinNativePresentationEffect = .init(),
                dynamicIsland: HanlinScriptWidgetDynamicIsland? = nil) {
        self.node = node
        self.values = values
        self.presentationEffect = presentationEffect
        self.dynamicIsland = dynamicIsland
    }
}

/// Original ScriptWidget native API/session lifecycle plus Hanlin's prepared
/// source and immutable native renderer boundary. All native Promise callbacks
/// settle before values are committed by the surrounding widget transaction.
public struct HanlinScriptWidgetRuntime: Sendable {
    public static let shared = Self()
    public init() {}

    public static func nativeIdentity(_ identity: HanlinScriptExtensionIdentity, artifactSHA256: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(data: try encoder.encode(identity), encoding: .utf8)! + ":" + artifactSHA256
    }

    public func run(program: HanlinWidgetProgram, values: [String: HanlinValue],
                    environment: [String: HanlinValue], actionID: String? = nil,
                    actionValue: Bool? = nil, actionParameters: HanlinValue = .null, nativeRoot: URL? = nil,
                    nativeIdentity: String? = nil, limits: HanlinScriptExecutionLimits = .unbounded) throws -> HanlinScriptWidgetExecution {
        let result = try evaluate(program: program, values: values, environment: environment,
            actionID: actionID, actionValue: actionValue, actionParameters: actionParameters,
            nativeRoot: nativeRoot, nativeIdentity: nativeIdentity, requiresRender: true, limits: limits)
        guard let node = result.node else {
            throw HanlinScriptWidgetError("The script did not call $render or $dynamic_island")
        }
        return .init(node: node, values: result.values,
            presentationEffect: result.presentationEffect, dynamicIsland: result.dynamicIsland)
    }

    /// Original Control Widget actions may execute a function without rendering
    /// a widget. The same original native session commits its storage values.
    public func performAction(program: HanlinWidgetProgram, values: [String: HanlinValue],
                              environment: [String: HanlinValue], actionID: String,
                              actionValue: Bool? = nil, nativeRoot: URL,
                              nativeIdentity: String, limits: HanlinScriptExecutionLimits = .unbounded) throws -> [String: HanlinValue] {
        try evaluate(program: program, values: values, environment: environment,
            actionID: actionID, actionValue: actionValue, actionParameters: .null,
            nativeRoot: nativeRoot, nativeIdentity: nativeIdentity, requiresRender: false, limits: limits).values
    }

    private func evaluate(program: HanlinWidgetProgram, values: [String: HanlinValue],
                          environment: [String: HanlinValue], actionID: String?,
                          actionValue: Bool?, actionParameters: HanlinValue,
                          nativeRoot: URL?, nativeIdentity: String?,
                          requiresRender: Bool, limits: HanlinScriptExecutionLimits) throws -> HanlinScriptWidgetEvaluation {
        try program.validate(engine: .scriptwidget)
        try HanlinOriginalScriptWidgetSession.validatePreparedJavaScript(program.javaScript, limits: limits)
        guard let context = JSContext(), let util = Self.resource("util.js") else {
            throw HanlinScriptWidgetError("Missing ScriptWidget runtime resource")
        }
        // Existing direct SDK callers receive an isolated execution image.
        // Installed widget callers always provide their exact product store
        // and current installation/generation/artifact identity.
        let temporary = nativeRoot == nil
            ? FileManager.default.temporaryDirectory.appendingPathComponent("HanlinScriptWidget-" + UUID().uuidString, isDirectory: true)
            : nil
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }
        let native = try HanlinOriginalScriptWidgetSession(context: context,
            root: nativeRoot ?? temporary!, identity: nativeIdentity ?? UUID().uuidString,
            preparedJavaScript: program.javaScript, files: program.resources,
            values: try values.mapValues { try HanlinWidgetJSON.object($0) },
            environment: try environment.mapValues { value in
                if case let .string(text) = value { return text }
                return String(decoding: try JSONSerialization.data(withJSONObject: HanlinWidgetJSON.object(value), options: [.fragmentsAllowed, .sortedKeys]), as: UTF8.self)
            }, isUserInitiatedAction: actionID != nil || actionValue != nil, limits: limits)
        let completion = HanlinScriptWidgetCompletion()
        let deadline = native.deadline
        var rendered: ScriptWidgetRuntimeElement?
        var presentationEffect = HanlinNativePresentationEffect()
        var dynamicRegions: [String: ScriptWidgetRuntimeElement] = [:]
        let nativeEnvironment = try environment.mapValues { try HanlinWidgetJSON.object($0) }
        let nativeActionParameters = try HanlinWidgetJSON.object(actionParameters)
        native.onJavaScriptQueue {
            native.installAPIs()
            context.setObject(ScriptWidgetRuntimeElement.self, forKeyedSubscript: "$element" as NSString)
            // Original $component is a registration diagnostic; function JSX
            // components are resolved by the original element/freeze pipeline.
            let component: @convention(block) (String, JSValue) -> Void = { name, _ in
                NSLog("ScriptWidget component: %@", name)
            }
            context.setObject(component, forKeyedSubscript: "$component" as NSString)
            let dynamicIsland: @convention(block) (NSDictionary) -> Void = { regions in
                let expanded = regions["expanded"] as? NSDictionary ?? [:]
                let values: [(String, Any?)] = [
                    ("expandedLeading", expanded["leading"]), ("expandedTrailing", expanded["trailing"]),
                    ("expandedCenter", expanded["center"]), ("expandedBottom", expanded["bottom"]),
                    ("compactLeading", regions["compactLeading"]), ("compactTrailing", regions["compactTrailing"]),
                    ("minimal", regions["minimal"])
                ]
                var captured: [String: ScriptWidgetRuntimeElement] = [:]
                for (key, value) in values {
                    guard let value, !(value is NSNull) else { continue }
                    guard let element = value as? ScriptWidgetRuntimeElement else {
                        completion.finish(.failure(HanlinScriptWidgetError("Dynamic Island region must be a ScriptWidget element: " + key)))
                        return
                    }
                    captured[key] = element
                }
                dynamicRegions = captured
            }
            context.setObject(dynamicIsland, forKeyedSubscript: "$dynamic_island" as NSString)

            // $storage.get/set are Hanlin's compatibility additions. Every
            // original storage operation below still calls its JSExport class.
            let get: @convention(block) (String) -> Any = { [weak native] key in
                do { return try native?.value(forKey: key) ?? NSNull() }
                catch { completion.finish(.failure(error)); return NSNull() }
            }
            let set: @convention(block) (String, Any) -> Bool = { [weak native] key, value in
                guard let native else { return false }
                do { try native.setValue(value, forKey: key); return true }
                catch { completion.finish(.failure(error)); return false }
            }
            context.setObject(get, forKeyedSubscript: "__hanlinGetWidgetValue" as NSString)
            context.setObject(set, forKeyedSubscript: "__hanlinSetWidgetValue" as NSString)
            context.evaluateScript("""
                const __hanlinOriginalStorage = $storage;
                globalThis.$storage = {
                  get: __hanlinGetWidgetValue, set: __hanlinSetWidgetValue,
                  getString: key => __hanlinOriginalStorage.getString(key),
                  setString: (key,value) => __hanlinOriginalStorage.setString(key,value),
                  getJSON: key => __hanlinOriginalStorage.getJSON(key),
                  setJSON: (key,value) => __hanlinOriginalStorage.setJSON(key,value),
                  compareAndSetString: (key,expected,value) => __hanlinOriginalStorage.compareAndSetString(key,expected,value),
                  compareAndSetJSON: (key,expected,value) => __hanlinOriginalStorage.compareAndSetJSON(key,expected,value),
                  remove: key => __hanlinOriginalStorage.remove(key),
                  keys: () => __hanlinOriginalStorage.keys(),
                  clear: () => __hanlinOriginalStorage.clear()
                };
                """)
            let importScript: @convention(block) (String) -> Bool = { path in
                guard let script = program.imports[path], let current = JSContext.current() else { return false }
                do { try HanlinOriginalScriptWidgetSession.validatePreparedJavaScript(script, limits: limits) }
                catch { completion.finish(.failure(error)); return false }
                current.evaluateScript(script)
                return current.exception == nil
            }
            context.setObject(importScript, forKeyedSubscript: "$import" as NSString)
            let getenv: @convention(block) (String) -> Any = { nativeEnvironment[$0] ?? "" }
            context.setObject(getenv, forKeyedSubscript: "$getenv" as NSString)
            context.setObject(nativeEnvironment, forKeyedSubscript: "$widget" as NSString)
            context.setObject(actionID ?? "", forKeyedSubscript: "__hanlinAction" as NSString)
            context.setObject(!requiresRender, forKeyedSubscript: "__hanlinActionOnly" as NSString)
            var event: [String: Any] = ["parameters": nativeActionParameters]
            if let actionValue { event["value"] = actionValue }
            context.setObject(event, forKeyedSubscript: "__hanlinEvent" as NSString)
            let expand: @convention(block) () -> Void = {
                guard case let .object(presentation)? = environment["presentation"],
                      presentation["kind"] == .string("translationUI") else {
                    completion.finish(.failure(HanlinScriptWidgetError("expandSheet is available in a translation presentation")))
                    return
                }
                presentationEffect.expandsSheet = true
            }
            let finish: @convention(block) (JSValue) -> Void = { value in
                guard case let .object(presentation)? = environment["presentation"],
                      presentation["kind"] == .string("translationUI") else {
                    completion.finish(.failure(HanlinScriptWidgetError("finish is available in a translation presentation")))
                    return
                }
                let text: String? = value.isNull || value.isUndefined ? nil : value.toString()
                presentationEffect.finishRequested = true
                presentationEffect.replacementText = text
            }
            let setResult: @convention(block) (String) -> Void = { json in
                guard case let .object(presentation)? = environment["presentation"],
                      presentation["kind"] == .string("snippet") || presentation["kind"] == .string("share") else {
                    completion.finish(.failure(HanlinScriptWidgetError("setResult requires a snippet or share presentation")))
                    return
                }
                do {
                    let value = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded)
                    presentationEffect.output = try HanlinValue(jsonValue: value)
                } catch { completion.finish(.failure(error)) }
            }
            let keyboardEdit: @convention(block) (NSDictionary) -> Void = { value in
                guard case let .object(presentation)? = environment["presentation"],
                      presentation["kind"] == .string("keyboard") else {
                    completion.finish(.failure(HanlinScriptWidgetError("Keyboard edits require a keyboard presentation")))
                    return
                }
                do {
                    let edit = try JSONDecoder().decode(HanlinKeyboardEdit.self,
                        from: JSONSerialization.data(withJSONObject: value))
                    try edit.validate()
                    presentationEffect.keyboardEdits.append(edit)
                } catch { completion.finish(.failure(error)) }
            }
            let notificationAction: @convention(block) (String) -> Void = { value in
                guard case let .object(presentation)? = environment["presentation"],
                      presentation["kind"] == .string("notificationUI"),
                      let action = HanlinNotificationPresentationAction(rawValue: value) else {
                    completion.finish(.failure(HanlinScriptWidgetError("Notification actions require a notification presentation")))
                    return
                }
                presentationEffect.notificationAction = action
            }
            context.setObject(keyboardEdit, forKeyedSubscript: "__hanlinKeyboardEdit" as NSString)
            context.setObject(notificationAction, forKeyedSubscript: "__hanlinNotificationAction" as NSString)
            context.setObject(expand, forKeyedSubscript: "__hanlinPresentationExpand" as NSString)
            context.setObject(finish, forKeyedSubscript: "__hanlinPresentationFinish" as NSString)
            context.setObject(setResult, forKeyedSubscript: "__hanlinPresentationResult" as NSString)
            context.evaluateScript("""
                globalThis.$presentation = {
                  expandSheet: __hanlinPresentationExpand,
                  finish: text => __hanlinPresentationFinish(text == null ? null : String(text)),
                  setResult(value) {
                    const json = JSON.stringify(value, (_key, item) => {
                      if (item === undefined || typeof item === "function" ||
                          typeof item === "symbol" || typeof item === "bigint" ||
                          (typeof item === "number" && !Number.isFinite(item)))
                        throw new TypeError("setResult requires a JSON value");
                      return item;
                    });
                    if (typeof json !== "string") throw new TypeError("setResult requires a JSON value");
                    __hanlinPresentationResult(json);
                  },
                  keyboard: {
                    insertText(text) {
                      if (typeof text !== "string") throw new TypeError("insertText requires a string");
                      __hanlinKeyboardEdit({operation: "insertText", text});
                    },
                    deleteBackward: () => __hanlinKeyboardEdit({operation: "deleteBackward"}),
                    adjustTextPosition(offset) {
                      if (!Number.isSafeInteger(offset)) throw new TypeError("adjustTextPosition requires an integer");
                      __hanlinKeyboardEdit({operation: "adjustTextPosition", offset});
                    },
                    nextInputMode: () => __hanlinKeyboardEdit({operation: "nextInputMode"})
                  },
                  notification: {
                    openApp: () => __hanlinNotificationAction("openApp"),
                    dismiss: () => __hanlinNotificationAction("dismiss")
                  }
                };
                """)
            let render: @convention(block) (ScriptWidgetRuntimeElement) -> Void = { rendered = $0 }
            let error: @convention(block) (String) -> Void = { completion.finish(.failure(HanlinScriptWidgetError($0))) }
            let finished: @convention(block) () -> Void = { [weak native] in
                guard let native, let current = JSContext.current() else {
                    completion.finish(.failure(HanlinScriptWidgetError("The native rendering session ended")))
                    return
                }
                let expanded = ["expandedLeading", "expandedCenter", "expandedTrailing", "expandedBottom"]
                    .filter { dynamicRegions[$0] != nil }
                let fallback = expanded.isEmpty
                    ? ["compactLeading", "compactTrailing", "minimal"].filter { dynamicRegions[$0] != nil } : expanded
                if requiresRender && rendered == nil && fallback.isEmpty {
                    completion.finish(.failure(HanlinScriptWidgetError("The script did not call $render or $dynamic_island")))
                    return
                }
                do {
                    var budget = FreezeBudget(limits: limits, checkActive: { try native.checkActive() })
                    var frozen: HanlinScriptWidgetPreparedNode?
                    if requiresRender, let rendered {
                        frozen = try freeze(rendered, budget: &budget, context: current)
                    }
                    var regions: [String: HanlinScriptWidgetPreparedNode] = [:]
                    if requiresRender {
                        for (key, element) in dynamicRegions {
                            // The original engine validates each submitted
                            // Dynamic Island root separately.
                            budget.nodes = 0
                            budget.materials = 0
                            regions[key] = try freeze(element, budget: &budget, context: current)
                        }
                        if frozen == nil, !fallback.isEmpty {
                            frozen = .init(tag: "vstack", props: [:],
                                children: fallback.compactMap { regions[$0] }.map { .element($0) })
                        }
                    }
                    let island: HanlinScriptWidgetDynamicIsland? = regions.isEmpty ? nil : .init(
                        expandedLeading: regions["expandedLeading"], expandedTrailing: regions["expandedTrailing"],
                        expandedCenter: regions["expandedCenter"], expandedBottom: regions["expandedBottom"],
                        compactLeading: regions["compactLeading"], compactTrailing: regions["compactTrailing"], minimal: regions["minimal"])
                    try budget.checkTime()
                    let result = HanlinScriptWidgetEvaluation(node: frozen, values: try HanlinWidgetJSON.dictionary(native.values()),
                        presentationEffect: presentationEffect, dynamicIsland: island)
                    if let maximum = limits.maximumOutputBytes {
                        // Exact UTF-8 bytes of the existing Codable result envelope.
                        let bytes = try JSONEncoder().encode(result)
                        guard bytes.count <= maximum else {
                            throw HanlinScriptWidgetError("Widget result exceeds the caller-selected output byte limit")
                        }
                    }
                    completion.finish(.success(result))
                } catch { completion.finish(.failure(error)) }
            }
            context.setObject(render, forKeyedSubscript: "$render" as NSString)
            context.setObject(error, forKeyedSubscript: "$error" as NSString)
            context.setObject(finished, forKeyedSubscript: "__hanlinFinishWidget" as NSString)
            context.exceptionHandler = { _, exception in
                completion.finish(.failure(HanlinScriptWidgetError(exception?.toString() ?? "ScriptWidget exception")))
            }
            context.evaluateScript(util)
            if let moment = Self.resource("moment.min.js") { context.evaluateScript(moment) }
            context.evaluateScript(program.javaScript)
            context.evaluateScript("$main().then(__hanlinFinishWidget,function(e){$error(String(e));});")
        }
        let result = completion.wait(until: deadline, isActive: { native.isActive })
        native.cancel()
        // Drain prior native callbacks before releasing the context/package.
        native.onJavaScriptQueue {
            native.finish()
            rendered = nil
            dynamicRegions.removeAll()
            context.exceptionHandler = nil
            for key in ["$render", "$dynamic_island", "$component", "$error", "$storage", "$presentation", "__hanlinPresentationExpand", "__hanlinPresentationFinish", "__hanlinPresentationResult", "__hanlinKeyboardEdit", "__hanlinNotificationAction", "__hanlinFinishWidget", "__hanlinGetWidgetValue", "__hanlinSetWidgetValue"] {
                context.setObject(nil, forKeyedSubscript: key as NSString)
            }
        }
        return try result.get()
    }

    private struct FreezeBudget {
        let limits: HanlinScriptExecutionLimits
        let checkActive: () throws -> Void
        var nodes = 0
        var materials = 0
        func checkTime() throws { try checkActive() }
        mutating func node(_ element: ScriptWidgetRuntimeElement, depth: Int) throws {
            try checkActive()
            if let maximum = limits.maximumElementDepth, depth > maximum {
                throw HanlinScriptWidgetError("Widget exceeds the caller-selected element depth")
            }
            nodes += 1
            if let maximum = limits.maximumElementNodes, nodes > maximum {
                throw HanlinScriptWidgetError("Widget exceeds the caller-selected element count")
            }
            if let maximum = limits.maximumPropertiesPerElement, element.getProps().count > maximum {
                throw HanlinScriptWidgetError("Widget exceeds the caller-selected properties per element")
            }
            if element.tagAsString()?.lowercased() != "spacer",
               ["ultraThin", "thin", "regular", "thick", "ultraThick"].contains(element.getPropString("backgroundMaterial") ?? "") {
                materials += 1
                if let maximum = limits.maximumMaterialBackgrounds, materials > maximum {
                    throw HanlinScriptWidgetError("Widget exceeds the caller-selected material background count")
                }
            }
        }
        func value(_ object: Any) throws -> HanlinValue {
            try checkActive()
            return try HanlinWidgetJSON.value(object)
        }
    }

    // The same original component semantics, using explicit frames instead of
    // the Swift call stack. Arrays and root Fragments do not add element depth.
    private func freeze(_ input: ScriptWidgetRuntimeElement, budget: inout FreezeBudget,
                        context: JSContext) throws -> HanlinScriptWidgetPreparedNode {
        final class Frame {
            let tag: String
            let props: [String: HanlinValue]
            let sourceChildren: [Any]
            let retained: [ScriptWidgetRuntimeElement]
            let depth: Int
            var next = 0
            var children: [HanlinScriptWidgetPreparedNode.Child] = []
            init(tag: String, props: [String: HanlinValue], sourceChildren: [Any],
                 retained: [ScriptWidgetRuntimeElement], depth: Int) {
                self.tag = tag; self.props = props; self.sourceChildren = sourceChildren
                self.retained = retained; self.depth = depth
            }
        }
        var active: Set<ObjectIdentifier> = []
        func frame(_ input: ScriptWidgetRuntimeElement, depth: Int, unwrap: Bool,
                   budget: inout FreezeBudget) throws -> Frame {
            var element = input
            var retained: [ScriptWidgetRuntimeElement] = []
            var componentDepth = 0
            while true {
                try budget.checkTime()
                guard active.insert(ObjectIdentifier(element)).inserted else {
                    throw HanlinScriptWidgetError("Widget component cycle")
                }
                retained.append(element)
                if element.tagAsString() == nil {
                    componentDepth += 1
                    if let maximum = budget.limits.maximumElementDepth, componentDepth > maximum {
                        throw HanlinScriptWidgetError("Component exceeds the caller-selected resolution depth")
                    }
                    var arguments = element.getProps()
                    arguments["children"] = element.getChildren()
                    guard let result = element.tag.call(withArguments: [arguments])?.toObject() as? ScriptWidgetRuntimeElement else {
                        throw HanlinScriptWidgetError("Custom component must return a ScriptWidget element")
                    }
                    element = result
                    continue
                }
                let children = try HanlinOriginalScriptWidgetSession.flattenedChildValues(element.getChildren(),
                    checkCancellation: budget.checkActive)
                if unwrap, element.tagAsString() == "Fragment", children.count == 1,
                   let only = children.first as? ScriptWidgetRuntimeElement {
                    element = only
                    continue
                }
                try budget.node(element, depth: depth)
                guard let tag = element.tagAsString() else { throw HanlinScriptWidgetError("Invalid native widget element") }
                var props: [String: HanlinValue] = [:]
                for (key, value) in element.getProps() {
                    guard let key = key as? String else { throw HanlinScriptWidgetError("Invalid property key") }
                    props[key] = try budget.value(value)
                }
                return Frame(tag: tag, props: props, sourceChildren: children, retained: retained, depth: depth)
            }
        }
        var stack = [try frame(input, depth: 1, unwrap: true, budget: &budget)]
        while let current = stack.last {
            try budget.checkTime()
            if current.next < current.sourceChildren.count {
                let child = current.sourceChildren[current.next]
                current.next += 1
                if let child = child as? ScriptWidgetRuntimeElement {
                    stack.append(try frame(child, depth: current.depth + 1, unwrap: false, budget: &budget))
                } else { current.children.append(.value(try budget.value(child))) }
            } else {
                let node = HanlinScriptWidgetPreparedNode(tag: current.tag, props: current.props, children: current.children)
                current.retained.forEach { active.remove(ObjectIdentifier($0)) }
                stack.removeLast()
                if let parent = stack.last { parent.children.append(.element(node)) }
                else {
                    if let exception = context.exception { throw HanlinScriptWidgetError(exception.toString() ?? "Component exception") }
                    return node
                }
            }
        }
        throw HanlinScriptWidgetError("Native widget produced no root")
    }

    private static func resource(_ name: String) -> String? {
        HanlinOriginalScriptWidgetSession.supportScript(name)
    }
}


private struct HanlinScriptWidgetEvaluation: Codable, Sendable {
    let node: HanlinScriptWidgetPreparedNode?
    let values: [String: HanlinValue]
    let presentationEffect: HanlinNativePresentationEffect
    let dynamicIsland: HanlinScriptWidgetDynamicIsland?
}

/// Only immutable native values cross the JavaScript queue/caller boundary.
private final class HanlinScriptWidgetCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private let signal = DispatchSemaphore(value: 0)
    private var result: Result<HanlinScriptWidgetEvaluation, Error>?
    func finish(_ result: Result<HanlinScriptWidgetEvaluation, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result
        lock.unlock()
        signal.signal()
    }
    func wait(until deadline: ContinuousClock.Instant?, isActive: () -> Bool) -> Result<HanlinScriptWidgetEvaluation, Error> {
        // The caller owns this wait too. Return through the existing native
        // cancel/drain/finish path when its Task is cancelled.
        while !Task.isCancelled, isActive(), deadline.map({ ContinuousClock.now < $0 }) ?? true {
            lock.lock(); let current = result; lock.unlock()
            if let current { return current }
            if Thread.isMainThread {
                // Apple providers deliver UI authorization and some system
                // snapshots on the main run loop. Keep that real loop live.
                _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
            } else {
                _ = signal.wait(timeout: .now() + .milliseconds(10))
            }
        }
        if Task.isCancelled { return .failure(CancellationError()) }
        lock.lock(); defer { lock.unlock() }
        return result ?? .failure(HanlinScriptWidgetError("ScriptWidget execution was cancelled or exceeded its caller-selected deadline."))
    }
}
