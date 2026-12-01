#if os(iOS)
import Foundation
import Testing
import HanlinScriptDeviceServices

/// Run only in the admitted, entitled original iOS Host with pre-existing
/// authorized fixture records. This suite neither seeds data nor prompts. An
/// ordinary package run leaves this real-store gate NOT_RUN, never a fixture pass.
@Suite("Shared Health admitted real-store fixture", .serialized,
       .enabled(if: ProcessInfo.processInfo.environment["HANLIN_HEALTH_REAL_STORE"] == "1"))
struct HanlinAppleHealthStoreIntegrationTests {
    private func fixture() throws -> (HanlinHealthRequest, Set<String>) {
        let environment = ProcessInfo.processInfo.environment
        let json = try #require(environment["HANLIN_HEALTH_FIXTURE_QUERY_JSON"])
        let request = try HanlinHealthRequest.decode(json)
        #expect(request.operation == .querySamples)
        guard request.operation == .querySamples else { throw HanlinAppleHealthError.invalidRequest("read_only_fixture_required") }
        let values = try #require(environment["HANLIN_HEALTH_FIXTURE_SAMPLE_IDS"])
        let rawIDs = values.split(separator: ",").map(String.init)
        let ids = Set(rawIDs.compactMap { UUID(uuidString: $0)?.uuidString })
        guard !ids.isEmpty, ids.count == Set(rawIDs.map { $0.uppercased() }).count else {
            throw HanlinAppleHealthError.invalidRequest("actual_fixture_ids_required")
        }
        return (request, ids)
    }

    @Test func actualAuthorizedSamplesRetainIdentityDatesUnitsAndSource() async throws {
        let (request, expectedIDs) = try fixture()
        let response = try await HanlinAppleHealthService.shared.execute(request)
        #expect(response.readAuthorization == "notDisclosed")
        #expect(expectedIDs.isSubset(of: Set(response.samples.map(\.id))))
        for sample in response.samples where expectedIDs.contains(sample.id) {
            #expect(sample.typeIdentifier == request.typeIdentifier)
            #expect(!sample.sourceRevision.source.bundleIdentifier.isEmpty)
            #expect(sample.startDate.timestampSecondsSince1970 <= sample.endDate.timestampSecondsSince1970)
            if sample.kind == .quantity { #expect(sample.quantity != nil) }
        }
    }

    @Test func actualNativeAnchorContinuesWithoutReplayingUnchangedFixtureRecords() async throws {
        let fixture = try fixture()
        var request = fixture.0
        let expectedIDs = fixture.1
        request.operation = .queryChanges; request.query?.sort = nil
        let first = try await HanlinAppleHealthService.shared.execute(request)
        let anchor = try #require(first.anchor)
        request.anchor = anchor
        let next = try await HanlinAppleHealthService.shared.execute(request)
        let firstFixtureIDs = Set(first.samples.map(\.id)).intersection(expectedIDs)
        #expect(!firstFixtureIDs.isEmpty)
        #expect(Set(next.samples.map(\.id)).isDisjoint(with: firstFixtureIDs))
        #expect(next.anchor != nil && next.readAuthorization == "notDisclosed")
    }
}
#endif
