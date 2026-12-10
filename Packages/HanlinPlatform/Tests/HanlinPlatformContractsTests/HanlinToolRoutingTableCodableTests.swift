import Foundation
import HanlinPlatformContracts
import Testing

@Suite struct HanlinToolRoutingTableCodableTests {
    @Test(arguments: ["identical-route", "different-route"])
    func typedDecodingRejectsDuplicateAliases(_ fixture: String) throws {
        let first = try route(alias: "lookup", tool: "com.example.routing.first", revision: 1)
        let different = try route(alias: "lookup", tool: "com.example.routing.second", revision: 2)
        let fixtures = [
            "identical-route": [first, first],
            "different-route": [first, different]
        ]
        let routes = try #require(fixtures[fixture])
        let data = try JSONEncoder().encode(RoutingTableEnvelope(
            revision: HanlinCatalogRevision(7),
            routes: routes
        ))

        #expect(throws: HanlinContractError.self) {
            try JSONDecoder().decode(HanlinToolRoutingTable.self, from: data)
        }
    }

    @Test func typedDecodingUsesExistingCanonicalRouteOrder() throws {
        let alpha = try route(alias: "alpha", tool: "com.example.routing.first", revision: 3)
        let zeta = try route(alias: "zeta", tool: "com.example.routing.second", revision: 5)
        let revision = HanlinCatalogRevision(7)
        let data = try JSONEncoder().encode(RoutingTableEnvelope(
            revision: revision,
            routes: [zeta, alpha]
        ))
        let expected = try HanlinToolRoutingTable(revision: revision, routes: [zeta, alpha])
        let decoded = try JSONDecoder().decode(HanlinToolRoutingTable.self, from: data)

        #expect(decoded == expected)
        #expect(decoded.revision == revision)
        #expect(decoded.routes == [alpha, zeta])
        #expect(decoded.route(alias: "alpha") == alpha)
        #expect(decoded.route(alias: "zeta") == zeta)
        #expect(decoded.route(alias: "missing") == nil)
    }

    @Test(arguments: ["empty", "unique"])
    func canonicalTablesKeepTheirExistingWire(_ fixture: String) throws {
        let one = try route(alias: "lookup", tool: "com.example.routing.first", revision: 1)
        let fixtures: [String: (revision: HanlinCatalogRevision, routes: [HanlinToolRoute])] = [
            "empty": (HanlinCatalogRevision(0), []),
            "unique": (HanlinCatalogRevision(7), [one])
        ]
        let values = try #require(fixtures[fixture])
        let expected = try HanlinToolRoutingTable(revision: values.revision, routes: values.routes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(RoutingTableEnvelope(
            revision: values.revision,
            routes: values.routes
        ))
        let decoded = try JSONDecoder().decode(HanlinToolRoutingTable.self, from: data)

        #expect(decoded == expected)
        #expect(decoded.revision == values.revision)
        #expect(decoded.routes == values.routes)
        #expect(try encoder.encode(expected) == data)
        #expect(try encoder.encode(decoded) == data)
    }

    private func route(alias: String, tool: String, revision: UInt64) throws -> HanlinToolRoute {
        HanlinToolRoute(
            alias: alias,
            logicalToolID: HanlinLogicalToolID(
                providerInstanceID: try HanlinProviderInstanceID(validating: "native.routing.tests"),
                localToolID: try HanlinToolID(validating: tool)
            ),
            descriptorRevision: try HanlinDescriptorRevision(revision)
        )
    }
}

private struct RoutingTableEnvelope: Encodable {
    let revision: HanlinCatalogRevision
    let routes: [HanlinToolRoute]
}
