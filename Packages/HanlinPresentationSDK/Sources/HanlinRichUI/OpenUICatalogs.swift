import Foundation
import HanlinPresentationKit

public enum OpenUICatalogs {
    /// Explicit native Rich/Charts opt-in. Existing profiles and defaults retain v1 semantics.
    public static let nativeRichProfileReference = PresentationReference("hanlin.native-rich", version: 1)
    /// Explicit new Maps opt-in; native-rich@1 retains its published Rich/Charts admission.
    public static let nativeRichMapsProfileReference = PresentationReference("hanlin.native-rich", version: 2)

    /// Explicit versioned native-only profile. Older hosts and stored profiles
    /// retain the exact original React/SwiftUI catalog and admission rules.
    public static let motionProfileReference = PresentationReference("hanlin.motion", version: 1)
    public static let motionV2ProfileReference = PresentationReference("hanlin.motion", version: 2)
    public static let motionV3ProfileReference = PresentationReference("hanlin.motion", version: 3)
    public static func motionV3() throws -> ComponentCatalogDescriptor { try catalog("motionV3", prompt: "motion-v3-prompt") }
    public static func motionV2() throws -> ComponentCatalogDescriptor { try catalog("motionV2", prompt: "motion-v2-prompt") }
    public static func motion() throws -> ComponentCatalogDescriptor {
        try catalog("motion", prompt: "motion-prompt")
    }
    public static func original() throws -> ComponentCatalogDescriptor { try catalog("original", prompt: "original-prompt") }
    public static func torah() throws -> ComponentCatalogDescriptor { try catalog("torah", prompt: "torah-prompt") }

    /// Descriptive SDK metadata for the exact bundled catalog and interpreter.
    /// The result is separate from catalog registration and persisted profiles.
    /// Nil means the catalog version or resource provenance is not reviewed.
    public static func componentMetadata(for reference: PresentationReference) async throws -> OpenUIComponentMetadata? {
        try await OpenUIComponentMetadataBundleCache.shared.metadata(for: reference)
    }

    public static func host(appID: String, research: Bool = false, capabilities: Set<String> = [], motion: Bool = false) throws -> HostPresentationDescriptor {
        try host(appID: appID, research: research, capabilities: capabilities, motion: motion, motionV2: false)
    }

    /// Explicit opt-in retains the existing v1 profile and initializer reference.
    public static func host(appID: String, research: Bool = false, capabilities: Set<String> = [],
                            motion: Bool = false, motionV2: Bool) throws -> HostPresentationDescriptor {
        try host(appID: appID, research: research, capabilities: capabilities,
                 motion: motion, motionV2: motionV2, motionV3: false)
    }

    /// Liquid Toggle is admitted only by this new explicit native-only version.
    /// Existing overloads keep their original default profile and catalog set.
    public static func host(appID: String, research: Bool = false, capabilities: Set<String> = [],
                            motion: Bool = false, motionV2: Bool = false, motionV3: Bool) throws -> HostPresentationDescriptor {
        let original = try original()
        let torah = try torah()
        let standard = PresentationProfile(id: "hanlin.standard", shellID: "hanlin.standard",
            catalogIDs: [original.reference], capabilities: capabilities)
        let scholar = PresentationProfile(id: "hanlin.research", shellID: "hanlin.research",
            catalogIDs: [torah.reference], capabilities: capabilities, sourcePresentation: .sidebar)
        let nativeRich = PresentationProfile(id: nativeRichProfileReference.id,
            version: nativeRichProfileReference.version, shellID: "hanlin.standard",
            catalogIDs: [original.reference], capabilities: capabilities)
        let nativeRichMaps = PresentationProfile(id: nativeRichMapsProfileReference.id,
            version: nativeRichMapsProfileReference.version, shellID: "hanlin.standard",
            catalogIDs: [original.reference], capabilities: capabilities)
        var profiles = [standard, scholar, nativeRich, nativeRichMaps]
        var catalogs = [original, torah]
        if motion {
            let descriptor = try self.motion()
            catalogs.append(descriptor)
            profiles.append(PresentationProfile(id: motionProfileReference.id, version: motionProfileReference.version,
                shellID: "hanlin.standard", catalogIDs: [descriptor.reference], capabilities: capabilities,
                renderTargets: [.swiftui]))
        }
        if motionV2 {
            let descriptor = try self.motionV2()
            catalogs.append(descriptor)
            profiles.append(PresentationProfile(id: motionV2ProfileReference.id, version: motionV2ProfileReference.version,
                shellID: "hanlin.standard", catalogIDs: [descriptor.reference], capabilities: capabilities,
                renderTargets: [.swiftui]))
        }
        if motionV3 {
            let descriptor = try self.motionV3()
            catalogs.append(descriptor)
            profiles.append(PresentationProfile(id: motionV3ProfileReference.id, version: motionV3ProfileReference.version,
                shellID: "hanlin.standard", catalogIDs: [descriptor.reference], capabilities: capabilities,
                renderTargets: [.swiftui]))
        }
        return .init(appID: appID, defaultProfile: motionV3 ? motionV3ProfileReference : motionV2 ? motionV2ProfileReference : motion ? motionProfileReference : research ? scholar.reference : standard.reference,
            availableProfiles: profiles, catalogProviders: catalogs,
            shells: [.init(id: "hanlin.standard", title: "Hanlin"),
                     .init(id: "hanlin.research", title: "Research", usesSourcesSidebar: true)],
            hostCapabilities: capabilities)
    }

    public static func instructions(for profile: ResolvedPresentationProfile) -> String {
        let mode = profile.profile.answerMode == .fullOpenUI
            ? "The selected conversation uses full OpenUI: place the complete answer in one openui-lang fence."
            : "The selected conversation uses mixed Markdown and OpenUI: keep prose as Markdown and embed rich blocks where useful."
        let targets = profile.renderTargets.map(\.rawValue).sorted().joined(separator: ", ")
        return profile.catalogs.map(\.modelInstructions).joined(separator: "\n\n")
            + "\n\n" + mode + " Host-approved render targets for this conversation: " + targets + "."
    }

    public static var resourceDirectory: URL? { Bundle.module.url(forResource: "OpenUI", withExtension: nil) }
    private static func catalog(_ key: String, prompt: String) throws -> ComponentCatalogDescriptor {
        guard let directory = resourceDirectory else { throw CocoaError(.fileNoSuchFile) }
        let data = try Data(contentsOf: directory.appending(path: "catalog-manifest.json"))
        let manifest = try JSONDecoder().decode(CatalogManifest.self, from: data)
        let item: CatalogManifest.Catalog
        switch key {
        case "motionV3":
            guard let motion = manifest.motionV3 else { throw CocoaError(.fileNoSuchFile) }
            item = motion
        case "motionV2":
            guard let motion = manifest.motionV2 else { throw CocoaError(.fileNoSuchFile) }
            item = motion
        case "motion":
            guard let motion = manifest.motion else { throw CocoaError(.fileNoSuchFile) }
            item = motion
        case "torah": item = manifest.torah
        default: item = manifest.original
        }
        let instructions = try String(contentsOf: directory.appending(path: prompt + ".txt"), encoding: .utf8)
        return .init(reference: .init(item.id, version: item.version), renderTargets: (key == "motion" || key == "motionV2" || key == "motionV3") ? [.swiftui] : [.react, .swiftui],
                     componentNames: item.components, modelInstructions: instructions)
    }
    private struct CatalogManifest: Decodable {
        struct Catalog: Decodable { let id: String; let version: Int; let components: [String] }
        let original: Catalog; let torah: Catalog; let motion: Catalog?; let motionV2: Catalog?; let motionV3: Catalog?
    }
}
