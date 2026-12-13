import Foundation
import HanlinPlatformContracts
import Testing

@Suite struct HanlinToolInvocationLimitsCodableTests {
    @Test(arguments: [
        "zero-timeout",
        "negative-timeout",
        "zero-output",
        "negative-output",
        "output-over-hard-cap"
    ])
    func typedDecodingRejectsBudgetsThePublicInitializerRejects(_ fixture: String) throws {
        let fixtures: [String: (timeout: Int64, output: Int)] = [
            "zero-timeout": (0, 1_048_576),
            "negative-timeout": (-1, 1_048_576),
            "zero-output": (30_000, 0),
            "negative-output": (30_000, -1),
            "output-over-hard-cap": (30_000, 8_388_609)
        ]
        let values = try #require(fixtures[fixture])
        let data = try JSONEncoder().encode(LimitsEnvelope(
            timeoutMilliseconds: values.timeout,
            maximumOutputBytes: values.output
        ))

        #expect(throws: HanlinContractError.self) {
            try JSONDecoder().decode(HanlinToolInvocationLimits.self, from: data)
        }
    }

    @Test(arguments: ["minimum-positive-values", "existing-upper-boundaries"])
    func validBoundaryBudgetsRetainTheirValuesAndWire(_ fixture: String) throws {
        let fixtures: [String: (timeout: Int64, output: Int)] = [
            "minimum-positive-values": (1, 1),
            "existing-upper-boundaries": (Int64.max, 8_388_608)
        ]
        let values = try #require(fixtures[fixture])
        let expected = try HanlinToolInvocationLimits(
            timeoutMilliseconds: values.timeout,
            maximumOutputBytes: values.output
        )
        let encoder = sortedEncoder()
        let data = try encoder.encode(LimitsEnvelope(
            timeoutMilliseconds: values.timeout,
            maximumOutputBytes: values.output
        ))
        let decoded = try JSONDecoder().decode(HanlinToolInvocationLimits.self, from: data)

        #expect(decoded == expected)
        #expect(decoded.timeoutMilliseconds == values.timeout)
        #expect(decoded.maximumOutputBytes == values.output)
        #expect(try encoder.encode(decoded) == data)
    }

    @Test func defaultBudgetEncodingRemainsStable() throws {
        let value = try HanlinToolInvocationLimits()
        #expect(value.timeoutMilliseconds == 30_000)
        #expect(value.maximumOutputBytes == 1_048_576)

        let data = try sortedEncoder().encode(value)
        let expectedWire = Data(#"{"maximumOutputBytes":1048576,"timeoutMilliseconds":30000}"#.utf8)
        #expect(data == expectedWire)
        #expect(try JSONDecoder().decode(HanlinToolInvocationLimits.self, from: expectedWire) == value)
    }

    private func sortedEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

private struct LimitsEnvelope: Encodable {
    let timeoutMilliseconds: Int64
    let maximumOutputBytes: Int
}
