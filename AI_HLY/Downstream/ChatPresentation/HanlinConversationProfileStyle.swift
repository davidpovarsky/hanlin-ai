import Foundation
import HanlinChatUI
import HanlinPresentationKit
import HanlinRichUI

/// Selects presentation metadata from the existing owners. It does not create a
/// profile, change an assignment, or reinterpret a historical message snapshot.
@MainActor
struct HanlinConversationProfileStyle {
    let profile: PresentationProfile?
    let shell: ShellDescriptor
    let issues: [HanlinPresentationProfileStyleIssue]

    private init(profile: PresentationProfile?, shell: ShellDescriptor,
                 issues: [HanlinPresentationProfileStyleIssue]? = nil) {
        self.profile = profile
        self.shell = shell
        self.issues = issues ?? HanlinPresentationProfileStyleResolution(profile: profile).issues
    }

    static func current(conversation: ChatRecords, conversationID: UUID,
                        presentation: HanlinAppRichPresentation) -> Self {
        do {
            let resolved = try presentation.profile(for: conversation, conversationID: conversationID)
            return Self(profile: resolved.profile, shell: resolved.shell)
        } catch {
            let reference = conversation.presentationAssignmentData.flatMap {
                try? JSONDecoder().decode(ConversationPresentationAssignment.self, from: $0)
            }?.profile
            // Retain the original readable layout/recovery controls, while
            // explicitly reporting that the selected presentation was not applied.
            return Self(profile: nil, shell: .init(id: "hanlin.standard", title: "Hanlin"),
                        issues: [.profileUnavailable(reference)])
        }
    }

    static func row(_ row: ChatMessages, context: HanlinRichMessageContext?,
                    current: Self) -> Self {
        guard row.role == "assistant" else {
            // Current unavailable status is already shown by the workspace.
            return Self(profile: current.profile, shell: current.shell, issues: [])
        }
        guard let context else {
            return Self(profile: nil, shell: current.shell,
                        issues: [.profileUnavailable(nil)])
        }
        // MessageOpenUIStateStore holds the original restored snapshot profile.
        // Reuse the exact context passed to rich rendering; do not repin history.
        return Self(profile: context.state.profile.profile, shell: context.state.profile.shell)
    }
}
