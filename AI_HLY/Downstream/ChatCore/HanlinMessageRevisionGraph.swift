import Foundation

/// Message identities only. The active relationship remains the sole transcript
/// read by the model, search and fork. Archived suffixes are never concatenated.
struct HanlinMessageRevisionGraph: Codable, Equatable {
    enum Failure: Error { case stale, corrupt }
    struct Node: Codable, Equatable {
        let id: UUID
        let parent: UUID?
        let replaces: UUID?
        var path: [UUID]
    }

    private let version: Int
    let conversationID: UUID
    private(set) var nodes: [Node]
    private(set) var active: UUID
    private(set) var generation: UUID

    init(conversationID: UUID, path: [UUID]) throws {
        guard Set(path).count == path.count else { throw Failure.corrupt }
        let root = UUID()
        version = 1
        self.conversationID = conversationID
        active = root
        generation = UUID()
        nodes = [Node(id: root, parent: nil, replaces: nil, path: path)]
    }

    var current: [UUID] { nodes.first { $0.id == active }?.path ?? [] }

    /// Normal turns extend only the active path. A stale editor may not
    /// silently replace a later turn, even when another window changed it.
    mutating func synchronize(conversation: UUID, visible: [UUID], archived: Set<UUID>) throws {
        guard version == 1, conversation == conversationID,
              let index = nodes.firstIndex(where: { $0.id == active }),
              visible.starts(with: nodes[index].path),
              Set(visible).count == visible.count, archived.isDisjoint(with: visible)
        else { throw Failure.stale }
        var seen = Set<UUID>()
        var known = Set<UUID>()
        var parentByNode: [UUID: [UUID]] = [:]
        for node in nodes {
            guard seen.insert(node.id).inserted, Set(node.path).count == node.path.count
            else { throw Failure.corrupt }
            if let parent = node.parent, let source = node.replaces {
                guard let origin = parentByNode[parent], let offset = origin.firstIndex(of: source),
                      node.path.count > offset, node.path.starts(with: origin.prefix(offset)),
                      node.path[offset] != source else { throw Failure.corrupt }
            } else if node.id != nodes.first?.id || node.parent != nil || node.replaces != nil {
                throw Failure.corrupt
            }
            known.formUnion(node.path)
            parentByNode[node.id] = node.path
        }
        guard known.subtracting(nodes[index].path) == archived else { throw Failure.corrupt }
        nodes[index].path = visible
    }

    mutating func edit(source: UUID, user: UUID, assistant: UUID, expected: UUID) throws {
        guard expected == generation, let offset = current.firstIndex(of: source),
              user != assistant, !nodes.contains(where: { $0.path.contains(user) || $0.path.contains(assistant) })
        else { throw Failure.stale }
        let next = Node(id: UUID(), parent: active, replaces: source,
                        path: Array(current.prefix(offset)) + [user, assistant])
        nodes.append(next)
        active = next.id
        generation = UUID()
    }

    /// Each alternative is represented by the most recently created leaf
    /// that retains its user message. An unrelated earlier edit is excluded.
    func choices(for source: UUID) -> [UUID] {
        guard let offset = current.firstIndex(of: source) else { return [] }
        let prefix = current.prefix(offset)
        var alternatives: [UUID] = []
        var latest: [UUID: UUID] = [:]
        for node in nodes where node.path.count > offset && node.path.starts(with: prefix) {
            let user = node.path[offset]
            if latest[user] == nil { alternatives.append(user) }
            latest[user] = node.id
        }
        latest[source] = active
        return alternatives.compactMap { latest[$0] }
    }

    mutating func select(_ target: UUID, for source: UUID, expected: UUID) throws {
        guard expected == generation, active != target, choices(for: source).contains(target)
        else { throw Failure.stale }
        active = target
        generation = UUID()
    }
}
