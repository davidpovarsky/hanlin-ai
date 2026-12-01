import Foundation
import Testing
@testable import HanlinPlatformContracts

struct HanlinAgentWorkspaceIdentityTests {
    let conversation = UUID()
    let profile = UUID()

    func owner(app: String = "host", account: String = "account", workspace: String = "workspace",
               space: String = "space", conversationID: UUID? = nil,
               profileID: UUID? = nil, temporary: Bool = false) -> HanlinAgentWorkspaceIdentity {
        .init(app: app, account: account, workspace: workspace, space: space,
              conversationID: conversationID ?? conversation, profileID: profileID, isTemporary: temporary)
    }

    @Test func everyOriginalNamespaceComponentParticipates() {
        let original = owner(profileID: profile)
        for changed in [owner(app: "other", profileID: profile),
                        owner(account: "other", profileID: profile),
                        owner(workspace: "other", profileID: profile),
                        owner(space: "other", profileID: profile),
                        owner(profileID: UUID())] {
            #expect(!original.isSameWorkspace(as: changed))
            #expect(original.storageIdentifier != changed.storageIdentifier)
        }
    }

    @Test func fullNamespaceNamedAgentRetainsOwnerButPlainAndTemporaryStayInConversation() {
        let named = owner(profileID: profile)
        let sameNamespace = owner(conversationID: UUID(), profileID: profile)
        #expect(named.isSameWorkspace(as: sameNamespace))
        #expect(named.storageIdentifier == sameNamespace.storageIdentifier)
        #expect(named != sameNamespace) // provenance still includes the original conversation
        #expect(!owner().isSameWorkspace(as: owner(conversationID: UUID())))
        #expect(!owner(profileID: profile, temporary: true).isSameWorkspace(
            as: owner(conversationID: UUID(), profileID: profile, temporary: true)))
    }

    @Test func opaqueBytesAndLengthFramingCannotCollapseOwners() {
        let composed = owner(account: "\u{00e9}")
        let decomposed = owner(account: "e\u{0301}")
        #expect(composed != decomposed)
        #expect(composed.storageIdentifier != decomposed.storageIdentifier)
        #expect(owner(app: "a", account: "b\u{0}c").storageIdentifier
            != owner(app: "a\u{0}b", account: "c").storageIdentifier)
        #expect(owner(profileID: nil).storageIdentifier != owner(profileID: profile).storageIdentifier)
    }

    @Test func identityRoundTripsWithoutGrantingOrNormalizingAuthority() throws {
        let original = owner(account: "e\u{0301}", profileID: profile, temporary: true)
        let data = try JSONEncoder().encode(original)
        let restored = try JSONDecoder().decode(HanlinAgentWorkspaceIdentity.self, from: data)
        #expect(restored == original)
        #expect(restored.storageIdentifier == original.storageIdentifier)
        #expect(restored.storageIdentifier.range(of: "^workspace-[a-f0-9]{64}$", options: .regularExpression) != nil)
    }
}
