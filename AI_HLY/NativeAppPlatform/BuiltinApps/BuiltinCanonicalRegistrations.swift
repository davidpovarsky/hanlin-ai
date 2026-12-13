import Foundation
import HanlinMiniAppCore
import HanlinParityMiniApp
import HanlinPlatformContracts
import HanlinSefariaMiniApp
import HanlinTextStudioMiniApp
import HanlinWikipediaMiniApp
import SwiftUI

// MARK: - Built-in Canonical Index

/// Central index of all built-in native Mini App canonical registrations.
@MainActor
enum BuiltinCanonicalRegistrations {
    private static var _isRegistered = false

    static func ensureRegistered() {
        guard !_isRegistered else { return }
        _isRegistered = true

        let registry = HanlinCompiledMiniAppRegistry.shared
        registry.register(SwiftParityMiniAppProvider())
        registry.register(SefariaMiniAppProvider())
        registry.register(WikipediaMiniAppProvider())
        registry.register(TextStudioMiniAppProvider())
        #if os(iOS) && !targetEnvironment(macCatalyst)
        registry.register(HanlinAppleContactsMiniAppProvider())
        #if canImport(MessageUI)
        registry.register(HanlinAppleMessageComposeMiniAppProvider())
        #endif
        registry.register(HanlinAppleMusicMiniAppProvider())
        registry.register(HanlinAppleScreenCaptureMiniAppProvider())
        #if canImport(VisionKit) && canImport(UIKit)
        registry.register(HanlinAppleVisionKitMiniAppProvider())
        #endif
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
        registry.register(HanlinAppleAlarmsMiniAppProvider())
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
        registry.register(HanlinApplePhotosMiniAppProvider())
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
        registry.register(HanlinAppleTranslationMiniAppProvider())
        #endif
    }

    private static func isNativeBuiltin(_ id: String) -> Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
        if id == HanlinAppleVisionKitRoute.appID { return true }
        #endif
        return id.hasPrefix("nativeapp.") || id == HanlinAppleAlarmRoute.appID || id == HanlinApplePhotosRoute.appID ||
            id == HanlinAppleTranslationRoute.appID || id == HanlinAppleMusicRoute.appID ||
            id == HanlinAppleScreenCaptureRoute.appID || id == HanlinAppleContactsRoute.appID ||
            id == HanlinAppleMessageComposeRoute.appID
    }

    static var all: [any HanlinStaticMiniAppRegistration] {
        ensureRegistered()
        return HanlinCompiledMiniAppRegistry.shared.allProviders()
            .filter { isNativeBuiltin($0.appID.rawValue) }
            .map(\.registration)
    }

    static func registration(
        for appID: HanlinAppID
    ) -> (any HanlinStaticMiniAppRegistration)? {
        ensureRegistered()
        guard isNativeBuiltin(appID.rawValue) else { return nil }
        return HanlinCompiledMiniAppRegistry.shared.provider(for: appID)?.registration
    }
}

// MARK: - Built-in Canonical Discovery

/// Discovery service for built-in native Mini Apps conforming to the canonical protocol.
public struct BuiltinMiniAppDiscovery: HanlinMiniAppDiscovery, Sendable {
    public init() {}

    public func registrations() async throws -> [any HanlinMiniAppRegistration] {
        await BuiltinCanonicalRegistrations.all
    }

    public func registration(
        for appID: HanlinAppID
    ) async throws -> (any HanlinMiniAppRegistration)? {
        await BuiltinCanonicalRegistrations.registration(for: appID)
    }

    public func catalogSnapshot(
        revision: HanlinCatalogRevision = .init(1)
    ) async throws -> HanlinCatalogSnapshot {
        let all = await BuiltinCanonicalRegistrations.all
        let descriptors = try all.map {
            try $0.appDescriptor()
        }
        return HanlinCatalogSnapshot(
            revision: revision,
            generatedAt: .now,
            apps: descriptors
        )
    }
}
