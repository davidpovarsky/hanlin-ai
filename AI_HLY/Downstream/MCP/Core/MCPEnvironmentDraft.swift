import Foundation

public struct MCPEnvironmentDraft: Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var value: String
    public var isSecret: Bool
    public var isEnabled: Bool
    public var note: String
    public var tags: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        value: String,
        isSecret: Bool = true,
        isEnabled: Bool = true,
        note: String = "",
        tags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.value = value
        self.isSecret = isSecret
        self.isEnabled = isEnabled
        self.note = note
        self.tags = tags
    }
}
