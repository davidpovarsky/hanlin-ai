#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinApplePhotosNativeAppModule: NativeAppModule {
    private let registration = HanlinApplePhotosRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinApplePhotosRoute.appID,
            title: HanlinApplePhotosText.string("photosNative.title"),
            subtitle: HanlinApplePhotosText.string("photosNative.subtitle"),
            description: HanlinApplePhotosText.string("photosNative.description"),
            systemImage: "photo.on.rectangle", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["photos", "filesWrite"], keywords: ["photo", "image", "video", "תמונה", "תמונות"],
            appearance: .init(startHex: "4C83E8", endHex: "4C83E8"), areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinApplePhotosView(context: context))
    }
}

struct HanlinApplePhotosRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinApplePhotosRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinApplePhotosRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Photos", "he": "תמונות"]),
            summary: LocalizedValue(["en": "Preview and export your selected photos", "he": "תצוגה וייצוא של התמונות שבחרת"]),
            description: LocalizedValue(["en": "View native Photos metadata, previews and original resources.",
                "he": "הצגת מטא־דאטה, תצוגות מקדימות וקובצי מקור מספריית התמונות."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "photo.on.rectangle"), appearance: .init(accentHex: "#4C83E8", isBeta: false),
            category: .utilities, implementation: .native(moduleID: try! .init(validating: HanlinApplePhotosRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinApplePhotosRoute.appID, allowedContexts: [.mainApplication])],
            capabilities: [
                .init(id: try! .init(validating: "photos"),
                    reason: LocalizedValue(["en": "Reads the photo you choose using system-granted library access.",
                        "he": "קריאת התמונה שבחרת באמצעות הרשאת הספרייה שניתנה במערכת."]),
                    risk: .read, requiresSystemAuthorization: true),
                .init(id: try! .init(validating: "files.write"),
                    reason: LocalizedValue(["en": "Prepares the photo you choose for native preview and sharing.",
                        "he": "הכנת התמונה שבחרת לתצוגה ולשיתוף מקוריים."]),
                    risk: .write, requiresSystemAuthorization: false)
            ],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinApplePhotosMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinApplePhotosRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinApplePhotosRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
