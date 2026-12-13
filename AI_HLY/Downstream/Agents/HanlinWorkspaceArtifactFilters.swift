import Foundation

/// Ephemeral list filters over metadata already returned by the original workspace.
/// A matching row is not an access grant, and no payload is read or stored here.
struct HanlinWorkspaceArtifactFilters: Equatable, Sendable {
    /// Opaque values keep their original UTF8 identity even when display titles change.
    struct Choice: Identifiable, Hashable, Sendable {
        let value: String
        let title: String
        var id: Data { Data(value.utf8) }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.value.utf8.elementsEqual(rhs.value.utf8)
        }

        func hash(into hasher: inout Hasher) { hasher.combine(id) }
        func matches(_ candidate: String) -> Bool { value.utf8.elementsEqual(candidate.utf8) }
    }

    struct Options: Sendable {
        let sources: [Choice]
        let retentions: [Choice]
        let mimeTypes: [Choice]
        let workspaces: [Choice]

        init(sources: [Choice] = [], retentions: [Choice] = [],
             mimeTypes: [Choice] = [], workspaces: [Choice] = []) {
            self.sources = Self.uniqueSorted(sources)
            self.retentions = Self.uniqueSorted(retentions)
            self.mimeTypes = Self.uniqueSorted(mimeTypes)
            self.workspaces = Self.uniqueSorted(workspaces)
        }

        func hasUnavailableSelection(_ filters: HanlinWorkspaceArtifactFilters) -> Bool {
            [(filters.source, sources), (filters.retention, retentions),
             (filters.mimeType, mimeTypes), (filters.workspace, workspaces)].contains { selected, options in
                selected.map { !options.contains($0) } ?? false
            }
        }

        private static func uniqueSorted(_ choices: [Choice]) -> [Choice] {
            var seen = Set<Data>()
            return choices.filter { seen.insert($0.id).inserted }.sorted {
                let order = $0.title.localizedStandardCompare($1.title)
                return order == .orderedSame ? $0.id.lexicographicallyPrecedes($1.id) : order == .orderedAscending
            }
        }
    }

    var source: Choice?
    var retention: Choice?
    var mimeType: Choice?
    var workspace: Choice?

    var selectedChoices: [Choice] { [source, retention, mimeType, workspace].compactMap { $0 } }
    var isActive: Bool { !selectedChoices.isEmpty }

    /// Call with the group's original displayed version. Keep its entire original
    /// version group when this returns true; filtering never promotes an old version.
    func includes(sourceKind: String, retentionKind: String, mimeType: String, workspaceID: String) -> Bool {
        (source?.matches(sourceKind) ?? true)
            && (retention?.matches(retentionKind) ?? true)
            && (self.mimeType?.matches(mimeType) ?? true)
            && (workspace?.matches(workspaceID) ?? true)
    }
}
