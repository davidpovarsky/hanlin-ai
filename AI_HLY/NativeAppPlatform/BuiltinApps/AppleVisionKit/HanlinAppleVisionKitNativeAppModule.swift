#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleVisionKitNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleVisionKitRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleVisionKitRoute.appID,
            title: RuntimeL10n.appleNative("visionKitNative.title"),
            subtitle: RuntimeL10n.appleNative("visionKitNative.subtitle"),
            description: RuntimeL10n.appleNative("visionKitNative.description"),
            systemImage: "doc.viewfinder", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["camera", "files"],
            keywords: ["scan", "document", "barcode", "סריקה", "מסמך", "ברקוד"],
            appearance: .init(startHex: "7A6B56", endHex: "7A6B56"),
            areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleVisionKitView(context: context))
    }
}

struct HanlinAppleVisionKitRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleVisionKitRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleVisionKitRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Document and Data Scanner", "he": "סריקת מסמכים ונתונים"]),
            summary: LocalizedValue(["en": "Scan with Apple's native camera controls",
                                    "he": "סריקה באמצעות בקרי המצלמה המקוריים של Apple"]),
            description: LocalizedValue([
                "en": "Open the native document camera or explicitly start live text and barcode scanning. Document outputs use the original scoped file service.",
                "he": "פתיחת מצלמת המסמכים המקורית או התחלה מפורשת של סריקת טקסט וברקודים. תוצרי המסמכים נשמרים בשירות הקבצים המקורי."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "doc.viewfinder"),
            appearance: .init(accentHex: "#7A6B56", isBeta: false), category: .utilities,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleVisionKitRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleVisionKitRoute.appID,
                               allowedContexts: [.mainApplication])],
            capabilities: [
                .init(id: try! .init(validating: "camera"),
                    reason: LocalizedValue(["en": "Uses Apple's document or data scanner after an explicit visible user action.",
                                            "he": "שימוש בסורק המסמכים או הנתונים של Apple לאחר פעולה מפורשת בממשק."]),
                    risk: .sensitiveRead, requiresSystemAuthorization: true),
                .init(id: try! .init(validating: "files"),
                    reason: LocalizedValue(["en": "Saves completed native scans as images and PDF in this app's original file scope.",
                                            "he": "שמירת סריקות שהושלמו כתמונות וכ־PDF בתחום הקבצים המקורי של היישום."]),
                    risk: .write, requiresSystemAuthorization: false)
            ],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleVisionKitMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleVisionKitRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleVisionKitRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
