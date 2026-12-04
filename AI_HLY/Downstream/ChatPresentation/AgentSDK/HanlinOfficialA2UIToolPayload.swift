#if HANLIN_A2UI_POC
import Foundation
import HanlinA2UI
import HanlinPlatformContracts

extension HanlinEmbeddedResultPayload {
    /// Explicit transport of original official envelopes through the existing result payload.
    /// Bytes stay bytes; arbitrary tool text/JSON is never inferred to be a renderer.
    static func officialA2UI(messages: [Data], title: String? = nil) throws -> Self {
        try officialA2UI(messages: messages, title: title, catalogs: .standard)
    }

    static func officialA2UI(messages: [Data], title: String? = nil,
                            catalogs: HanlinA2UICatalogConfiguration) throws -> Self {
        guard !messages.isEmpty, messages.count <= 64 else { throw HanlinA2UIIngress.Rejection(.sessionBudget) }
        for message in messages { _ = try HanlinA2UIIngress.inspect(message, catalogs: catalogs) }
        return .init(payload: .array(messages.map { .data($0) }), title: title,
            metadata: ["a2uiProtocolVersion": "1.0"])
    }

    /// The original reserved protocol tag identifies the intended renderer, even
    /// when its version or payload is rejected. It grants no admission and must
    /// never send malformed official envelopes into another runtime's fallback.
    var isOfficialA2UIResult: Bool { metadata?["a2uiProtocolVersion"] != nil }

    var officialA2UIMessages: [Data]? { officialA2UIMessages(catalogs: .standard) }

    func officialA2UIMessages(catalogs: HanlinA2UICatalogConfiguration) -> [Data]? {
        guard metadata?["a2uiProtocolVersion"] == "1.0", let payload, case .array(let values) = payload,
              !values.isEmpty, values.count <= 64 else { return nil }
        var messages: [Data] = []
        for value in values {
            guard case .data(let bytes) = value,
                  (try? HanlinA2UIIngress.inspect(bytes, catalogs: catalogs)) != nil else { return nil }
            messages.append(bytes)
        }
        return messages
    }
}
#endif
