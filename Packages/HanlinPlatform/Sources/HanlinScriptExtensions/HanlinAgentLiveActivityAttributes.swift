import Foundation

/// Inline, data-only APNs contract for agent-created activities. Unlike installed
/// MiniApp snapshots, this content needs no local artifact or script execution.
public struct HanlinAgentLiveActivityAttributes: Codable, Hashable, Sendable {
    public enum ContractError: Error { case invalidAttributes, invalidContent }
    public enum Layout: String, Codable, Hashable, Sendable { case status, progress, countdown, metrics }
    public enum Symbol: String, Codable, Hashable, Sendable {
        case sparkles, clock, timer, checkmark = "checkmark.circle", list = "list.bullet"
        case hammer, shippingbox, bus, book, calendar, chart = "chart.bar", hourglass
    }
    public struct Metric: Codable, Hashable, Sendable {
        public let label: String
        public let value: String
        public init(label: String, value: String) { self.label = label; self.value = value }
    }
    public struct ContentState: Codable, Hashable, Sendable {
        public let revision: UInt64
        public let title: String
        public let layout: Layout
        public let subtitle: String?
        public let symbol: Symbol?
        public let progressPermille: Int?
        public let timerEndsAt: Int64?
        public let metrics: [Metric]?

        public init(revision: UInt64, title: String, layout: Layout, subtitle: String? = nil,
                    symbol: Symbol? = nil, progressPermille: Int? = nil,
                    timerEndsAt: Int64? = nil, metrics: [Metric]? = nil) throws {
            self.revision = revision; self.title = title; self.layout = layout
            self.subtitle = subtitle; self.symbol = symbol; self.progressPermille = progressPermille
            self.timerEndsAt = timerEndsAt; self.metrics = metrics
            try validate()
        }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            try self.init(revision: c.decode(UInt64.self, forKey: .revision),
                title: c.decode(String.self, forKey: .title), layout: c.decode(Layout.self, forKey: .layout),
                subtitle: c.decodeIfPresent(String.self, forKey: .subtitle),
                symbol: c.decodeIfPresent(Symbol.self, forKey: .symbol),
                progressPermille: c.decodeIfPresent(Int.self, forKey: .progressPermille),
                timerEndsAt: c.decodeIfPresent(Int64.self, forKey: .timerEndsAt),
                metrics: c.decodeIfPresent([Metric].self, forKey: .metrics))
        }
        public func validate() throws {
            guard (1...9_007_199_254_740_991).contains(revision), Self.validText(title, 256),
                  subtitle.map({ Self.validText($0, 384) }) ?? true,
                  progressPermille.map({ (0...1000).contains($0) }) ?? true,
                  timerEndsAt.map({ (0...9_007_199_254_740_991).contains($0) }) ?? true,
                  metrics.map({ (1...3).contains($0.count) && $0.allSatisfy {
                      Self.validText($0.label, 96) && Self.validText($0.value, 96)
                  } }) ?? true,
                  layout != .progress || progressPermille != nil,
                  layout != .countdown || timerEndsAt != nil,
                  layout != .metrics || metrics != nil else { throw ContractError.invalidContent }
        }
        private static func validText(_ text: String, _ limit: Int) -> Bool {
            !text.isEmpty && text.utf8.count <= limit && !text.unicodeScalars.contains {
                $0.value < 32 || (127...159).contains($0.value)
            }
        }
    }
    public let activityKey: String
    public let schemaVersion: Int
    public init(activityKey: String, schemaVersion: Int = 1) throws {
        guard schemaVersion == 1, let id = UUID(uuidString: activityKey),
              id.uuidString.lowercased() == activityKey else { throw ContractError.invalidAttributes }
        self.activityKey = activityKey; self.schemaVersion = schemaVersion
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(activityKey: c.decode(String.self, forKey: .activityKey),
                      schemaVersion: c.decode(Int.self, forKey: .schemaVersion))
    }
}

#if os(iOS) && canImport(ActivityKit)
import ActivityKit
extension HanlinAgentLiveActivityAttributes: ActivityAttributes {}
#endif
