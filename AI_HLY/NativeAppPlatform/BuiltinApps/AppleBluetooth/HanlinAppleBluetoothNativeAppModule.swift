#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct HanlinAppleBluetoothNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleBluetoothRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }
    var manifest: NativeAppManifest {
        .init(id: HanlinAppleBluetoothRoute.appID,
            title: RuntimeL10n.appleNative("bluetoothNative.title"),
            subtitle: RuntimeL10n.appleNative("bluetoothNative.subtitle"),
            description: RuntimeL10n.appleNative("bluetoothNative.description"),
            systemImage: "antenna.radiowaves.left.and.right", category: .utility,
            entryPoints: [.fullApp], requiredCapabilities: ["bluetooth"],
            keywords: ["Bluetooth", "GATT", "accessory", "אביזר", "בלוטות׳"],
            appearance: .init(startHex: "1565C0", endHex: "1565C0"),
            areAssistantToolsEnabledByDefault: false)
    }
    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(HanlinAppleBluetoothNativeAppView(context: context))
    }
}

struct HanlinAppleBluetoothRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleBluetoothRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleBluetoothRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Bluetooth Accessories", "he": "אביזרי Bluetooth"]),
            summary: LocalizedValue(["en": "Inspect supported accessories and explicitly run bounded native operations",
                                    "he": "בדיקת אביזרים נתמכים והפעלה מפורשת של פעולות מקוריות מוגבלות"]),
            description: LocalizedValue([
                "en": "Request Bluetooth access, scan selected services, inspect exact accessory identifiers, and explicitly read, write or observe a supported characteristic. Native acknowledgments and unknown write outcomes remain distinct.",
                "he": "בקשת גישה ל־Bluetooth, סריקת שירותים נבחרים, בדיקת מזהי אביזרים מדויקים וקריאה, כתיבה או צפייה מפורשת במאפיין נתמך. אישור מקורי ותוצאת כתיבה לא ידועה נשמרים בנפרד."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "antenna.radiowaves.left.and.right"),
            appearance: .init(accentHex: "#1565C0", isBeta: false), category: .utilities,
            implementation: .native(moduleID: try! .init(validating: HanlinAppleBluetoothRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleBluetoothRoute.appID,
                               allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "bluetooth"),
                reason: LocalizedValue([
                    "en": "Communicates with an exact supported Bluetooth accessory only after an explicit action in the visible native app.",
                    "he": "תקשורת עם אביזר Bluetooth נתמך ומזוהה במדויק רק לאחר פעולה מפורשת באפליקציה המקורית הגלויה."]),
                risk: .write, requiresSystemAuthorization: true)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

struct HanlinAppleBluetoothNativeAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleBluetoothRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppLaunchRequest(
            appID: HanlinAppleBluetoothRoute.appID, presentationStyle: .fullScreen)))
    }
}
#endif
