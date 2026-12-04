#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleNFCNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleNFCRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }
    var manifest: NativeAppManifest {
        .init(id: HanlinAppleNFCRoute.appID,
            title: RuntimeL10n.appleNative("nfcNative.title"),
            subtitle: RuntimeL10n.appleNative("nfcNative.subtitle"),
            description: RuntimeL10n.appleNative("nfcNative.description"),
            systemImage: "wave.3.right.circle", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["nfc"],
            keywords: ["NFC", "NDEF", "tag", "scan", "תג", "סריקה"],
            appearance: .init(startHex: "546E7A", endHex: "546E7A"),
            areAssistantToolsEnabledByDefault: false)
    }
    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleNFCView(context: context))
    }
}

struct HanlinAppleNFCRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleNFCRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleNFCRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "NFC Tags", "he": "תגי NFC"]),
            summary: LocalizedValue(["en": "Read or write NDEF with Apple's native scanner",
                                    "he": "קריאה או כתיבת NDEF באמצעות הסורק המקורי של Apple"]),
            description: LocalizedValue([
                "en": "Review a bounded NDEF request and explicitly open the native NFC scanner. Native write receipts remain distinct from cancellation and unknown outcomes.",
                "he": "בדיקת בקשת NDEF מוגבלת ופתיחה מפורשת של סורק NFC המקורי. קבלות כתיבה נשמרות בנפרד מביטול ומתוצאה לא ידועה."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "wave.3.right.circle"),
            appearance: .init(accentHex: "#546E7A", isBeta: false), category: .utilities,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleNFCRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleNFCRoute.appID,
                               allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "nfc"),
                reason: LocalizedValue([
                    "en": "Reads or writes a supported NDEF tag only after the user's explicit action in Apple's native NFC interface.",
                    "he": "קריאה או כתיבה של תג NDEF נתמך רק אחרי פעולה מפורשת של המשתמש בממשק NFC המקורי של Apple."]),
                risk: .write, requiresSystemAuthorization: true)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleNFCMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleNFCRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleNFCRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
