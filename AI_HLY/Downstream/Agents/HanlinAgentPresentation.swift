import Foundation
import SwiftData
import HanlinHostContracts
import HanlinPresentationKit
import HanlinRichUI

@MainActor
enum HanlinAgentPresentation {
    /// Called only by the canonical creator before inserting a new conversation.
    /// Neither an explicit assignment nor a historical message is reinterpreted.
    static func applyToNewConversation(_ record: ChatRecords, profile: HanlinAgentProfile?,
                                       context: ModelContext) throws {
        guard record.modelContext == nil, record.presentationAssignmentData == nil,
              record.messages?.isEmpty ?? true,
              let conversationID = record.id, let profile,
              let profileID = profile.presentationProfileID,
              let version = profile.presentationProfileVersion else { return }
        let host = try OpenUICatalogs.host(
            appID: HanlinApplicationContextRegistry.configuration(for: context.container).appIdentifier,
            capabilities: ["original-host-actions"], motion: true, motionV2: true)
        let assignment = ConversationPresentationAssignment(conversationID: conversationID,
            profile: .init(profileID, version: version))
        _ = try ProfileResolver.resolve(host: host, conversationID: conversationID, assignment: assignment)
        record.presentationAssignmentData = try JSONEncoder().encode(assignment)
    }
}
