import Foundation
import Testing
import HanlinPlatformContracts

@Suite("Package version numeric prerelease ordering")
struct HanlinPackageVersionNumericPrereleaseTests {
    @Test(arguments: ["growing-width", "same-width", "uint64-boundary"])
    func numericPrereleasesOrderWithoutMachineIntegerLimit(_ fixture: String) throws {
        let pairs: [String: (lower: String, upper: String)] = [
            "growing-width": (
                "1.2.3-99999999999999999999",
                "1.2.3-100000000000000000000"
            ),
            "same-width": (
                "1.2.3-18446744073709551616",
                "1.2.3-18446744073709551617"
            ),
            "uint64-boundary": (
                "1.2.3-18446744073709551615",
                "1.2.3-18446744073709551616"
            )
        ]
        let pair = try #require(pairs[fixture])
        let lower = try HanlinPackageVersion(validating: pair.lower)
        let upper = try HanlinPackageVersion(validating: pair.upper)

        #expect(lower.rawValue.utf8.elementsEqual(pair.lower.utf8))
        #expect(upper.rawValue.utf8.elementsEqual(pair.upper.utf8))
        #expect(lower < upper)
        #expect(!(upper < lower))
        #expect([upper, lower].sorted() == [lower, upper])

        let decoded = try JSONDecoder().decode(
            HanlinPackageVersion.self, from: JSONEncoder().encode(lower)
        )
        #expect(decoded == lower)
        #expect(decoded < upper)
    }

    @Test(arguments: ["-preview", "0preview"])
    func oversizedNumericIdentifiersPrecedeNonnumericIdentifiers(_ identifier: String) throws {
        let numeric = try HanlinPackageVersion(validating: "1.2.3-18446744073709551616")
        let nonnumeric = try HanlinPackageVersion(validating: "1.2.3-\(identifier)")

        #expect(numeric < nonnumeric)
        #expect(!(nonnumeric < numeric))
        #expect([nonnumeric, numeric].sorted() == [numeric, nonnumeric])
    }

    @Test
    func hostRangeAcceptsIncreasingOversizedPrereleases() throws {
        let lower = try HanlinPackageVersion(validating: "1.2.3-99999999999999999999")
        let upper = try HanlinPackageVersion(validating: "1.2.3-100000000000000000000")
        let below = try HanlinPackageVersion(validating: "1.2.3-18446744073709551615")
        let above = try HanlinPackageVersion(validating: "1.2.3-100000000000000000001")
        let range = try HanlinHostVersionRange(minimum: lower, maximum: upper)

        #expect(range.contains(lower))
        #expect(range.contains(upper))
        #expect(!range.contains(below))
        #expect(!range.contains(above))
        #expect(throws: HanlinContractError.self) {
            try HanlinHostVersionRange(minimum: upper, maximum: lower)
        }

        let decoded = try JSONDecoder().decode(
            HanlinHostVersionRange.self, from: JSONEncoder().encode(range)
        )
        #expect(decoded == range)
        #expect(decoded.contains(lower))
        #expect(decoded.contains(upper))
        #expect(!decoded.contains(below))
        #expect(!decoded.contains(above))
    }

    @Test
    func laterIdentifiersAndBuildMetadataKeepTheirOrdering() throws {
        let lower = try HanlinPackageVersion(validating: "1.2.3-rc.99999999999999999999")
        let upper = try HanlinPackageVersion(validating: "1.2.3-rc.100000000000000000000")
        #expect(lower < upper)
        #expect(!(upper < lower))

        // The repository's total order deliberately uses build metadata to
        // break otherwise equal versions; this existing policy is retained.
        let buildOne = try HanlinPackageVersion(validating: "1.2.3-100000000000000000000+build.1")
        let buildTwo = try HanlinPackageVersion(validating: "1.2.3-100000000000000000000+build.2")
        #expect(buildOne < buildTwo)
        #expect(!(buildTwo < buildOne))
    }
}
