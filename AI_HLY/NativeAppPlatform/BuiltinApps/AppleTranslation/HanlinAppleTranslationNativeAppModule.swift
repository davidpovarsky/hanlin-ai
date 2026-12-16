#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import SwiftUI

@MainActor
struct HanlinAppleTranslationNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleTranslationRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleTranslationRoute.appID,
            title: HanlinAppleTranslationText.value("title"),
            subtitle: HanlinAppleTranslationText.value("subtitle"),
            description: HanlinAppleTranslationText.value("description"),
            systemImage: "translate", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["translation"], keywords: ["translation", "language", "תרגום", "שפה"],
            appearance: .init(startHex: "417CD5", endHex: "417CD5"), areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleTranslationView(context: context))
    }
}

struct HanlinAppleTranslationRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleTranslationRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleTranslationRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Translation", "he": "תרגום"]),
            summary: LocalizedValue(["en": "Translate with Apple's language services", "he": "תרגום באמצעות שירותי השפה של Apple"]),
            description: LocalizedValue(["en": "Check supported languages, prepare language assets and translate text or batches.",
                "he": "בדיקת שפות נתמכות, הכנת חבילות שפה ותרגום טקסטים בודדים או קבוצות טקסטים."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "translate"), appearance: .init(accentHex: "#417CD5", isBeta: false),
            category: .utilities, implementation: .native(moduleID: try! .init(validating: HanlinAppleTranslationRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleTranslationRoute.appID, allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "translation"),
                reason: LocalizedValue(["en": "Uses Apple's native translation session and system language-download interface.",
                    "he": "שימוש בתרגום המקורי של Apple ובממשק המערכת להורדת חבילות שפה."]),
                risk: .read, requiresSystemAuthorization: false)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleTranslationMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleTranslationRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        do {
            let route: NativeAppRoute?
            if case let .object(input) = context.sharedInput,
               case let .string(text) = input["text"], !text.isEmpty {
                var translation = HanlinTranslationRequest(operation: .translateText)
                translation.mode = .interactive
                translation.text = text
                route = try HanlinAppleTranslationRoute.route(request: translation)
            } else {
                route = nil
            }
            return AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
                appID: HanlinAppleTranslationRoute.appID, presentationStyle: .fullScreen, initialRoute: route)))
        } catch {
            return AnyView(ContentUnavailableView(HanlinAppleTranslationText.value("unavailable"),
                systemImage: "translate", description: Text(error.localizedDescription)))
        }
    }
}
#endif
