import Foundation
import HanlinPresentationKit

/// Presentation support is separate from profile registration and Host authority.
/// An unsupported ID never becomes a different registered style.
public enum HanlinPresentationProfileStyleIssue: Equatable, Hashable, Sendable {
    case profileUnavailable(PresentationReference?)
    case unsupportedTheme(String)
    case unsupportedMotionPreset(String)
}

public struct HanlinPresentationProfileStyleResolution: Equatable, Sendable {
    public let profileReference: PresentationReference?
    public let motionPreset: ChatMotionPreset?
    public let issues: [HanlinPresentationProfileStyleIssue]

    public init(profile: PresentationProfile?) {
        guard let profile else {
            profileReference = nil
            motionPreset = nil
            issues = []
            return
        }
        profileReference = profile.reference
        var unavailable: [HanlinPresentationProfileStyleIssue] = []
        if profile.themeID != "system" { unavailable.append(.unsupportedTheme(profile.themeID)) }
        // Legacy/corrupt saved preferences have their own migration. Metadata
        // must match one of the implemented, versioned IDs exactly.
        let preset = ChatMotionPreset(rawValue: profile.motionPresetID)
        if preset == nil { unavailable.append(.unsupportedMotionPreset(profile.motionPresetID)) }
        issues = unavailable
        motionPreset = unavailable.isEmpty ? preset : nil
    }
}

#if canImport(SwiftUI)
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

private struct HanlinPresentationProfileStyleModifier: ViewModifier {
    let profile: PresentationProfile?

    func body(content: Content) -> some View {
        // system inherits the Host's appearance; do not set .original here.
        // The fallback also never writes the explicit Host override key.
        content.hanlinProfileMotionPreferences(
            HanlinPresentationProfileStyleResolution(profile: profile).motionPreset)
    }
}

public extension View {
    /// Applies only supported profile style metadata as a fallback below an
    /// explicit Host preset or actually saved preference. Nil is absence.
    /// The same modifier identity is retained as a conversation/profile changes.
    func hanlinPresentationProfileStyle(_ profile: PresentationProfile?) -> some View {
        modifier(HanlinPresentationProfileStyleModifier(profile: profile))
    }
}

/// A non-mutating notice shared by the original app and SDK consumers. Hosts
/// provide profileUnavailable only after their original resolver rejects it.
public struct HanlinPresentationProfileStyleNotice: View {
    private let issues: [HanlinPresentationProfileStyleIssue]

    public init(issues: [HanlinPresentationProfileStyleIssue]) {
        self.issues = issues
    }

    public var body: some View {
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(issues.enumerated()), id: \.offset) { item in
                    Label(message(for: item.element), systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.caption)
            .hanlinSecondaryForeground()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hanlin-presentation-style-unavailable")
        }
    }

    private func message(for issue: HanlinPresentationProfileStyleIssue) -> String {
        switch issue {
        case .profileUnavailable(let reference):
            String(localized: "The selected presentation is unavailable.",
                   table: "PresentationProfileStyle", bundle: HanlinLocalization.bundle)
                + (reference.map { " " + $0.key } ?? "")
        case .unsupportedTheme(let identifier):
            String(localized: "The selected theme is unavailable.",
                   table: "PresentationProfileStyle", bundle: HanlinLocalization.bundle)
                + " " + identifier
        case .unsupportedMotionPreset(let identifier):
            String(localized: "The selected animation preset is unavailable.",
                   table: "PresentationProfileStyle", bundle: HanlinLocalization.bundle)
                + " " + identifier
        }
    }
}
#endif
