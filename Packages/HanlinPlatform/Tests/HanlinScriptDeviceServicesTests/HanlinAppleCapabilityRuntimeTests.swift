import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Apple live catalog native facts")
struct HanlinAppleCapabilityRuntimeTests {
    @Test @MainActor
    func snapshotDoesNotMutateStaticCatalogOrClaimExecution() async throws {
        let before = Date()
        let values = try await HanlinAppleCapabilityCatalog.liveSnapshot(.init(family: "system"))
        let value = try #require(values.first)
        let observation = try #require(value.runtimeObservation)
        #expect(observation.observedAt >= before && observation.observedAt <= Date())
        #expect(value.runtimeAvailability == "available")
        #expect(value.verification["device"] == "NOT_RUN")
        let original = try #require(HanlinAppleCapabilityCatalog.descriptor(for: value.operationID))
        #expect(original.runtimeObservation == nil)
        #expect(original.runtimeAvailability == "unknown")
    }

    @Test @MainActor
    func discoveryOutsideAnApplicationSkipsNotificationCenter() async throws {
        let insideApplication = ["app", "appex"].contains(Bundle.main.bundleURL.pathExtension.lowercased())
        let values = try await HanlinAppleCapabilityCatalog.liveSnapshot(.init(family: "notifications"))
        #expect(!values.isEmpty)
        #expect(values.allSatisfy { $0.runtimeObservation?.requirements["applicationContext"] == (insideApplication ? "present" : "absent") })
        if !insideApplication {
            #expect(values.allSatisfy { $0.runtimeObservation?.authorization.isEmpty == true })
        }
        #if os(iOS)
        if insideApplication {
            #expect(values.allSatisfy { $0.runtimeObservation?.authorization["notifications"] != nil })
        }
        #endif
    }

    @Test
    func partialPermissionsDoNotBecomeFullAccess() {
        #expect(HanlinAppleCapabilityCatalog.permissionAvailability("write_only") == "permissionRequired")
        #expect(HanlinAppleCapabilityCatalog.permissionAvailability("limited") == "limited")
        #expect(HanlinAppleCapabilityCatalog.permissionAvailability("not_determined") == "permissionRequired")
        #expect(HanlinAppleCapabilityCatalog.permissionAvailability("restricted") == "restricted")
    }

    @Test @MainActor
    func cancelledDiscoveryDoesNotStartProbes() async throws {
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleCapabilityCatalog.liveSnapshot()
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled discovery must stop before native probes")
        } catch is CancellationError {}
    }
}
