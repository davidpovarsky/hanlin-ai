#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

@Suite("Original alarm route and manager contract") @MainActor
struct HanlinAppleAlarmManagerTests {
    @Test func routeCarriesTheExactNativeAlarmIDThroughTheOriginalRouter() throws {
        let id = UUID()
        let route = HanlinAppleAlarmRoute.route(id: id)
        #expect(route.appID == "hanlin.apple.alarms" && route.screen == "alarms")
        #expect(try HanlinAppleAlarmRoute.alarmID(from: route) == id)
        let launch = NativeAppRouter().launchRequest(route: route, presentationStyle: .fullScreen)
        #expect(launch.appID == route.appID && launch.initialRoute == route)
        #expect(try HanlinAppleAlarmRoute.alarmID(from: HanlinAppleAlarmRoute.route()) == nil)
        #expect(try HanlinAppleAlarmRoute.alarmID(from: nil) == nil)
    }

    @Test func malformedRoutesCannotSilentlySelectAnotherAlarmOrTheWholeList() {
        let cases: [NativeAppRoute] = [
            .init(appID: "other", screen: "alarms"),
            .init(appID: HanlinAppleAlarmRoute.appID, screen: "unsupported"),
            .init(appID: HanlinAppleAlarmRoute.appID, screen: "alarms", payload: .dictionary(["id": "invalid"])),
            .init(appID: HanlinAppleAlarmRoute.appID, screen: "alarms", payload: .dictionary(["title": "not an ID"]))
        ]
        for route in cases {
            #expect(throws: HanlinAppleAlarmRoute.InvalidRoute.self) { try HanlinAppleAlarmRoute.alarmID(from: route) }
        }
    }

    @Test func stateControlsExposeOnlyMatchingOperationsAndConfiguredSnooze() throws {
        func alarm(_ state: HanlinAppleAlarmState, snooze: Double? = nil) throws -> HanlinAppleAlarmValue {
            var value: [String: Any] = ["id": UUID().uuidString, "state": state.rawValue]
            value["snoozeSeconds"] = snooze
            return try JSONDecoder().decode(HanlinAppleAlarmValue.self,
                from: JSONSerialization.data(withJSONObject: value))
        }
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.scheduled)) == [.cancel])
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.countdown)) == [.pause, .stop, .cancel])
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.paused)) == [.resume, .stop, .cancel])
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.alerting)) == [.stop, .cancel])
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.alerting, snooze: 60)) == [.snooze, .stop, .cancel])
        #expect(HanlinAppleAlarmDisplay.actions(for: try alarm(.unknown)) == [.cancel])
    }

    @Test func originalAndCompiledCatalogsUseOneForegroundOnlyManager() throws {
        BuiltinCanonicalRegistrations.ensureRegistered()
        let id = try HanlinAppID(validating: HanlinAppleAlarmRoute.appID)
        let original = try #require(NativeAppRegistry.shared.module(id: id.rawValue))
        let provider = try #require(HanlinCompiledMiniAppRegistry.shared.provider(for: id))
        let descriptor = provider.descriptor
        try descriptor.validate()
        #expect(original.manifest.id == id.rawValue && original.manifest.entryPoints == [.fullApp])
        #expect(original.canonicalRegistration?.appID == id)
        #expect(descriptor.entryPoints.map(\.kind) == [.app])
        #expect(descriptor.tools.isEmpty)
        #expect(descriptor.capabilities.first?.id.rawValue == "alarms")
        #expect(descriptor.capabilities.first?.requiresSystemAuthorization == true)
        let projection = original.capabilityProjection(context: .init())
        #expect(!projection.hasUnsupportedCapabilities)
        #expect(projection.supportedRequests.map(\.capability) == [.alarms])
    }

    @Test func civilTimeFormattingPreservesTheRequestedHourAndMinute() {
        let result = HanlinAppleAlarmDisplay.civilTime(hour: 2, minute: 30, locale: Locale(identifier: "en_US_POSIX"))
        #expect(result.contains("2:30"))
    }
}
#endif
