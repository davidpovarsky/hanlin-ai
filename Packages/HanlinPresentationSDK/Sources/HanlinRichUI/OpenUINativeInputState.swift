import HanlinPresentationKit

/// Ordering for one original OpenUI native block. Pending values make SwiftUI's
/// bindings synchronous while the original interpreter evaluates asynchronously.
/// This is transport state only; the host still persists interpreter snapshots.
struct OpenUINativeInputState {
    private struct Pending {
        let sequence: Int
        let value: PresentationValue
    }
    private(set) var generation = 0
    private(set) var latestEditSequence = 0
    private(set) var acknowledgedEditSequence = 0
    private var lastStateEvent = 0
    private var lastTreeEvent = 0
    private var pending: [String: Pending] = [:]

    mutating func beginGeneration() {
        generation += 1
        latestEditSequence = 0
        acknowledgedEditSequence = 0
        lastStateEvent = 0
        lastTreeEvent = 0
        pending.removeAll()
    }

    mutating func write(_ value: PresentationValue, for field: String) -> Int {
        latestEditSequence += 1
        pending[field] = Pending(sequence: latestEditSequence, value: value)
        return latestEditSequence
    }

    func value(for field: String, fallback: PresentationValue?) -> PresentationValue? {
        pending[field]?.value ?? fallback
    }

    mutating func acceptState(generation: Int, editSequence: Int, eventSequence: Int) -> Bool {
        guard generation == self.generation, editSequence >= acknowledgedEditSequence,
              editSequence <= latestEditSequence, eventSequence > lastStateEvent else { return false }
        lastStateEvent = eventSequence
        acknowledgedEditSequence = editSequence
        return true
    }

    mutating func acceptTree(generation: Int, editSequence: Int, eventSequence: Int) -> Bool {
        guard generation == self.generation, editSequence == latestEditSequence,
              eventSequence > lastTreeEvent else { return false }
        lastTreeEvent = eventSequence
        pending = pending.filter { $0.value.sequence > editSequence }
        return true
    }
}
