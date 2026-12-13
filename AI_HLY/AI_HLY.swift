import AI_Hanlin
import AppIntents
import ExpoWidgets
import HanlinTranslationUI
import SwiftUI

#if HANLIN_NATIVESCRIPT_POC
@main
struct HanlinNativeScriptPOCApp: App {
    var body: some Scene {
        WindowGroup { HanlinNativeScriptAcceptanceView() }
    }
}
#else
@main
@MainActor
struct MyApp: App {
    @UIApplicationDelegateAdaptor(HanlinNotificationApplicationDelegate.self) private var notificationDelegate
    private let context: HanlinApplicationContext

    init() {
        do { context = try HanlinApplicationContext(configuration: .hanlin) }
        catch { fatalError("Unable to initialize Hanlin: \(error)") }
    }

    var body: some Scene {
        HanlinApplicationScene(context: context,
            thinkingLevelControl: .init { options, selection, accent, labels in
                AnyView(LevelPicker(options: options, selection: selection,
                    showsLabels: false, style: .init(accent: accent)) {
                        labels[$0] ?? String($0)
                    })
            })
    }
}
#endif

/// Register the original SDK's system actions with this application's metadata.
struct HanlinAppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [HanlinApplicationIntentsPackage.self, HanlinNativePresentationIntentsPackage.self, HanlinExpoWidgetsIntentsPackage.self]
    }
}

// BEGIN GENERATED HANLIN APP SHORTCUTS
// Generated from ChavrusaChatShortcuts by Scripts/SDK/generate_app_intents_resources.py.
// Edit the original SDK provider; --check verifies this host projection.
struct HanlinAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskHanlinIntent(),
            phrases: ["Ask \(.applicationName)"],
            shortTitle: LocalizedStringResource("Ask Hanlin", table: "HanlinAppIntents"),
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: ScheduleChavrusaAlarmIntent(),
            phrases: ["Schedule an alarm in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Schedule Alarm", table: "HanlinAppIntents"),
            systemImageName: "alarm"
        )
        AppShortcut(
            intent: EnableChavrusaNotificationsIntent(),
            phrases: ["Enable notifications in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Enable Notifications", table: "HanlinAppIntents"),
            systemImageName: "bell.badge"
        )
    }
}
// END GENERATED HANLIN APP SHORTCUTS
