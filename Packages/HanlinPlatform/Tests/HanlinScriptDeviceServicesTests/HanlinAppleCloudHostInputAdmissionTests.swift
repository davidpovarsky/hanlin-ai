import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Cloud Host input admission")
struct HanlinAppleCloudHostInputAdmissionTests {
    enum Fixture: String, CaseIterable, Sendable {
        case collections, status, fetch, query, modify, changes
        case exportAsset = "export_asset"
        case prepareShare = "prepare_share"
        case ensureZone = "ensure_zone"
        case ensureSubscription = "ensure_subscription"
        case removeSubscription = "remove_subscription"

        var operationID: String { "cloudkit." + rawValue }

        var parametersJSON: String {
            switch self {
            case .collections:
                #"{}"#
            case .status, .changes, .ensureZone, .ensureSubscription, .removeSubscription:
                #"{"collectionID":"notes"}"#
            case .fetch:
                #"{"collectionID":"notes","recordNames":["record-1"]}"#
            case .query:
                #"{"collectionID":"notes","filters":[],"sort":[],"limit":1}"#
            case .modify:
                #"{"collectionID":"notes","mutations":[{"kind":"create","recordName":"record-1","fields":{"title":{"kind":"string","value":"אב😀"}}}]}"#
            case .exportAsset:
                #"{"collectionID":"notes","recordName":"record-1","field":"asset"}"#
            case .prepareShare:
                #"{"collectionID":"notes","recordName":"record-1"}"#
            }
        }
    }

    private func invalid(_ expected: String, _ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected original Cloud rejection: \(expected)")
        } catch HanlinAppleCloudError.invalidRequest(let reason) {
            #expect(reason == expected)
        } catch {
            Issue.record("Unexpected Cloud rejection: \(error)")
        }
    }

    private func assertSelection(_ request: HanlinAppleCloudHostRequest, fixture: Fixture) {
        switch request {
        case .core(let value):
            #expect(value.operation.rawValue == fixture.rawValue)
            #expect(value.scope == .privateDatabase)
            if fixture == .modify {
                #expect(value.mutations.first?.fields["title"] == .string("אב😀"))
            }
        case .changes(let value):
            #expect(fixture == .changes)
            #expect(value.collectionID == "notes")
            #expect(value.scope == .privateDatabase)
            #expect(value.limit == 100)
        case .exportAsset(let value):
            #expect(fixture == .exportAsset)
            #expect(value.scope == .privateDatabase)
            #expect(value.field == "asset")
        case .prepareShare(let value):
            #expect(fixture == .prepareShare)
            #expect(value.recordName == "record-1")
        case .ensureZone(let value):
            #expect(fixture == .ensureZone)
            #expect(value.collectionID == "notes")
        case .ensureSubscription(let value):
            #expect(fixture == .ensureSubscription)
            #expect(value.collectionID == "notes")
        case .removeSubscription(let value):
            #expect(fixture == .removeSubscription)
            #expect(value.collectionID == "notes")
        }
    }

    @Test(arguments: [-1, 0, 1, 1_048_576, 1_048_577, Int.max])
    func sharedCountBoundaryPreservesTheOriginalCeiling(count: Int) throws {
        #expect(HanlinAppleCloudRequest.maximumRequestJSONBytes == 1_048_576)
        if (0...1_048_576).contains(count) {
            try HanlinAppleCloudRequest.validateWireByteCount(count)
        } else {
            invalid("cloud_request_size") {
                try HanlinAppleCloudRequest.validateWireByteCount(count)
            }
        }
    }

    @Test(arguments: Fixture.allCases)
    func everyHostActionRejectsOversizedMalformedJSONBeforeParsing(fixture: Fixture) {
        let malformed = String(repeating: " ", count: HanlinAppleCloudRequest.maximumRequestJSONBytes) + "{"
        invalid("cloud_request_size") {
            _ = try HanlinAppleCloudHostRequest.decode(operationID: fixture.operationID,
                                                       parametersJSON: malformed)
        }
    }

    @Test(arguments: Fixture.allCases)
    func everyHostActionAdmitsTheExactOriginalWireBoundary(fixture: Fixture) throws {
        let parameters = fixture.parametersJSON
        let padding = HanlinAppleCloudRequest.maximumRequestJSONBytes - parameters.utf8.count
        let wire = parameters + String(repeating: " ", count: padding)
        #expect(wire.utf8.count == HanlinAppleCloudRequest.maximumRequestJSONBytes)
        let request = try HanlinAppleCloudHostRequest.decode(operationID: fixture.operationID,
                                                             parametersJSON: wire)
        assertSelection(request, fixture: fixture)
    }

    @Test
    func escapedBytesCannotDisappearBeforeRawAdmission() throws {
        let plain = #"{"collectionID":"notes","recordName":"a"}"#
        let escaped = plain.replacingOccurrences(of: #""a""#, with: #""\u0061""#)
        #expect(escaped.utf8.count == plain.utf8.count + 5)
        let padding = String(repeating: " ",
                             count: HanlinAppleCloudRequest.maximumRequestJSONBytes - plain.utf8.count)
        let exact = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.prepare_share",
                                                           parametersJSON: plain + padding)
        let unpadded = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.prepare_share",
                                                              parametersJSON: escaped)
        guard case .prepareShare(let first) = exact, case .prepareShare(let second) = unpadded else {
            Issue.record("Expected the original share request decoder.")
            return
        }
        #expect(first.recordName == "a")
        #expect(second.recordName == first.recordName)
        invalid("cloud_request_size") {
            _ = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.prepare_share",
                                                       parametersJSON: escaped + padding)
        }
    }

    @Test
    func coreDecoderKeepsTheExistingRawBoundary() throws {
        let json = #"{"operation":"collections"}"#
        let exact = json + String(repeating: " ",
                                  count: HanlinAppleCloudRequest.maximumRequestJSONBytes - json.utf8.count)
        let request = try HanlinAppleCloudRequest.decode(exact)
        #expect(request.operation == .collections)
        invalid("cloud_request_size") {
            _ = try HanlinAppleCloudRequest.decode(exact + " ")
        }
    }

    @Test
    func invalidFamilyPrefixKeepsItsOriginalErrorBeforeSizeAdmission() {
        let malformed = String(repeating: "x", count: HanlinAppleCloudRequest.maximumRequestJSONBytes + 1)
        invalid("cloud_host_operation_or_parameters") {
            _ = try HanlinAppleCloudHostRequest.decode(operationID: "other.collections",
                                                       parametersJSON: malformed)
        }
    }

    @Test(arguments: ["mismatch", "unknown"])
    func originalDispatchErrorsRemainStrictBelowTheCeiling(kind: String) {
        if kind == "mismatch" {
            invalid("cloud_operation_id_mismatch") {
                _ = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.status",
                    parametersJSON: #"{"operation":"query","collectionID":"notes"}"#)
            }
        } else {
            do {
                _ = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.not_approved",
                                                           parametersJSON: "{}")
                Issue.record("Unknown Cloud action must remain unapproved.")
            } catch HanlinAppleCloudError.operationNotApproved {
                // The original dispatch error is preserved.
            } catch {
                Issue.record("Unexpected unknown-operation error: \(error)")
            }
        }
    }
}
