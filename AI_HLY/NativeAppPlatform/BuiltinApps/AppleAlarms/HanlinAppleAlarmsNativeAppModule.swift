#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import Foundation
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import SwiftUI

/// The native manager is one foreground surface. Built-in AI tools remain
/// registered by the existing host tool catalog and call the same Swift service.
@MainActor
struct HanlinAppleAlarmsNativeAppModule: NativeAppModule {
    private let registration = HanlinAppleAlarmsRegistration()
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { registration }

    var manifest: NativeAppManifest {
        .init(id: HanlinAppleAlarmRoute.appID,
            title: HanlinAppleAlarmText.string("Alarms and timers"),
            subtitle: HanlinAppleAlarmText.naming("Manage your %@ alarms"),
            description: HanlinAppleAlarmText.naming("View and control alarms and timers created by %@."),
            systemImage: "alarm", category: .utility, entryPoints: [.fullApp],
            requiredCapabilities: ["alarms"], keywords: ["alarm", "timer", "clock", "שעון", "טיימר"],
            appearance: .init(startHex: "4C83E8", endHex: "4C83E8"), areAssistantToolsEnabledByDefault: false)
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        do {
            return AnyView(HanlinAppleAlarmsView(initialAlarmID: try HanlinAppleAlarmRoute.alarmID(from: context.initialRoute)))
        } catch {
            return AnyView(HanlinAppleAlarmsView(routeError: error.localizedDescription))
        }
    }
}

struct HanlinAppleAlarmsRegistration: HanlinStaticMiniAppRegistration, Sendable {
    let appID = try! HanlinAppID(validating: HanlinAppleAlarmRoute.appID)
    let descriptor: HanlinAppDescriptor = {
        let id = try! HanlinAppID(validating: HanlinAppleAlarmRoute.appID)
        return try! HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0), descriptorRevision: .init(1), id: id,
            name: LocalizedValue(["en": "Alarms and timers", "he": "שעונים וטיימרים"]),
            summary: LocalizedValue(["en": "Manage your \(HanlinHostNames.current.application) alarms", "he": "ניהול השעונים של \(HanlinHostNames.current.application)"]),
            description: LocalizedValue(["en": "View and control alarms and timers created by \(HanlinHostNames.current.application).",
                "he": "הצגה ושליטה בשעונים ובטיימרים שנוצרו באמצעות \(HanlinHostNames.current.application)."]),
            version: try! .init(validating: "1.0.0"), apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "alarm"), appearance: .init(accentHex: "#4C83E8", isBeta: false),
            category: .utilities, implementation: .native(moduleID: try! .init(validating: HanlinAppleAlarmRoute.appID)),
            entryPoints: [.init(kind: .app, handler: HanlinAppleAlarmRoute.appID, allowedContexts: [.mainApplication])],
            capabilities: [.init(id: try! .init(validating: "alarms"),
                reason: LocalizedValue(["en": "Shows and controls the alarms you choose.",
                    "he": "הצגה ושליטה בשעונים שבחרת."]),
                risk: .write, requiresSystemAuthorization: true)],
            authors: [.init(name: "Hanlin")],
            distribution: .init(sourceVisible: true, sourceEditable: false, remoteUpdates: false,
                allowedModes: [.personalDevelopment, .testFlight, .appStoreRestricted]))
    }()
}

/// Canonical app discovery and NativeAppRoute share the original controller,
/// navigation lifetime and exact same view; no second app implementation.
struct HanlinAppleAlarmsMiniAppProvider: HanlinCompiledMiniAppProvider, Sendable {
    let registration: any HanlinStaticMiniAppRegistration = HanlinAppleAlarmsRegistration()
    var appID: HanlinAppID { registration.appID }
    var descriptor: HanlinAppDescriptor { try! registration.appDescriptor() }

    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView {
        AnyView(NativeAppSessionContainerView(request: NativeAppRouter().launchRequest(
            route: HanlinAppleAlarmRoute.route(), presentationStyle: .fullScreen)))
    }
}
#endif
