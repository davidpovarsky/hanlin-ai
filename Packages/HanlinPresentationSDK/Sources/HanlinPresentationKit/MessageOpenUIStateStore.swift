import Foundation
import Observation

public struct PresentationMessageIdentity: Codable, Hashable, Sendable {
    public let appID: String
    public let conversationID: UUID
    public let messageID: UUID
    public init(appID: String, conversationID: UUID, messageID: UUID) {
        self.appID = appID; self.conversationID = conversationID; self.messageID = messageID
    }
}

public struct MessagePresentationSnapshot: Codable, Hashable, Sendable {
    public let identity: PresentationMessageIdentity
    public var profile: ResolvedPresentationProfile
    public var values: [String: PresentationValue]
    public var expandedActivityIDs: Set<String>
    public var activityDisclosure: HanlinActivityDisclosureState?
    public init(identity: PresentationMessageIdentity, profile: ResolvedPresentationProfile,
                values: [String: PresentationValue] = [:], expandedActivityIDs: Set<String> = [],
                activityDisclosure: HanlinActivityDisclosureState? = nil) {
        self.identity = identity; self.profile = profile; self.values = values
        self.expandedActivityIDs = expandedActivityIDs
        self.activityDisclosure = activityDisclosure
    }
}

/// The host owns exactly one instance per message, shared by every React and native
/// block. Hosts persist `snapshot` in their existing message store. No singleton,
/// separate chat database, network call or engine is introduced by presentation.
@MainActor @Observable
public final class MessageOpenUIStateStore {
    public let identity: PresentationMessageIdentity
    public let profile: ResolvedPresentationProfile
    public private(set) var values: [String: PresentationValue]
    public private(set) var expandedActivityIDs: Set<String>
    public private(set) var activityDisclosure: HanlinActivityDisclosureState?
    public private(set) var revision: UInt64 = 0
    @ObservationIgnored private var inspectionValues: [MessageInspectionKey: String] = [:]
    @ObservationIgnored private var inspectionOrder: [MessageInspectionKey] = []
    package func inspectionValue(for key: MessageInspectionKey) -> String? { inspectionValues[key] }
    package func setInspectionValue(_ value: String?, for key: MessageInspectionKey) {
        inspectionOrder.removeAll { $0 == key }
        if let value {
            inspectionValues[key] = value
            inspectionOrder.append(key)
        } else { inspectionValues.removeValue(forKey: key) }
        while inspectionOrder.count > 256 {
            inspectionValues.removeValue(forKey: inspectionOrder.removeFirst())
        }
    }
    @ObservationIgnored public var onChange: (@MainActor (MessagePresentationSnapshot) -> Void)?

    /// Ephemeral, allowlisted rendered text only. No tool state or wire source
    /// is exported. Matching the original part prevents stale copy after edits.
    @ObservationIgnored private var clipboardParts: [String: (MessageRichPart, String)] = [:]

    package func recordRenderedClipboardText(_ text: String, part: MessageRichPart) {
        guard part.identity == identity, part.isComplete, !text.isEmpty,
              text.utf8.count <= 131_072 else { return }
        guard clipboardParts[part.id] != nil || clipboardParts.count < 48 else { return }
        clipboardParts[part.id] = (part, text)
    }

    public func renderedClipboardText(for parts: [MessageRichPart]) -> [String: String] {
        var result: [String: String] = [:]
        for part in parts where part.identity == identity && part.isComplete {
            guard case .openUI = part.payload else { continue }
            let matches = clipboardParts.values.filter { stored, _ in
                stored.identity == part.identity && stored.payload == part.payload
                    && (stored.id == part.id || stored.id.hasSuffix("/" + part.id))
            }
            // Ambiguous projections never guess which displayed block was copied.
            if matches.count == 1 { result[part.id] = matches[0].1 }
        }
        return result
    }

    public init(snapshot: MessagePresentationSnapshot) {
        self.identity = snapshot.identity; self.profile = snapshot.profile
        self.values = snapshot.values; self.expandedActivityIDs = snapshot.expandedActivityIDs
        self.activityDisclosure = snapshot.activityDisclosure
    }
    public var snapshot: MessagePresentationSnapshot {
        .init(identity: identity, profile: profile, values: values, expandedActivityIDs: expandedActivityIDs,
              activityDisclosure: activityDisclosure)
    }

    /// Runtime field changes are deltas against the same message's raw state map.
    /// Preserve values owned by sibling blocks when an upstream renderer reports
    /// only the fields it has mounted. Exact equal updates do not echo forever.
    public func merge(_ updates: [String: PresentationValue]) {
        let merged = values.merging(updates) { _, new in new }
        guard !rendererValuesEqual(.object(merged), .object(values)) else { return }
        values = merged; changed()
    }
    public func set(_ value: PresentationValue, for key: String) { merge([key: value]) }
    /// Apply only fields changed by this renderer. A delayed sibling snapshot must
    /// not roll back a more recent edit in another block. $variables are atomic;
    /// ordinary form maps merge their independently changed fields.
    public func mergeRendererState(_ next: [String: PresentationValue], previous: [String: PresentationValue]) {
        merge(rendererUpdates(next, previous: previous))
    }

    /// A persistent document validates the full candidate before acknowledging
    /// a renderer. Rejected input stays in that renderer's editable draft, not
    /// in shared sibling state. Returning to the old valid baseline can recover
    /// even when the renderer reports no delta against its last acknowledgement.
    package func mergeRendererState(_ next: [String: PresentationValue], previous: [String: PresentationValue],
                                    validating validate: (MessagePresentationSnapshot) throws -> Void) throws {
        let merged = values.merging(rendererUpdates(next, previous: previous)) { _, new in new }
        var candidate = snapshot
        candidate.values = merged
        try validate(candidate)
        guard !rendererValuesEqual(.object(merged), .object(values)) else { return }
        values = merged; changed()
    }

    private func rendererUpdates(_ next: [String: PresentationValue], previous: [String: PresentationValue]) -> [String: PresentationValue] {
        var updates: [String: PresentationValue] = [:]
        for (key, value) in next where !rendererValuesEqual(value, previous[key]) {
            if !key.hasPrefix("$"), let fields = value.object, fields["componentType"] == nil {
                let oldFields = previous[key]?.object ?? [:]
                var currentFields = values[key]?.object ?? [:]
                for (field, fieldValue) in fields where !rendererValuesEqual(fieldValue, oldFields[field]) {
                    currentFields[field] = fieldValue
                }
                updates[key] = .object(currentFields)
            } else { updates[key] = value }
        }
        return updates
    }
    // Keep the original JavaScript string values through nested form state.
    private func rendererValuesEqual(_ left: PresentationValue?, _ right: PresentationValue?) -> Bool {
        switch (left, right) {
        case (.some(.string(let left)), .some(.string(let right))):
            return left.utf8.elementsEqual(right.utf8)
        case (.some(.array(let left)), .some(.array(let right))):
            return left.count == right.count &&
                zip(left, right).allSatisfy { rendererValuesEqual($0.0, $0.1) }
        case (.some(.object(let left)), .some(.object(let right))):
            return left.count == right.count &&
                left.allSatisfy { rendererValuesEqual($0.value, right[$0.key]) }
        default:
            return left == right
        }
    }
    public func setExpanded(_ expanded: Bool, activityID: String) {
        let wasExpanded = expandedActivityIDs.contains(activityID)
        guard expanded != wasExpanded else { return }
        if expanded { expandedActivityIDs.insert(activityID) }
        else { expandedActivityIDs.remove(activityID) }
        changed()
    }
    public func setActivityDisclosure(_ value: HanlinActivityDisclosureState) {
        guard activityDisclosure != value else { return }
        activityDisclosure = value
        changed()
    }
    private func changed() { revision &+= 1; onChange?(snapshot) }
}

package struct MessageInspectionKey: Hashable, Sendable {
    package let part: MessageRichPart
    package let policy: String
    package let nodeID: String
    package init(part: MessageRichPart, policy: String, nodeID: String) {
        self.part = part; self.policy = policy; self.nodeID = nodeID
    }
}

public struct MessageRichPart: Codable, Hashable, Sendable, Identifiable {
    public enum Payload: Codable, Hashable, Sendable {
        case markdown(String)
        case openUI(program: String, target: OpenUIRenderTarget)
    }
    public let id: String
    public let identity: PresentationMessageIdentity
    public let streamOrder: Int
    public let catalogVersions: [PresentationReference]
    public let payload: Payload
    public let isComplete: Bool
    public init(id: String, identity: PresentationMessageIdentity, streamOrder: Int,
                catalogVersions: [PresentationReference], payload: Payload, isComplete: Bool) {
        self.id = id; self.identity = identity; self.streamOrder = streamOrder
        self.catalogVersions = catalogVersions; self.payload = payload; self.isComplete = isComplete
    }
}

/// A UI event returns to the host with its originating message and part. The host
/// resolves its existing live session and permission broker; this object has none.
public struct PresentationAction: Codable, Hashable, Sendable {
    public let identity: PresentationMessageIdentity
    public let partID: String
    public let name: String
    public let parameters: [String: PresentationValue]
    public let toolInvocation: PresentationToolInvocationContext?
    public init(identity: PresentationMessageIdentity, partID: String, name: String,
                parameters: [String: PresentationValue], toolInvocation: PresentationToolInvocationContext? = nil) {
        self.identity = identity; self.partID = partID; self.name = name; self.parameters = parameters
        self.toolInvocation = toolInvocation
    }
}

@MainActor
public protocol HanlinPresentationHost: AnyObject {
    var presentationDescriptor: HostPresentationDescriptor { get }
    func performPresentationAction(_ action: PresentationAction) async throws -> PresentationValue
    func openPresentationDestination(_ destination: String, origin: PresentationMessageIdentity) async throws
}
