#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleMessageComposeNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleMessageComposeRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleMessageComposeRoute.appID,
            title: RuntimeL10n.appleNative("messageComposeNative.title"),
            subtitle: RuntimeL10n.appleNative("messageComposeNative.subtitle"),
            description: RuntimeL10n.appleNative("messageComposeNative.description"),
            systemImage: "envelope", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["message_compose", "files"],
            keywords: ["mail", "messages", "SMS", "דואר", "הודעות"],
            appearance: .init(startHex: "7A6B56", endHex: "7A6B56"),
            areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleMessageComposeView(context: context))
    }
}

struct HanlinAppleMessageComposeRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleMessageComposeRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleMessageComposeRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Mail and Messages", "he": "דואר והודעות"]),
            summary: LocalizedValue(["en": "Review and compose with Apple's native controls",
                                    "he": "בדיקה והכנה בממשק המקורי של Apple"]),
            description: LocalizedValue([
                "en": "Prepare a draft, review attachments and choose whether to send in Apple's native mail or message composer.",
                "he": "הכנת טיוטה, בדיקת קבצים מצורפים ובחירה אם לשלוח באמצעות חלון הדואר או ההודעות המקורי של Apple."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "envelope"),
            appearance: .init(accentHex: "#7A6B56", isBeta: false), category: .utilities,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleMessageComposeRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleMessageComposeRoute.appID,
                allowedContexts: [.mainApplication])],
            capabilities: [
                .init(id: try! .init(validating: "message_compose"),
                    reason: LocalizedValue(["en": "Opens Apple's native composer only after the user's action; Send remains a native user action.",
                                            "he": "פתיחת החלון המקורי של Apple לאחר פעולה מפורשת; השליחה נעשית בידי המשתמש."]),
                    risk: .write, requiresSystemAuthorization: false),
                .init(id: try! .init(validating: "files"),
                    reason: LocalizedValue(["en": "Reads only attachments the user selects in the current native file picker.",
                                            "he": "קריאת הקבצים המצורפים שנבחרו בבורר הקבצים המקורי הנוכחי בלבד."]),
                    risk: .sensitiveRead, requiresSystemAuthorization: false)
            ],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleMessageComposeMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleMessageComposeRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleMessageComposeRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
