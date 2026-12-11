import Foundation

/// Source inventory, not a declaration that all MotionLab samples are model-callable.
public struct HanlinMotionSourceInventory: Decodable, Sendable {
    public let entries: [Entry]
    public struct Entry: Decodable, Sendable, Identifiable {
        public let id: String
        public let title: String
        public let english: String
        public let library: String
        public let group: String
        public let description: String
        public let openUIStatus: String
        public let openUITypes: [String]?
        public let openUIV2Types: [String]?
        public let openUIV2Variant: String?
        public let openUIV3Types: [String]?
        public var wiredTypes: [String] { (openUITypes ?? []) + (openUIV2Types ?? []) + (openUIV3Types ?? []) }
        public let sourceLinks: [SourceLink]
        public struct SourceLink: Decodable, Sendable {
            public let label: String
            public let url: String
        }
    }

    public static func load() throws -> Self {
        guard let directory = OpenUICatalogs.resourceDirectory else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(Self.self,
            from: Data(contentsOf: directory.appending(path: "motion-source-inventory.json")))
    }
}
