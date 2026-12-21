import Foundation
import Testing
@testable import HanlinPresentationKit

struct HostSurfaceDescriptorTests {
    private let light = HostSurfaceColor(red: 244, green: 241, blue: 230)
    private let dark = HostSurfaceColor(red: 24, green: 23, blue: 20)
    private let contrast = HostSurfaceColor(red: 0, green: 0, blue: 0)

    @Test func absentSurfacePreservesOriginalValues() {
        let value = HostSurfaceResolution(nil)
        #expect(value.descriptor == nil)
        #expect(value.palette == .init())
        #expect(value.typography == .init())
    }

    @Test func explicitLightDarkAndContrastPalettesResolveIndependently() {
        let palettes = HostSurfacePalettes(light: .init(background: light), dark: .init(background: dark),
                                          increasedContrastDark: .init(background: contrast))
        let host = HostSurfaceDescriptor(title: "Notebook", palettes: palettes)
        #expect(HostSurfaceResolution(host).palette.background == light)
        #expect(HostSurfaceResolution(host, colorScheme: .dark).palette.background == dark)
        #expect(HostSurfaceResolution(host, colorScheme: .dark, increasedContrast: true).palette.background == contrast)
        #expect(HostSurfaceResolution(host, increasedContrast: true).palette.background == light)
    }

    @Test func lightOnlyBrandingNeverLeaksIntoDarkMode() {
        let host = HostSurfaceDescriptor(title: "Notebook", palettes: .init(light: .init(background: light)))
        #expect(HostSurfaceResolution(host, colorScheme: .dark).palette == .init())
    }

    @Test(arguments: [0, 2, Int.max])
    func unknownSurfaceVersionsRetainOriginal(_ version: Int) {
        let host = HostSurfaceDescriptor(schemaVersion: version, title: "Unknown",
                                         palettes: .init(light: .init(background: light)))
        #expect(HostSurfaceResolution(host).descriptor == nil)
        #expect(HostSurfaceResolution(host).palette == .init())
    }

    @Test(arguments: [-1.0, Double.infinity, Double.nan, 129.0])
    func malformedSpacingCannotReachLayout(_ value: Double) {
        let host = HostSurfaceDescriptor(title: "Invalid", contentInsets: .init(top: 0, leading: value, bottom: 0, trailing: 0))
        #expect(!host.isSupported)
        #expect(HostSurfaceResolution(host).descriptor == nil)
    }

    @Test func directionalInsetsAndAllTypographyRolesRoundTrip() throws {
        let typography = HostTypography(body: .init(.body, design: .serif), headline: .init(.headline, weight: .bold),
            source: .init(.footnote), code: .init(.body, design: .monospaced),
            metadata: .init(.caption), composer: .init(.body, design: .rounded))
        let original = HostSurfaceDescriptor(title: "אוצריא", systemImageName: "books.vertical",
            palettes: .init(light: .init(background: light), dark: .init(background: dark)),
            typography: typography, contentInsets: .init(top: 8, leading: 24, bottom: 16, trailing: 12), material: .regular)
        let restored = try JSONDecoder().decode(HostSurfaceDescriptor.self, from: JSONEncoder().encode(original))
        #expect(restored == original)
        #expect(restored.isSupported)
        #expect(restored.contentInsets?.leading == 24 && restored.contentInsets?.trailing == 12)
        #expect(HostTypographyRole.allCases.allSatisfy { restored.typography[$0] != nil })
    }

    @Test(arguments: ["https://example.org/font", "/tmp/font.ttf", "C:\\Fonts\\font.ttf", ""])
    func fontNamesCannotBecomeDownloadOrFileInstructions(_ name: String) {
        let font = HostInstalledFont(postScriptName: name, basePointSize: 17)
        let host = HostSurfaceDescriptor(title: "Invalid", typography: .init(body: .init(.body, installedFont: font)))
        #expect(!font.isValid && !host.isSupported)
    }

    @Test func colorCodecRejectsOutOfRangeComponents() {
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HostSurfaceColor.self, from: Data(#"{"red":256,"green":0,"blue":0,"alpha":255}"#.utf8))
        }
    }

    @Test func oldHostDescriptorDecodesWithAbsentOptionalFields() throws {
        let original = host()
        let bytes = try JSONEncoder().encode(original)
        let json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        #expect(json["surface"] == nil && json["contentProfiles"] == nil)
        let restored = try JSONDecoder().decode(HostPresentationDescriptor.self, from: bytes)
        #expect(restored == original)
        #expect(restored.surface == nil && restored.contentProfiles == nil)
        let result = try ProfileResolver.resolve(host: restored, conversationID: UUID())
        #expect(result.profile.reference == original.defaultProfile)
    }

    @Test func originalHostInitializerReferencesKeepExactSourceSignature() {
        typealias OriginalInitializer = (String, PresentationReference, [PresentationProfile],
            [ComponentCatalogDescriptor], [ShellDescriptor], Set<String>, Set<OpenUIRenderTarget>) -> HostPresentationDescriptor
        let named: OriginalInitializer = HostPresentationDescriptor.init(appID:defaultProfile:availableProfiles:
            catalogProviders:shells:hostCapabilities:renderTargets:)
        let inferred: OriginalInitializer = HostPresentationDescriptor.init
        let original = host()
        for make in [named, inferred] {
            let value = make(original.appID, original.defaultProfile, original.availableProfiles,
                original.catalogProviders, original.shells, original.hostCapabilities, original.renderTargets)
            #expect(value == original)
            #expect(value.surface == nil && value.contentProfiles == nil)
        }
    }

    @Test func contentDefaultPrecedencePreservesExplicitConversationProfile() throws {
        let host = host(bindings: [.init(.torah, profile: .init("torah"))])
        let id = UUID()
        let defaultValue = try ProfileResolver.resolve(host: host, conversationID: id)
        let torahValue = try ProfileResolver.resolve(host: host, conversationID: id, contentKind: .torah)
        let explicitValue = try ProfileResolver.resolve(host: host, conversationID: id,
            assignment: .init(conversationID: id, profile: .init("standard")), contentKind: .torah)
        #expect(defaultValue.profile.id == "standard")
        #expect(torahValue.profile.id == "torah")
        #expect(explicitValue.profile.id == "standard")
    }

    @Test func unknownContentBindingStillPassesOriginalProfileAdmission() throws {
        let host = host(bindings: [.init(.torah, profile: .init("unregistered"))])
        #expect(throws: PresentationResolutionError.profileUnavailable) {
            try ProfileResolver.resolve(host: host, conversationID: UUID(), contentKind: .torah)
        }
        let fallback = try ProfileResolver.resolve(host: host, conversationID: UUID(), contentKind: .research)
        #expect(fallback.profile.id == "standard")
    }

    @Test func conflictingContentDefaultsFailWithoutRewritingExplicitAssignment() throws {
        let host = host(bindings: [.init(.torah, profile: .init("torah")), .init(.torah, profile: .init("standard"))])
        let id = UUID()
        #expect(throws: PresentationResolutionError.duplicateRegistration("content:torah")) {
            try ProfileResolver.resolve(host: host, conversationID: id, contentKind: .torah)
        }
        let explicitValue = try ProfileResolver.resolve(host: host, conversationID: id,
            assignment: .init(conversationID: id, profile: .init("standard")), contentKind: .torah)
        #expect(explicitValue.profile.id == "standard")
    }

    @Test func currentHostStyleDoesNotAlterHistoricalProfileOrGrantCapabilities() throws {
        let id = UUID()
        let old = try ProfileResolver.resolve(host: host(), conversationID: id)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let stored = try encoder.encode(old)
        let nextHost = host(surface: .init(title: "Notebook", palettes: .init(light: .init(background: light))),
                            bindings: [.init(.torah, profile: .init("torah"))])
        let next = try ProfileResolver.resolve(host: nextHost, conversationID: id, contentKind: .torah)
        let restored = try JSONDecoder().decode(ResolvedPresentationProfile.self, from: stored)
        #expect(next.profile.id == "torah" && restored.profile.id == "standard")
        #expect(next.capabilities == ["read"] && restored.capabilities == ["read"])
        #expect(next.renderTargets == [.swiftui])
        // Original profile sets have no serialization order. Verify the complete
        // historical value and pinned versions without inventing canonical bytes.
        #expect(restored == old)
        #expect(try JSONDecoder().decode(ResolvedPresentationProfile.self,
            from: encoder.encode(restored)) == old)
        #expect(HostSurfaceResolution(nextHost.surface).palette.background == light)
    }

    @Test(arguments: [false, true])
    func selectedProfileConflictsRespectContentAndExplicitPrecedence(_ reversed: Bool) throws {
        let originalHost = host(bindings: [.init(.torah, profile: .init("torah"))])
        let standard = try #require(originalHost.availableProfiles.first { $0.id == "standard" })
        let torah = try #require(originalHost.availableProfiles.first { $0.id == "torah" })
        let conflicting = PresentationProfile(id: torah.id, version: torah.version,
            shellID: torah.shellID, catalogIDs: torah.catalogIDs, themeID: "alternate",
            motionPresetID: torah.motionPresetID, answerMode: torah.answerMode,
            capabilities: torah.capabilities, renderTargets: torah.renderTargets,
            sourcePresentation: torah.sourcePresentation)
        #expect(torah.reference == conflicting.reference && torah != conflicting)
        let id = UUID()
        let validHost = hostWithProfiles([standard, conflicting], replacing: originalHost)
        #expect(try ProfileResolver.resolve(host: validHost, conversationID: id,
            contentKind: .torah).profile == conflicting)
        let candidate = hostWithProfiles(
            reversed ? [conflicting, standard, torah] : [torah, standard, conflicting],
            replacing: originalHost)
        #expect(throws: PresentationResolutionError.duplicateRegistration(torah.reference.key)) {
            try ProfileResolver.resolve(host: candidate, conversationID: id, contentKind: .torah)
        }
        #expect(throws: PresentationResolutionError.duplicateRegistration(torah.reference.key)) {
            try ProfileResolver.resolve(host: candidate, conversationID: id,
                assignment: .init(conversationID: id, profile: torah.reference), contentKind: .research)
        }
        let expected = try ProfileResolver.resolve(host: originalHost, conversationID: id,
            assignment: .init(conversationID: id, profile: standard.reference), contentKind: .torah)
        let explicit = try ProfileResolver.resolve(host: candidate, conversationID: id,
            assignment: .init(conversationID: id, profile: standard.reference), contentKind: .torah)
        #expect(explicit == expected)
    }

    @Test func identicalProfileDefinitionsPreserveContentAndExplicitSelection() throws {
        let originalHost = host(bindings: [.init(.torah, profile: .init("torah"))])
        let torah = try #require(originalHost.availableProfiles.first { $0.id == "torah" })
        let candidate = hostWithProfiles(originalHost.availableProfiles + [torah], replacing: originalHost)
        let id = UUID()
        let expected = try ProfileResolver.resolve(host: originalHost, conversationID: id, contentKind: .torah)
        let content = try ProfileResolver.resolve(host: candidate, conversationID: id, contentKind: .torah)
        let explicit = try ProfileResolver.resolve(host: candidate, conversationID: id,
            assignment: .init(conversationID: id, profile: torah.reference), contentKind: .research)
        #expect(content == expected)
        #expect(explicit == expected)
    }

    private func hostWithProfiles(_ profiles: [PresentationProfile],
                                  replacing original: HostPresentationDescriptor) -> HostPresentationDescriptor {
        .init(appID: original.appID, defaultProfile: original.defaultProfile,
            availableProfiles: profiles, catalogProviders: original.catalogProviders,
            shells: original.shells, hostCapabilities: original.hostCapabilities,
            renderTargets: original.renderTargets, surface: original.surface,
            contentProfiles: original.contentProfiles)
    }

    private func host(surface: HostSurfaceDescriptor? = nil,
                      bindings: [HostContentProfileBinding]? = nil) -> HostPresentationDescriptor {
        let catalog = ComponentCatalogDescriptor(reference: .init("original"), renderTargets: [.swiftui],
            componentNames: ["Text"], modelInstructions: "Original installed catalog")
        let profiles = ["standard", "torah"].map {
            PresentationProfile(id: $0, shellID: "hanlin.standard", catalogIDs: [catalog.reference],
                                capabilities: ["read", "write"], renderTargets: [.swiftui])
        }
        return .init(appID: "notebook", defaultProfile: .init("standard"), availableProfiles: profiles,
            catalogProviders: [catalog], shells: [.init(id: "hanlin.standard", title: "Hanlin")],
            hostCapabilities: ["read"], renderTargets: [.swiftui], surface: surface, contentProfiles: bindings)
    }
}
