import HanlinLocalization
import HanlinPresentationKit
import HanlinPlatformContracts
import SwiftUI

/// The existing agent editor retains ownership of its pinned profile binding.
@MainActor
struct HanlinAgentPresentationSection: View {
    let presentation: HostPresentationDescriptor?
    @Binding private var profileReference: String

    init(presentation: HostPresentationDescriptor?, profileReference: Binding<String>) {
        self.presentation = presentation
        _profileReference = profileReference
    }

    private var selectedReference: PresentationReference? {
        guard let presentation else { return nil }
        if profileReference.isEmpty { return presentation.defaultProfile }
        return presentation.availableProfiles.first {
            $0.reference.key == profileReference
        }?.reference
    }

    private var selectedProfile: PresentationProfile? {
        guard let selectedReference else { return nil }
        return presentation?.availableProfiles.first { $0.reference == selectedReference }
    }

    private var isUnavailableSelection: Bool {
        !profileReference.isEmpty && presentation?.availableProfiles.contains(where: {
            $0.reference.key == profileReference
        }) != true
    }

    var body: some View {
        Section {
            Picker(HanlinAgentPresentationText.string("Chat presentation"), selection: $profileReference) {
                Text(HanlinAgentPresentationText.string("Host default")).tag("")
                if let presentation {
                    ForEach(presentation.availableProfiles, id: \.reference.key) { profile in
                        Text(presentation.shells.first { $0.id == profile.shellID }?.title ?? profile.id)
                            .tag(profile.reference.key)
                    }
                }
                if isUnavailableSelection {
                    Text(HanlinAgentPresentationText.string("Unavailable on this device")
                        + " · " + profileReference)
                        .tag(profileReference)
                }
            }
            .accessibilityIdentifier("hanlin-agent-presentation-picker")

            if let selectedProfile {
                ForEach(selectedProfile.catalogIDs) { catalog in
                    LabeledContent(HanlinAgentPresentationText.string("Component library"), value: catalog.key)
                }
            }

            if let presentation, let selectedReference {
                NavigationLink {
                    HanlinAgentPresentationPreview(presentation: presentation, reference: selectedReference)
                } label: {
                    Label(HanlinAgentPresentationText.string("Preview chat"), systemImage: "bubble.left.and.bubble.right")
                }
                .accessibilityIdentifier("hanlin-agent-presentation-preview")
            } else {
                Text(HanlinAgentPresentationText.string("Preview unavailable"))
                    .font(.footnote)
                    .hanlinSecondaryForeground()
                    .accessibilityIdentifier("hanlin-agent-presentation-preview-unavailable")
            }
        } header: {
            Text(HanlinAgentPresentationText.string("Chat appearance")).hanlinHostSecondaryText()
        } footer: {
            Text(HanlinAgentPresentationText.string("The selected presentation is pinned for new conversations. Existing messages keep their original presentation.")).hanlinHostSecondaryText()
        }
    }
}

enum HanlinAgentPresentationText {
    static func string(_ value: String.LocalizationValue) -> String {
        String(localized: value, table: "AgentPresentation", bundle: HanlinLocalization.bundle)
    }
}
