import Foundation
import Testing
import HanlinPlatformContracts

@Suite("Package version empty identifiers")
struct HanlinPackageVersionEmptyIdentifierTests {
    @Test(arguments: [
        "1.2.3-.alpha",
        "1.2.3-alpha.",
        "1.2.3-alpha..1",
        "1.2.3-."
    ])
    func emptyPrereleaseIdentifiersAreRejected(_ rawValue: String) throws {
        try expectRejectedVersion(rawValue)
    }

    @Test(arguments: [
        "1.2.3+.build",
        "1.2.3+build.",
        "1.2.3+build..01",
        "1.2.3+."
    ])
    func emptyBuildIdentifiersAreRejected(_ rawValue: String) throws {
        try expectRejectedVersion(rawValue)
    }

    @Test
    func validVersionsKeepTheirComponentsAndStringWire() throws {
        let fixtures: [(raw: String, prerelease: [String], build: [String])] = [
            ("1.2.3", [], []),
            (
                "1.2.3-alpha-beta.1+build-x.001",
                ["alpha-beta", "1"],
                ["build-x", "001"]
            ),
            ("1.2.3+001", [], ["001"])
        ]

        for fixture in fixtures {
            let expected = try HanlinPackageVersion(
                major: 1,
                minor: 2,
                patch: 3,
                prerelease: fixture.prerelease,
                buildMetadata: fixture.build
            )
            let parsed = try #require(HanlinPackageVersion(rawValue: fixture.raw))
            #expect(parsed == expected)
            #expect(parsed.rawValue.utf8.elementsEqual(fixture.raw.utf8))
            #expect(try HanlinPackageVersion(validating: fixture.raw) == expected)

            let scalarJSON = try JSONEncoder().encode(fixture.raw)
            let decoded = try JSONDecoder().decode(
                HanlinPackageVersion.self, from: scalarJSON
            )
            #expect(decoded == expected)
            #expect(try JSONEncoder().encode(decoded) == scalarJSON)
        }
    }

    private func expectRejectedVersion(_ rawValue: String) throws {
        #expect(HanlinPackageVersion(rawValue: rawValue) == nil)
        #expect(throws: HanlinContractError.self) {
            try HanlinPackageVersion(validating: rawValue)
        }

        let scalarJSON = try JSONEncoder().encode(rawValue)
        #expect(throws: HanlinContractError.self) {
            try JSONDecoder().decode(HanlinPackageVersion.self, from: scalarJSON)
        }
    }
}
