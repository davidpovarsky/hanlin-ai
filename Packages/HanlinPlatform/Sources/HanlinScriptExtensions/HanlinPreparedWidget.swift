import CryptoKit
import Foundation
import OSLog
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptUI
import HanlinScriptWidgetOriginal

public struct HanlinWidgetActionContext: Codable, Hashable, Sendable {
    public let identity: HanlinScriptExtensionIdentity
    public let engine: HanlinWidgetEngine
    public let artifactSHA256: String
    public let family: String
    public let environment: [String: HanlinValue]
    public let actions: [HanlinWidgetActionDeclaration]
    public let resources: [String: URL]
    public let presentation: HanlinNativePresentationRequest?
    /// Optional for old persisted commands and ordinary widgets.
    public let presentationRevision: UInt64?
    /// A placement's optional text override for the existing widget-param environment value.
    public let placementParameter: String?

    public init(identity: HanlinScriptExtensionIdentity, engine: HanlinWidgetEngine,
                artifactSHA256: String, family: String, environment: [String: HanlinValue] = [:],
                actions: [HanlinWidgetActionDeclaration] = [], resources: [String: URL] = [:],
                placementParameter: String? = nil,
                presentation: HanlinNativePresentationRequest? = nil, presentationRevision: UInt64? = nil) {
        self.identity = identity
        self.engine = engine
        self.artifactSHA256 = artifactSHA256
        self.family = family
        self.environment = environment
        self.actions = actions
        self.resources = resources
        self.presentation = presentation
        self.presentationRevision = presentationRevision
        self.placementParameter = placementParameter
    }
}

public enum HanlinPreparedWidget: Sendable {
    case legacy(HanlinScriptWidgetSnapshot)
    case expo(node: HanlinValue, context: HanlinWidgetActionContext)
    case scriptwidget(node: HanlinScriptWidgetPreparedNode, context: HanlinWidgetActionContext)
    case failure(String)

    /// Retain historical whole-widget navigation only when it cannot cover an
    /// interactive control. Native engines always route through their own links.
    public var passiveLegacyURL: URL? {
        guard case let .legacy(widget) = self, widget.engine == .legacy,
              !Self.containsButton(widget.root) else { return nil }
        return widget.deepLink
    }

    private static func containsButton(_ node: HanlinScriptUINode) -> Bool {
        node.kind == .button || node.children.contains(where: containsButton)
    }
}

public struct HanlinScriptWidgetPreparedNode: Codable, Hashable, Sendable {
    public let tag: String
    public let props: [String: HanlinValue]
    public let children: [Child]
    public indirect enum Child: Codable, Hashable, Sendable {
        case element(HanlinScriptWidgetPreparedNode)
        case value(HanlinValue)
    }
    public init(tag: String, props: [String: HanlinValue], children: [Child]) {
        self.tag = tag
        self.props = props
        self.children = children
    }
}

extension HanlinScriptWidgetPreparedNode {
    private enum NodeKey: String, CodingKey { case tag, props, children }
    private enum ChildKey: String, CodingKey { case element, value }
    private enum AssociatedKey: String, CodingKey { case value = "_0" }

    public func encode(to encoder: Encoder) throws {
        var pending: [(HanlinScriptWidgetPreparedNode, Encoder)] = [(self, encoder)]
        while let (node, encoder) = pending.popLast() {
            var fields = encoder.container(keyedBy: NodeKey.self)
            try fields.encode(node.tag, forKey: .tag)
            try fields.encode(node.props, forKey: .props)
            var children = fields.nestedUnkeyedContainer(forKey: .children)
            for child in node.children {
                var envelope = children.nestedContainer(keyedBy: ChildKey.self)
                switch child {
                case let .element(element):
                    var associated = envelope.nestedContainer(keyedBy: AssociatedKey.self, forKey: .element)
                    pending.append((element, associated.superEncoder(forKey: .value)))
                case let .value(value):
                    var associated = envelope.nestedContainer(keyedBy: AssociatedKey.self, forKey: .value)
                    try associated.encode(value, forKey: .value)
                }
            }
        }
    }

    public init(from decoder: Decoder) throws {
        final class Frame {
            let tag: String
            let props: [String: HanlinValue]
            var input: UnkeyedDecodingContainer
            var children: [Child] = []
            init(_ decoder: Decoder) throws {
                let fields = try decoder.container(keyedBy: NodeKey.self)
                tag = try fields.decode(String.self, forKey: .tag)
                props = try fields.decode([String: HanlinValue].self, forKey: .props)
                input = try fields.nestedUnkeyedContainer(forKey: .children)
            }
        }
        var stack = [try Frame(decoder)]
        var root: HanlinScriptWidgetPreparedNode?
        while let frame = stack.last {
            if frame.input.isAtEnd {
                let node = Self(tag: frame.tag, props: frame.props, children: frame.children)
                stack.removeLast()
                if let parent = stack.last { parent.children.append(.element(node)) }
                else { root = node }
            } else {
                let envelope = try frame.input.nestedContainer(keyedBy: ChildKey.self)
                guard envelope.allKeys.count == 1 else {
                    throw DecodingError.dataCorrupted(.init(codingPath: envelope.codingPath,
                        debugDescription: "Widget child must contain exactly one element or value"))
                }
                if envelope.contains(.element) {
                    let associated = try envelope.nestedContainer(keyedBy: AssociatedKey.self, forKey: .element)
                    stack.append(try Frame(associated.superDecoder(forKey: .value)))
                } else {
                    let associated = try envelope.nestedContainer(keyedBy: AssociatedKey.self, forKey: .value)
                    frame.children.append(.value(try associated.decode(HanlinValue.self, forKey: .value)))
                }
            }
        }
        guard let root else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Widget root is missing"))
        }
        self = root
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        var work = [(lhs, rhs)]
        while let (left, right) = work.popLast() {
            guard left.tag == right.tag, left.props == right.props, left.children.count == right.children.count else { return false }
            for (left, right) in zip(left.children, right.children) {
                switch (left, right) {
                case let (.element(left), .element(right)): work.append((left, right))
                case let (.value(left), .value(right)): if left != right { return false }
                default: return false
                }
            }
        }
        return true
    }

    public func hash(into hasher: inout Hasher) {
        var work: [Child] = [.element(self)]
        while let child = work.popLast() {
            switch child {
            case let .element(node):
                hasher.combine(0); hasher.combine(node.tag); hasher.combine(node.props); hasher.combine(node.children.count)
                work.append(contentsOf: node.children.reversed())
            case let .value(value): hasher.combine(1); hasher.combine(value)
            }
        }
    }
}

enum HanlinWidgetJSON {
    /// This is a typed Foundation bridge, not a second JSON parser. Explicit
    /// frames reject cycles before Foundation sees them and avoid recursive
    /// HanlinValue/JSONValue conversions at the widget boundary.
    static func value(_ object: Any) throws -> HanlinValue {
        _ = try HanlinOriginalScriptWidgetSession.jsonData(object)
        enum Step {
            case visit(Any)
            case array(NSArray, Int)
            case object(NSDictionary, [String])
        }
        var work: [Step] = [.visit(object)]
        var values: [HanlinValue] = []
        var active = Set<ObjectIdentifier>()
        while let step = work.popLast() {
            switch step {
            case let .visit(value):
                if value is NSNull { values.append(.null) }
                else if let text = value as? String { values.append(.string(text)) }
                else if let number = value as? NSNumber {
                    // Preserve the original Foundation/canonical numeric wire,
                    // including integral NSNumber doubles and negative zero.
                    // Only a scalar reaches the existing parser: no recursion.
                    let bytes = try JSONSerialization.data(withJSONObject: number, options: [.fragmentsAllowed])
                    let scalar = try HanlinJSONValue.decodeCanonicalJSON(bytes, limits: .unbounded)
                    values.append(try HanlinValue(jsonValue: scalar))
                } else if let array = value as? NSArray {
                    guard active.insert(ObjectIdentifier(array)).inserted else { throw HanlinScriptWidgetError("Widget JSON contains a cycle") }
                    work.append(.array(array, array.count))
                    for index in (0..<array.count).reversed() { work.append(.visit(array.object(at: index))) }
                } else if let object = value as? NSDictionary {
                    guard active.insert(ObjectIdentifier(object)).inserted else { throw HanlinScriptWidgetError("Widget JSON contains a cycle") }
                    var keys: [String] = []
                    for key in object.allKeys {
                        guard let key = key as? String else { throw HanlinScriptWidgetError("Widget JSON object requires string keys") }
                        keys.append(key)
                    }
                    work.append(.object(object, keys))
                    for key in keys.reversed() { work.append(.visit(object.object(forKey: key)!)) }
                } else { throw HanlinScriptWidgetError("Widget value is not representable as JSON") }
            case let .array(array, count):
                let items = Array(values.suffix(count))
                values.removeLast(count)
                values.append(.array(items))
                active.remove(ObjectIdentifier(array))
            case let .object(object, keys):
                let items = Array(values.suffix(keys.count))
                values.removeLast(keys.count)
                values.append(.object(try HanlinObject(uniqueMembers: zip(keys, items).map { (key: $0.0, value: $0.1) })))
                active.remove(ObjectIdentifier(object))
            }
        }
        guard let result = values.last else { throw HanlinScriptWidgetError("Widget JSON is empty") }
        return result
    }

    static func object(_ value: HanlinValue) throws -> Any {
        enum Step {
            case visit(HanlinValue)
            case array(Int)
            case object([String])
        }
        var work: [Step] = [.visit(value)]
        var values: [Any] = []
        while let step = work.popLast() {
            switch step {
            case let .visit(value):
                switch value {
                case .null: values.append(NSNull())
                case let .bool(value): values.append(value)
                case let .integer(value): values.append(value)
                case let .number(value):
                    guard value.isFinite else { throw HanlinScriptWidgetError("Widget JSON contains a non-finite number") }
                    values.append(value)
                case let .string(value): values.append(value)
                case let .data(value): values.append(value)
                case let .array(items):
                    work.append(.array(items.count))
                    for item in items.reversed() { work.append(.visit(item)) }
                case let .object(items):
                    let members = Array(items)
                    work.append(.object(members.map(\.key)))
                    for item in members.reversed() { work.append(.visit(item.value)) }
                }
            case let .array(count):
                let items = Array(values.suffix(count))
                values.removeLast(count); values.append(items)
            case let .object(keys):
                let items = Array(values.suffix(keys.count))
                values.removeLast(keys.count)
                values.append(Dictionary(uniqueKeysWithValues: zip(keys, items)))
            }
        }
        guard let result = values.last else { throw HanlinScriptWidgetError("Widget value is empty") }
        return result
    }

    static func dictionary(_ object: [String: Any]) throws -> [String: HanlinValue] {
        try object.mapValues(value)
    }
}

extension HanlinScriptExtensionStore {
    public func loadProgram(for widget: HanlinScriptWidgetSnapshot) throws -> (HanlinWidgetProgram, String) {
        let ref: String?, digest: String?
        switch widget.payload {
        case let .expo(descriptor): (ref, digest) = (descriptor.layoutRef, descriptor.layoutSHA256)
        case let .scriptwidget(descriptor): (ref, digest) = (descriptor.scriptRef, descriptor.scriptSHA256)
        default: throw HanlinWidgetProgramError.invalidProgram
        }
        guard let ref, let digest else { throw HanlinScriptExtensionStoreError.artifactMissing }
        let bytes = try loadVerifiedArtifact(ref: ref, sha256: digest,
            installedPackageID: widget.identity.installedPackageID, generation: widget.identity.generation)
        let program = try JSONDecoder().decode(HanlinWidgetProgram.self, from: bytes)
        try program.validate(engine: widget.engine)
        guard program.families.contains(widget.family) else { throw HanlinWidgetProgramError.invalidProgram }
        return (program, digest)
    }
}

public enum HanlinWidgetPreparation {
    private static let renderLogger = Logger(subsystem: "com.hanlin.ai", category: "WidgetRender")

    /// Observe only a fallback that has already passed the existing cache checks.
    /// Length-prefixed identity fields are hashed; no names, settings, props,
    /// authored output or error content are written to the system log.
    private static func recordRetainedExpoRender(
        snapshot: HanlinScriptExtensionSnapshot, widget: HanlinScriptWidgetSnapshot,
        instance: HanlinWidgetInstance, programSHA256: String, stateRevision: UInt64,
        placementParameter: String?
    ) {
        guard let retained = snapshot.widgetLastSuccessfulRenders.first(where: {
            $0.matches(widget: widget, instance: instance, programSHA256: programSHA256,
                placementParameter: placementParameter)
        }) else { return }
        let identity = widget.identity
        let fields = [identity.installedPackageID.rawValue, identity.packageID.rawValue,
                      String(identity.generation), identity.entrypointID, identity.variantID]
        let material = fields.map { "\($0.utf8.count):\($0)" }.joined()
        let identitySHA256 = SHA256.hash(data: Data(material.utf8))
            .map { String(format: "%02x", $0) }.joined()
        renderLogger.error("widget_render_retained v=1 engine=expo identitySHA256=\(identitySHA256, privacy: .public) generation=\(identity.generation) family=\(widget.family, privacy: .public) programSHA256=\(programSHA256, privacy: .public) stateRevision=\(stateRevision) renderSHA256=\(retained.renderSHA256, privacy: .public) pid=\(ProcessInfo.processInfo.processIdentifier)")
    }

    /// nil preserves the original environment; an empty string is an explicit override.
    /// The placement shares the selected instance's state, not its parameter.
    public static func prepare(store: HanlinScriptExtensionStore, entityID: String, family: String,
                               placementParameter: String? = nil) -> HanlinPreparedWidget {
        do {
          var prepared = HanlinPreparedWidget.failure("Widget preparation did not finish")
          try store.update { snapshot in
            guard let snapshot,
                  let widget = snapshot.widgets.first(where: { widget in
                      HanlinWidgetInstance(identity: widget.identity, engine: widget.engine, displayName: widget.displayName).entityID == entityID
                          && widget.family == family
                  }) else {
                      if let snapshot, snapshot.widgets.contains(where: { widget in
                          HanlinWidgetInstance(identity: widget.identity, engine: widget.engine, displayName: widget.displayName).entityID == entityID
                      }) {
                          throw HanlinScriptWidgetError("This widget does not support the \(family) size.")
                      }
                      throw HanlinScriptWidgetError("The selected widget is unavailable, disabled or belongs to an older generation.")
                  }
            if case let .malformed(reason) = widget.payload { throw HanlinScriptWidgetError(reason) }
            guard !snapshot.inactiveWidgetInstallations.contains(widget.identity.installedPackageID.rawValue) else { throw HanlinScriptWidgetError("Widget package is being updated or is disabled.") }
            guard widget.validUntil > .now else { throw HanlinScriptWidgetError("The widget snapshot has expired. Open Hanlin to republish it.") }
            if widget.engine == .legacy {
                guard placementParameter == nil else {
                    throw HanlinScriptWidgetError("This legacy widget does not support a placement parameter.")
                }
                prepared = .legacy(widget); return snapshot
            }
            guard let instance = snapshot.widgetInstances.first(where: { $0.identity == widget.identity && $0.engine == widget.engine }) else {
                throw HanlinScriptWidgetError("This widget instance is no longer active.")
            }
            let (program, digest) = try store.loadProgram(for: widget)
            let state = snapshot.widgetStates.first { $0.identity == widget.identity && $0.engine == widget.engine }
            guard state == nil || state?.artifactSHA256 == digest else { throw HanlinWidgetActionError.staleArtifact }
            var environment: [String: HanlinValue] = ["widgetFamily": .string(family), "family": .string(family),
                "timestamp": .number(Date.now.timeIntervalSince1970 * 1_000)]
            environment["settings"] = try HanlinWidgetJSON.value(instance.settings.mapValues { $0.toAny() })
            if let placementParameter { environment["widget-param"] = .string(placementParameter) }
            if case let .scriptwidget(descriptor) = widget.payload {
                environment.merge(descriptor.environment ?? [:]) { current, _ in current }
            }
            let resources = try store.materializeResources(program.resources, identity: widget.identity)
            let context = HanlinWidgetActionContext(identity: widget.identity, engine: widget.engine, artifactSHA256: digest,
                family: family, environment: environment, actions: program.actions, resources: resources,
                placementParameter: placementParameter)
            if widget.engine == .expo {
                let props = state?.values ?? {
                    if case let .expo(descriptor) = widget.payload { return descriptor.props ?? [:] }
                    return [:]
                }()
                let node: HanlinValue
                do {
                    let rendered = try HanlinExpoWidgetsRuntime.shared.render(layout: program.javaScript,
                        props: props.mapValues { $0.toAny() }, environment: environment.mapValues { $0.toAny() }).get()
                    node = try HanlinWidgetJSON.value(rendered)
                } catch {
                    guard let cached = try? store.lastSuccessfulWidgetNode(in: snapshot, widget: widget,
                        instance: instance, programSHA256: digest, placementParameter: placementParameter),
                        case let .expo(previous) = cached else { throw error }
                    prepared = .expo(node: previous, context: context)
                    recordRetainedExpoRender(snapshot: snapshot, widget: widget, instance: instance,
                        programSHA256: digest, stateRevision: state?.revision ?? 0,
                        placementParameter: placementParameter)
                    return snapshot
                }
                prepared = .expo(node: node, context: context)
                let record = try store.storeSuccessfulWidgetNode(.expo(node), widget: widget,
                    instance: instance, programSHA256: digest, placementParameter: placementParameter)
                return snapshot.retainingSuccessfulWidgetRender(record)
            }
            let result: HanlinScriptWidgetExecution
            do {
                result = try HanlinScriptWidgetRuntime.shared.run(program: program, values: state?.values ?? [:], environment: environment,
                    nativeRoot: store.root.appendingPathComponent("ScriptWidgetOriginal/v1", isDirectory: true),
                    nativeIdentity: try HanlinScriptWidgetRuntime.nativeIdentity(widget.identity, artifactSHA256: digest))
            } catch {
                guard let cached = try? store.lastSuccessfulWidgetNode(in: snapshot, widget: widget,
                    instance: instance, programSHA256: digest, placementParameter: placementParameter),
                    case let .scriptwidget(previous) = cached else { throw error }
                prepared = .scriptwidget(node: previous, context: context)
                return snapshot
            }
            prepared = .scriptwidget(node: result.node, context: context)
            let record = try store.storeSuccessfulWidgetNode(.scriptwidget(result.node), widget: widget,
                instance: instance, programSHA256: digest, placementParameter: placementParameter)
            // ScriptWidget scripts can populate typed storage during timeline
            // preparation too. Publish those writes in this same transaction;
            // a concurrent AppIntent cannot be overwritten by an old read.
            // Swift string equality folds canonically equivalent Unicode.
            // Compare the original persisted encoding so exact storage writes survive.
            let nextValues = try HanlinScriptExtensionStore.encoded(result.values)
            let previousValues = try HanlinScriptExtensionStore.encoded(state?.values ?? [:])
            guard nextValues != previousValues else { return snapshot.retainingSuccessfulWidgetRender(record) }
            guard (state?.revision ?? 0) < UInt64.max else { throw HanlinWidgetActionError.invalidState }
            let updated = HanlinWidgetInstanceState(identity: widget.identity, engine: widget.engine, artifactSHA256: digest,
                revision: (state?.revision ?? 0) + 1, values: result.values, committedNonces: state?.committedNonces ?? [])
            return snapshot.retainingSuccessfulWidgetRender(record,
                states: snapshot.widgetStates.filter { !($0.identity == widget.identity && $0.engine == widget.engine) } + [updated])
          }
          return prepared
        } catch { return .failure("Widget preparation failed: \(error)") }
    }
}
