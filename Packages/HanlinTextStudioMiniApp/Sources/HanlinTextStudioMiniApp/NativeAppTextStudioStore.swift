import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
#if canImport(Combine)
import Combine

@MainActor
public final class NativeAppTextStudioStore: ObservableObject {
    @Published public var draft: String {
        didSet {
            guard !installingOwnerSnapshot else { return }
            guard allowsStoreMutation else {
                draft = oldValue
                return
            }
            storage.setPersistentString(draft, forKey: draftKey)
        }
    }
    @Published public private(set) var history: [NativeAppTextStudioHistoryItem]

    @Published private(set) var instanceEditingEnabled = true
    private var instanceAdmission: (@MainActor () -> Bool)?
    private var installingOwnerSnapshot = false
    private var instanceInputFinisher: (@MainActor () throws -> Void)?
    private var instanceInputSynchronizer: (@MainActor (String, String) throws -> Void)?
    private var activeInputEpoch: UUID?
    @Published private(set) var instanceInputError: String?
    @Published private(set) var instanceInputEpoch: UUID?

    var isInstanceOwned: Bool { instanceAdmission != nil }
    var acceptsInput: Bool {
        instanceEditingEnabled && (instanceAdmission?() ?? true)
    }
    var allowsStoreMutation: Bool {
        acceptsInput && (!isInstanceOwned || (instanceInputEpoch != nil
            && activeInputEpoch == instanceInputEpoch))
    }

    func acceptsInput(expected: UUID?) -> Bool {
        guard acceptsInput else { return false }
        if isInstanceOwned {
            return instanceInputEpoch != nil && expected == instanceInputEpoch
        }
        return expected == nil
    }

    func bindInstanceAdmission(_ admission: @escaping @MainActor () -> Bool) {
        precondition(instanceAdmission == nil, "A Text Studio store is bound only once")
        instanceAdmission = admission
        instanceInputEpoch = UUID()
    }

    func bindInstanceInputFinisher(
        _ finish: @escaping @MainActor () throws -> Void,
        synchronize: @escaping @MainActor (String, String) throws -> Void
    ) {
        precondition(instanceInputFinisher == nil && instanceInputSynchronizer == nil,
                     "The actual input frontier is bound once")
        instanceInputFinisher = finish
        instanceInputSynchronizer = synchronize
    }

    @discardableResult
    func performInputAction(expected: UUID?, _ action: @MainActor () -> Void) -> Bool {
        guard acceptsInput(expected: expected) else { return false }
        do {
            try instanceInputFinisher?()
            guard acceptsInput(expected: expected) else { return false }
            let previous = activeInputEpoch
            activeInputEpoch = expected
            defer { activeInputEpoch = previous }
            if instanceInputError != nil { instanceInputError = nil }
            let finishedDraft = draft
            action()
            if isInstanceOwned && !draft.utf8.elementsEqual(finishedDraft.utf8) {
                // A later drain must not mistake the old native text for input
                // after Sample/Clear/Replace Draft changed the original store.
                // Reconcile the admitted endpoint before this action returns.
                guard let synchronize = instanceInputSynchronizer else {
                    throw NativeAppTextStudioInstanceError.inputUnavailable
                }
                try synchronize(finishedDraft, draft)
            }
            guard acceptsInput(expected: expected) else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
            return true
        } catch {
            instanceInputError = isInstanceOwned && !instanceEditingEnabled
                ? "The draft is preserved, but this editor needs recovery before saving."
                : "Finish the current text entry before continuing."
            return false
        }
    }

    @discardableResult
    func acceptNativeInput(_ text: String, expected: UUID) -> Bool {
        guard acceptsInput(expected: expected) else { return false }
        let previous = activeInputEpoch
        activeInputEpoch = expected
        defer { activeInputEpoch = previous }
        draft = text
        return draft.utf8.elementsEqual(text.utf8)
    }

    func clearInstanceInputError() { instanceInputError = nil }

    func setInstanceEditingEnabled(_ enabled: Bool) {
        precondition(isInstanceOwned, "Only an instance owns this editing gate")
        instanceEditingEnabled = enabled
    }

    func installOwnerSnapshot(draft: String, history: [NativeAppTextStudioHistoryItem]) {
        precondition(isInstanceOwned && !instanceEditingEnabled,
                     "Owner replacement requires a frozen instance store")
        installingOwnerSnapshot = true
        defer { installingOwnerSnapshot = false }
        self.draft = draft
        self.history = history
        instanceInputEpoch = UUID()
        instanceInputError = nil
    }

    private let storage: any TextStudioStorage
    private let draftKey = "draft"
    private let historyKey = "history"

    public init(storage: any TextStudioStorage = UserDefaultsTextStudioStorage()) {
        self.storage = storage
        self.draft = storage.persistentString(forKey: draftKey) ?? ""
        if let data = storage.persistentData(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([NativeAppTextStudioHistoryItem].self, from: data) {
            self.history = decoded
        } else {
            self.history = []
        }
    }

    public func addHistory(operation: String, input: String, output: String) {
        guard allowsStoreMutation else { return }
        history.insert(NativeAppTextStudioHistoryItem(operation: operation, input: input, output: output), at: 0)
        history = Array(history.prefix(40))
        persistHistory()
    }

    public func clearHistory() {
        guard allowsStoreMutation else { return }
        history = []
        storage.removePersistentValue(forKey: historyKey)
    }

    public func removeHistory(at offsets: IndexSet) {
        guard allowsStoreMutation else { return }
        for index in offsets.sorted(by: >) {
            history.remove(at: index)
        }
        persistHistory()
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            storage.setPersistentData(data, forKey: historyKey)
        }
    }
}

/// Text Studio's app-owned state, distinct from a native rich-document payload.
/// Only the native document owner may admit this format for nativeapp.textstudio.
/// No native identity, reference, revision, commit or asset authority is encoded here.
public enum NativeAppTextStudioInstancePayload {
    public static let format = "nativeapp.textstudio.state"
    public static let version: Int64 = 1
    public static let maximumBytes = 128 * 1_024

    public static func initialState(draft: String = "") throws -> Data {
        try HanlinJSONValue.object([
            "format": .string(format),
            "version": .integer(version),
            "appID": .string("nativeapp.textstudio"),
            "draft": .string(draft),
            "history": .array([])
        ]).canonicalJSONData(limits: limits)
    }

    public static func validate(_ data: Data) throws {
        _ = try NativeAppTextStudioDocumentState(data: data)
    }

    fileprivate static var limits: HanlinValueLimits {
        HanlinValueLimits(maximumPayloadBytes: maximumBytes)
    }
}

/// A returned native outcome is retained even when delivery or later admission
/// fails. This error is not evidence that the native operation was rolled back.
public enum NativeAppTextStudioInstanceError: Error {
    case unsupportedPayload
    case nonCanonicalPayload
    case ambiguousHistory
    case changedHistoryIdentity
    case unexpectedStorageKey
    case inputUnavailable
    case inputNotFinished
    case pendingInput
    case operationInProgress
    case recoveryRequired
    case nativeResult(HanlinMiniAppInstanceMutationResult)
}

private struct NativeAppTextStudioDocumentState {
    private(set) var members: HanlinObject<HanlinJSONValue>
    private(set) var historyValues: [HanlinJSONValue]
    private(set) var historyItems: [NativeAppTextStudioHistoryItem]

    var draft: String {
        get {
            guard case let .string(value) = members["draft"] else {
                preconditionFailure("Validated Text Studio draft is missing")
            }
            return value
        }
        set { members["draft"] = .string(newValue) }
    }

    init(data: Data) throws {
        let value = try HanlinJSONValue.decodeCanonicalJSON(
            data, limits: NativeAppTextStudioInstancePayload.limits)
        guard try value.canonicalJSONData(
            limits: NativeAppTextStudioInstancePayload.limits) == data else {
            throw NativeAppTextStudioInstanceError.nonCanonicalPayload
        }
        guard case let .object(members) = value,
              members["format"] == .string(NativeAppTextStudioInstancePayload.format),
              members["version"] == .integer(NativeAppTextStudioInstancePayload.version),
              members["appID"] == .string("nativeapp.textstudio"),
              case .string = members["draft"],
              case let .array(history) = members["history"] else {
            throw NativeAppTextStudioInstanceError.unsupportedPayload
        }
        let items = try Self.decodeHistory(history)
        self.members = members
        self.historyValues = history
        self.historyItems = items
    }

    func encoded() throws -> Data {
        try HanlinJSONValue.object(members).canonicalJSONData(
            limits: NativeAppTextStudioInstancePayload.limits)
    }

    func encodedHistory() throws -> Data {
        try HanlinJSONValue.array(historyValues).canonicalJSONData(
            limits: NativeAppTextStudioInstancePayload.limits)
    }

    mutating func replaceHistory(with data: Data) throws {
        let value = try HanlinJSONValue.decodeCanonicalJSON(
            data, limits: NativeAppTextStudioInstancePayload.limits)
        guard case let .array(values) = value else {
            throw NativeAppTextStudioInstanceError.unsupportedPayload
        }
        let items = try Self.decodeHistory(values)
        var previous: [UUID: (NativeAppTextStudioHistoryItem, HanlinJSONValue)] = [:]
        for (item, value) in zip(historyItems, historyValues) {
            guard previous.updateValue((item, value), forKey: item.id) == nil else {
                throw NativeAppTextStudioInstanceError.ambiguousHistory
            }
        }
        var retained: [HanlinJSONValue] = []
        for (item, value) in zip(items, values) {
            if let (original, raw) = previous[item.id] {
                // Original Text Studio only prepends/removes history. Reuse the
                // complete old object, including every unknown member, when its
                // actual immutable known fields are unchanged.
                guard Self.exactKnownFields(original, item) else {
                    throw NativeAppTextStudioInstanceError.changedHistoryIdentity
                }
                retained.append(raw)
            } else {
                retained.append(value)
            }
        }
        historyValues = retained
        historyItems = items
        members["history"] = .array(retained)
    }

    mutating func clearHistory() {
        historyValues = []
        historyItems = []
        members["history"] = .array([])
    }

    private static func decodeHistory(
        _ values: [HanlinJSONValue]
    ) throws -> [NativeAppTextStudioHistoryItem] {
        guard values.count <= 40 else {
            throw NativeAppTextStudioInstanceError.unsupportedPayload
        }
        var result: [NativeAppTextStudioHistoryItem] = []
        var identifiers = Set<UUID>()
        for value in values {
            guard case let .object(members) = value,
                  case let .string(identifier) = members["id"],
                  let id = UUID(uuidString: identifier),
                  identifiers.insert(id).inserted else {
                throw NativeAppTextStudioInstanceError.ambiguousHistory
            }
            let encoded = try value.canonicalJSONData(
                limits: NativeAppTextStudioInstancePayload.limits)
            let item = try JSONDecoder().decode(NativeAppTextStudioHistoryItem.self, from: encoded)
            guard item.id == id else {
                throw NativeAppTextStudioInstanceError.ambiguousHistory
            }
            result.append(item)
        }
        return result
    }

    private static func exactKnownFields(
        _ left: NativeAppTextStudioHistoryItem,
        _ right: NativeAppTextStudioHistoryItem
    ) -> Bool {
        left.id == right.id
            && left.createdAt.timeIntervalSinceReferenceDate.bitPattern
                == right.createdAt.timeIntervalSinceReferenceDate.bitPattern
            && left.operation.utf8.elementsEqual(right.operation.utf8)
            && left.input.utf8.elementsEqual(right.input.utf8)
            && left.output.utf8.elementsEqual(right.output.utf8)
    }
}

/// This is the original store's transient input buffer. It creates no file,
/// UserDefaults entry, app-global DataStore, native revision or receipt store.
@MainActor
final class NativeAppTextStudioInstanceStorage: TextStudioStorage {
    private var state: NativeAppTextStudioDocumentState
    private var historyFailure: (any Error)?
    var acceptsMutation: @MainActor () -> Bool = { false }

    init(payload: Data) throws {
        state = try NativeAppTextStudioDocumentState(data: payload)
    }

    var draft: String { state.draft }
    var history: [NativeAppTextStudioHistoryItem] { state.historyItems }

    func encoded() throws -> Data {
        if let historyFailure { throw historyFailure }
        return try state.encoded()
    }

    func installAuthoritativePayload(_ payload: Data) throws {
        let replacement = try NativeAppTextStudioDocumentState(data: payload)
        state = replacement
        historyFailure = nil
    }

    func persistentString(forKey key: String) -> String? {
        key == "draft" ? state.draft : nil
    }

    func persistentData(forKey key: String) -> Data? {
        guard key == "history" else { return nil }
        return try? state.encodedHistory()
    }

    func setPersistentString(_ value: String, forKey key: String) {
        guard acceptsMutation() else {
            historyFailure = NativeAppTextStudioInstanceError.inputUnavailable
            return
        }
        guard key == "draft" else {
            historyFailure = NativeAppTextStudioInstanceError.unexpectedStorageKey
            return
        }
        state.draft = value
    }

    func setPersistentData(_ value: Data, forKey key: String) {
        guard acceptsMutation() else {
            historyFailure = NativeAppTextStudioInstanceError.inputUnavailable
            return
        }
        guard key == "history" else {
            historyFailure = NativeAppTextStudioInstanceError.unexpectedStorageKey
            return
        }
        do {
            try state.replaceHistory(with: value)
            historyFailure = nil
        } catch {
            // The original synchronous setter cannot claim a native write.
            // Keep the visible local edit; the real drain must report this error.
            historyFailure = error
        }
    }

    func removePersistentValue(forKey key: String) {
        guard acceptsMutation() else {
            historyFailure = NativeAppTextStudioInstanceError.inputUnavailable
            return
        }
        guard key == "history" else {
            historyFailure = NativeAppTextStudioInstanceError.unexpectedStorageKey
            return
        }
        state.clearHistory()
        historyFailure = nil
    }
}

#if canImport(SwiftUI)
/// One presentation of the original Text Studio store. The native document keeps
/// the issued access alive and remains the only CAS, commit and persistence owner.
@MainActor
final class NativeAppTextStudioInstanceSession {
    let instance: HanlinMiniAppInstanceContext
    let storage: NativeAppTextStudioInstanceStorage
    let store: NativeAppTextStudioStore
    let input: NativeAppTextStudioInputFrontier

    private(set) var snapshot: HanlinMiniAppInstanceSnapshot
    private(set) var lastNativeResult: HanlinMiniAppInstanceMutationResult?
    private(set) var lastMutation: HanlinMiniAppInstanceMutation?
    private var saving = false
    private var retired = false
    private var needsRecovery = false

    init(instance: HanlinMiniAppInstanceContext,
         snapshot: HanlinMiniAppInstanceSnapshot) throws {
        guard instance.identity.appID.rawValue == "nativeapp.textstudio",
              snapshot.identity == instance.identity else {
            throw HanlinMiniAppInstanceError.foreignInstance
        }
        try instance.requireSnapshot(snapshot)
        let storage = try NativeAppTextStudioInstanceStorage(payload: snapshot.payload)
        let store = NativeAppTextStudioStore(storage: storage)
        self.instance = instance
        self.snapshot = snapshot
        self.storage = storage
        self.store = store
        self.input = NativeAppTextStudioInputFrontier(store: store)
        store.bindInstanceAdmission { [weak self] in self?.acceptsInput ?? false }
        storage.acceptsMutation = { [weak store] in store?.allowsStoreMutation ?? false }
        let input = self.input
        store.bindInstanceInputFinisher({ [weak input] in
            guard let input else { throw NativeAppTextStudioInstanceError.inputUnavailable }
            do { try input.commitInput() }
            catch {
                input.recordFailure(error)
                throw error
            }
        }, synchronize: { [weak self] previous, replacement in
            guard let self else { throw NativeAppTextStudioInstanceError.inputUnavailable }
            do {
                try self.input.synchronizeProgrammaticText(from: previous, to: replacement)
            } catch {
                // Keep the newly selected local draft and any native receipt.
                // No later finish may read stale native text over that edit.
                self.input.recordFailure(error)
                self.needsRecovery = true
                self.store.setInstanceEditingEnabled(false)
                throw error
            }
        })
    }

    var acceptsInput: Bool {
        guard !retired, !saving, !needsRecovery else { return false }
        do {
            try instance.requireCurrent()
            return true
        } catch {
            return false
        }
    }

    var hasPendingChanges: Bool {
        if saving || needsRecovery || input.hasPendingInput { return true }
        do { return try storage.encoded() != snapshot.payload }
        catch { return true }
    }

    func commitPendingChanges() async throws {
        guard !retired else { throw HanlinMiniAppInstanceError.closed }
        guard !saving else { throw NativeAppTextStudioInstanceError.operationInProgress }
        try requireRecovered()
        try instance.requireCurrent()
        // This completes the actual entered native text editor synchronously.
        // It is never a FocusState toggle, sleep or assumed SwiftUI binding flush.
        try input.commitInput()
        let payload = try storage.encoded()
        try instance.requireCurrent()
        guard payload != snapshot.payload else { return }

        saving = true
        store.setInstanceEditingEnabled(false)
        defer {
            saving = false
            store.setInstanceEditingEnabled(!retired && !needsRecovery)
        }
        let mutation = HanlinMiniAppInstanceMutation(
            expected: snapshot,
            replacementPayload: payload,
            fallbackSummary: Self.fallbackSummary(for: store.draft),
            operationID: UUID())
        lastMutation = mutation
        let result = await instance.compareAndSwapState(mutation)

        // Capture the real returned outcome first. Native application can precede
        // task cancellation, source retirement or an inconsistent delivery.
        lastNativeResult = result
        switch result.disposition {
        case .notEntered:
            if retired || Task.isCancelled { needsRecovery = true }
            throw NativeAppTextStudioInstanceError.nativeResult(result)
        case let .returned(outcome, delivery):
            switch outcome {
            case .notApplied:
                if !isCurrent(delivery) || retired { needsRecovery = true }
                throw NativeAppTextStudioInstanceError.nativeResult(result)
            case .unresolved:
                needsRecovery = true
                throw NativeAppTextStudioInstanceError.nativeResult(result)
            case let .applied(appliedSnapshot, _, _):
                guard isCurrent(delivery), !retired,
                      appliedSnapshot.payload == mutation.replacementPayload else {
                    needsRecovery = true
                    throw NativeAppTextStudioInstanceError.nativeResult(result)
                }
                do {
                    try instance.requireSnapshot(appliedSnapshot)
                    try storage.installAuthoritativePayload(appliedSnapshot.payload)
                    snapshot = appliedSnapshot
                } catch {
                    needsRecovery = true
                    throw NativeAppTextStudioInstanceError.nativeResult(result)
                }
                // An applied/unconfirmed result completes input staging only.
                // The original native outer flush must establish disk durability.
            }
        }
    }

    func replaceSnapshot(_ replacement: HanlinMiniAppInstanceSnapshot) throws {
        guard !retired else { throw HanlinMiniAppInstanceError.closed }
        guard !saving else { throw NativeAppTextStudioInstanceError.operationInProgress }
        try requireRecovered()
        try instance.requireSnapshot(replacement)
        guard !hasPendingChanges else { throw NativeAppTextStudioInstanceError.pendingInput }
        // Validate all bytes before modifying the presentation of native state.
        let replacementState = try NativeAppTextStudioDocumentState(data: replacement.payload)
        store.setInstanceEditingEnabled(false)
        do {
            try storage.installAuthoritativePayload(replacement.payload)
            snapshot = replacement
            try input.installAuthoritativeText(replacementState.draft)
            store.installOwnerSnapshot(draft: replacementState.draft,
                                       history: replacementState.historyItems)
            try instance.requireCurrent()
            guard !retired else { throw HanlinMiniAppInstanceError.closed }
            store.setInstanceEditingEnabled(true)
        } catch {
            // The owner already selected this authoritative snapshot. A view
            // failure is not a native rollback and must not trigger another CAS.
            needsRecovery = true
            throw error
        }
    }

    func revoke() {
        guard !retired else { return }
        retired = true
        store.setInstanceEditingEnabled(false)
        instance.invalidate()
        input.revoke()
        // No save, deletion, receipt fabrication or automatic replay.
        // An already-entered native call still delivers its result above.
    }

    private static func fallbackSummary(for draft: String) -> String {
        // This display metadata follows the original native note's limits.
        // The full draft remains unchanged in replacementPayload.
        var summary = ""
        var byteCount = 0
        for character in draft.prefix(200) {
            var fragment = ""
            for scalar in character.unicodeScalars
                where !CharacterSet.controlCharacters.contains(scalar)
                    || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                fragment.unicodeScalars.append(scalar)
            }
            let bytes = fragment.utf8.count
            guard byteCount + bytes <= 4096 else { break }
            summary += fragment
            byteCount += bytes
        }
        return summary
    }

    private func requireRecovered() throws {
        guard !needsRecovery else {
            if let lastNativeResult {
                throw NativeAppTextStudioInstanceError.nativeResult(lastNativeResult)
            }
            throw NativeAppTextStudioInstanceError.recoveryRequired
        }
    }

    private func isCurrent(_ delivery: HanlinMiniAppInstanceDelivery) -> Bool {
        if case .current = delivery { return true }
        return false
    }
}
#endif
#endif
