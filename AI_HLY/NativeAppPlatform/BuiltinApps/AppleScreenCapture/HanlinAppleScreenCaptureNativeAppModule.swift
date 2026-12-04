#if os(iOS) && !targetEnvironment(macCatalyst)
import Foundation
import HanlinLocalization
import SwiftUI
import HanlinMiniAppCore
import HanlinPlatformContracts

@MainActor
struct HanlinAppleScreenCaptureNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleScreenCaptureRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }
    var manifest: NativeAppManifest {
        .init(id: HanlinAppleScreenCaptureRoute.appID, title: RuntimeL10n.appleNative("Screen capture"),
            subtitle: RuntimeL10n.appleNative("Capture with Apple's system picker"),
            description: RuntimeL10n.appleNative("Select a screen, save an individual frame, read text, record or save a rolling clip using native capture controls."),
            systemImage: "rectangle.dashed.badge.record", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["screen_capture", "files"], keywords: ["screen", "capture", "record", "מסך", "הקלטה"],
            appearance: .init(startHex: "417CD5", endHex: "417CD5"), areAssistantToolsEnabledByDefault: false)
    }
    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleScreenCaptureView(context: context))
    }
}

struct HanlinAppleScreenCaptureRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleScreenCaptureRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleScreenCaptureRoute.appID)
        return try! HanlinAppDescriptor(schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Screen capture", "he": "לכידת מסך"]),
            summary: LocalizedValue(["en": "Capture through Apple's system picker", "he": "לכידת מסך באמצעות בורר המערכת של Apple"]),
            description: LocalizedValue(["en": "Select a screen explicitly, save frames, recognize text locally, record and export native rolling clips.",
                "he": "בחירת מסך מפורשת, שמירת פריימים, זיהוי טקסט מקומי, הקלטה וייצוא קטעים אחרונים."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "rectangle.dashed.badge.record"), appearance: .init(accentHex: "#417CD5", isBeta: true),
            category: .utilities, implementation: .native(moduleID: try! .init(validating: HanlinAppleScreenCaptureRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleScreenCaptureRoute.appID, allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "screen_capture"),
                reason: LocalizedValue(["en": "Captures only the content explicitly selected in Apple's native consent interface.",
                    "he": "לכידת התוכן שנבחר במפורש בממשק ההסכמה המקורי של Apple."]),
                risk: .read, requiresSystemAuthorization: true),
                .init(id: try! .init(validating: "files"),
                    reason: LocalizedValue(["en": "Saves requested frames and recordings in this application's original file scope.",
                        "he": "שמירת פריימים והקלטות שנבחרו באחסון המקורי של יישום זה."]),
                    risk: .write, requiresSystemAuthorization: false)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleScreenCaptureMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleScreenCaptureRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }
    @MainActor func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleScreenCaptureRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
