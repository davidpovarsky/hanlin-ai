import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Health authorization discovery preserves explicit type-set requirements")
struct HanlinAppleHealthAvailabilityTests {
    @Test(arguments: [(true, false, "unknown"), (false, true, "unknown"),
                      (true, true, "unknown"), (false, false, "unavailable")])
    func authorizationDescriptionsRemainAlternatives(read: Bool, write: Bool, expected: String) throws {
        var entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "health.request_authorization"))
        #expect(Set(entry.usageDescriptions) == ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"])
        entry.runtimeAvailability = HanlinAppleCapabilityCatalog.healthAuthorizationAvailability(
            healthDataAvailable: true, applicationContext: "application",
            readUsageDescriptionPresent: read, writeUsageDescriptionPresent: write)
        let requirements = [
            "NSHealthShareUsageDescription": read ? "present" : "missing",
            "NSHealthUpdateUsageDescription": write ? "present" : "missing",
            "usageDescriptionsForExplicitTypeSets": "evaluatedPerRequest"
        ]
        HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(
            to: &entry, requirements: requirements, appBundle: true)
        #expect(entry.runtimeAvailability == expected)
        #expect(requirements["NSHealthShareUsageDescription"] == (read ? "present" : "missing"))
        #expect(requirements["NSHealthUpdateUsageDescription"] == (write ? "present" : "missing"))
        #expect(requirements["usageDescriptionsForExplicitTypeSets"] == "evaluatedPerRequest")
    }

    @Test(arguments: ["extension", "other"])
    func authorizationCannotBePresentedOutsideTheApplication(context: String) throws {
        var entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "health.request_authorization"))
        entry.runtimeAvailability = HanlinAppleCapabilityCatalog.healthAuthorizationAvailability(
            healthDataAvailable: true, applicationContext: context,
            readUsageDescriptionPresent: true, writeUsageDescriptionPresent: false)
        HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(to: &entry,
            requirements: ["NSHealthShareUsageDescription": "present", "NSHealthUpdateUsageDescription": "missing"],
            appBundle: context == "extension")
        #expect(entry.runtimeAvailability == "unavailable")
    }

    @Test
    func unsupportedPlatformAndAbsentHardwareAreNeverPromoted() throws {
        var entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "health.request_authorization"))
        let requirements = ["NSHealthShareUsageDescription": "present", "NSHealthUpdateUsageDescription": "present"]
        entry.runtimeAvailability = "unsupported"
        HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(to: &entry,
            requirements: requirements, appBundle: true)
        #expect(entry.runtimeAvailability == "unsupported")
        entry.runtimeAvailability = HanlinAppleCapabilityCatalog.healthAuthorizationAvailability(
            healthDataAvailable: false, applicationContext: "application",
            readUsageDescriptionPresent: true, writeUsageDescriptionPresent: true)
        HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(to: &entry,
            requirements: requirements, appBundle: true)
        #expect(entry.runtimeAvailability == "unavailable")
    }

    @Test
    func exceptionDoesNotExemptOtherHealthOrOtherFamilyRequirements() throws {
        var authorization = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "health.request_authorization"))
        authorization.usageDescriptions.append("AdditionalHostRequirement")
        authorization.runtimeAvailability = "unknown"
        HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(to: &authorization,
            requirements: ["NSHealthShareUsageDescription": "present",
                           "NSHealthUpdateUsageDescription": "missing", "AdditionalHostRequirement": "missing"],
            appBundle: true)
        #expect(authorization.runtimeAvailability == "unavailable")

        var other = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "contacts.request_access"))
        other.runtimeAvailability = "unknown"
        let requirements = Dictionary(uniqueKeysWithValues: other.usageDescriptions.map { ($0, "missing") })
        #expect(HanlinAppleCapabilityCatalog.applyUsageDescriptionAvailability(
            to: &other, requirements: requirements, appBundle: true))
        #expect(other.runtimeAvailability == "unavailable")
    }
}
