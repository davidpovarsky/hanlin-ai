#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MusicKit)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleMusicNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleMusicRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleMusicRoute.appID,
            title: RuntimeL10n.appleNative("musicNative.title"),
            subtitle: RuntimeL10n.appleNative("musicNative.subtitle"),
            description: RuntimeL10n.appleNative("musicNative.description"),
            systemImage: "music.note", category: .media, entryPoints: [.fullApp],
            requiredCapabilities: ["music"], keywords: ["music", "Apple Music", "מוזיקה", "מוסיקה"],
            appearance: .init(startHex: "FA2D48", endHex: "FA2D48"),
            areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleMusicView(context: context))
    }
}

struct HanlinAppleMusicRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleMusicRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleMusicRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Apple Music", "he": "Apple Music"]),
            summary: LocalizedValue(["en": "Music access and subscription", "he": "גישה למוזיקה ומצב המנוי"]),
            description: LocalizedValue([
                "en": "Review Apple Music access and current subscription capabilities. Request access explicitly from this screen.",
                "he": "הצגת הרשאת הגישה ל־Apple Music ויכולות המנוי הנוכחי, ובקשת הרשאה מפורשת מתוך המסך."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "music.note"), appearance: .init(accentHex: "#FA2D48", isBeta: false),
            category: .media,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleMusicRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleMusicRoute.appID,
                allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "music"),
                reason: LocalizedValue([
                    "en": "Uses Apple's music authorization and reads current subscription capabilities.",
                    "he": "שימוש בהרשאת המוזיקה של Apple וקריאת יכולות המנוי הנוכחי."]),
                risk: .read, requiresSystemAuthorization: true)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleMusicMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleMusicRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleMusicRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
