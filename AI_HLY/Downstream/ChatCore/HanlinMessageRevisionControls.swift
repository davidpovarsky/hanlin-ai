import Foundation

@MainActor
struct HanlinMessageRevisionControls: Identifiable {
    let id: UUID
    let text: String
    let index: Int
    let count: Int
    let submit: (String) -> Void
    let select: (Int) -> Void

    static func make(for source: ChatMessages, record: ChatRecords, enabled: Bool,
                     submit: @escaping (HanlinMessageRevisionEdit) -> Void,
                     select: @escaping (HanlinMessageRevisionTarget) -> Void) -> Self? {
        guard enabled, let stamp = HanlinMessageRevisionStamp(source, record) else { return nil }
        let graph = stamp.graph.flatMap { try? PropertyListDecoder().decode(HanlinMessageRevisionGraph.self, from: $0) }
        guard stamp.graph == nil || graph?.conversationID == stamp.id else { return nil }
        let choices = graph?.choices(for: source.id) ?? []
        let index = graph.flatMap { choices.firstIndex(of: $0.active) } ?? 0
        return Self(id: source.id, text: source.text ?? "", index: index, count: choices.count,
                    submit: { text in
                        submit(HanlinMessageRevisionEdit(source: source, text: text, stamp: stamp))
                    }, select: { next in
                        guard choices.indices.contains(next), next != index else { return }
                        select(HanlinMessageRevisionTarget(source: source, node: choices[next], stamp: stamp))
                    })
    }
}
