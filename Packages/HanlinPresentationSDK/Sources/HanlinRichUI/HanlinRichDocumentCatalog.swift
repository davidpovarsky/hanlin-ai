import Foundation
import HanlinPresentationKit

public extension OpenUICatalogs {
    /// Creates an ordinary original-catalog snapshot scoped to one durable item.
    /// The host supplies real IDs, persistence and the live action allowlist.
    static func richDocument(appID: String, containerID: UUID, documentID: UUID,
                             source: String = "", plainText: String = "",
                             capabilities: Set<String> = []) throws -> HanlinRichDocument {
        let descriptor = try host(appID: appID, capabilities: capabilities)
        let profile = try ProfileResolver.resolve(host: descriptor, conversationID: containerID)
        let identity = PresentationMessageIdentity(appID: appID, conversationID: containerID, messageID: documentID)
        let document = HanlinRichDocument(source: source,
            snapshot: .init(identity: identity, profile: profile), plainText: plainText)
        _ = try document.encodedJSON()
        return document
    }
}
