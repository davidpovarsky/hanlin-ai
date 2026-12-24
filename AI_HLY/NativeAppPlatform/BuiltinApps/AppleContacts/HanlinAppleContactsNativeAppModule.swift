#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleContactsNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleContactsRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleContactsRoute.appID,
            title: RuntimeL10n.appleNative("contactsNative.title"),
            subtitle: RuntimeL10n.appleNative("contactsNative.subtitle"),
            description: HanlinHostNames.current.naming(RuntimeL10n.appleNative("contactsNative.description")),
            systemImage: "person.crop.rectangle", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["contacts"], keywords: ["contacts", "person", "אנשי קשר"],
            appearance: .init(startHex: "7A6B56", endHex: "7A6B56"),
            areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleContactsView(context: context))
    }
}

struct HanlinAppleContactsRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleContactsRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleContactsRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Contacts", "he": "אנשי קשר"]),
            summary: LocalizedValue(["en": "Open an exact contact with Apple's native viewer",
                                    "he": "פתיחת איש הקשר המדויק בתצוגה המקורית של Apple"]),
            description: LocalizedValue([
                "en": "Choose and view the contacts shared with Hanlin, and manage contact access using Apple's native controls.",
                "he": "בחירה והצגה של אנשי קשר ששותפו עם Hanlin, וניהול הגישה באמצעות הממשק המקורי של Apple."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "person.crop.rectangle"),
            appearance: .init(accentHex: "#7A6B56", isBeta: false), category: .utilities,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleContactsRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleContactsRoute.appID,
                allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "contacts"),
                reason: LocalizedValue(["en": "Reads only the exact contact currently shared through Apple's Contacts authorization.",
                                        "he": "קריאת איש הקשר המדויק, בהתאם להרשאת אנשי הקשר הנוכחית של Apple."]),
                risk: .sensitiveRead, requiresSystemAuthorization: true)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleContactsMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleContactsRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleContactsRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
