import Foundation

/// Editable rows preserve argument boundaries; their IDs only keep native controls stable.
struct SkillInvocationArguments: Equatable, Sendable {
    struct Item: Identifiable, Equatable, Sendable {
        let id: UUID
        var value: String

        init(id: UUID = UUID(), value: String = "") {
            self.id = id
            self.value = value
        }
    }

    var items: [Item] = []

    var values: [String] { items.map(\.value) }

    mutating func append() {
        items.append(Item())
    }

    mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    mutating func move(id: UUID, by offset: Int) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let (destination, overflow) = index.addingReportingOverflow(offset)
        guard !overflow, items.indices.contains(destination) else { return }
        items.insert(items.remove(at: index), at: destination)
    }
}

/// Presentation identity, not a readiness decision. Runtime05 remains the authority.
/// An edited value or source revision immediately stops matching the published plan.
struct SkillInvocationSelection: Hashable, Sendable {
    let skillID: String
    let path: String
    let engine: String
    let arguments: [String]
    let storeRevision: UInt64

    // Swift String equality normalizes Unicode. Invocation fingerprints preserve
    // UTF-8 bytes, so a normalization-only edit must also invalidate this selection.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.storeRevision == rhs.storeRevision
            && Data(lhs.skillID.utf8) == Data(rhs.skillID.utf8)
            && Data(lhs.path.utf8) == Data(rhs.path.utf8)
            && Data(lhs.engine.utf8) == Data(rhs.engine.utf8)
            && lhs.arguments.map { Data($0.utf8) } == rhs.arguments.map { Data($0.utf8) }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(storeRevision)
        hasher.combine(Data(skillID.utf8))
        hasher.combine(Data(path.utf8))
        hasher.combine(Data(engine.utf8))
        hasher.combine(arguments.map { Data($0.utf8) })
    }

    func argumentsJSON() throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [
            "skill_id": skillID,
            "relative_path": path,
            "engine": engine,
            "arguments": arguments
        ])
        return String(decoding: data, as: UTF8.self)
    }

    var argumentReview: String {
        "[" + arguments.map { String(reflecting: $0) }.joined(separator: ", ") + "]"
    }

    func matchesPublishedPlan(_ published: Self?, isExecutable: Bool) -> Bool {
        isExecutable && published == self
    }
}
