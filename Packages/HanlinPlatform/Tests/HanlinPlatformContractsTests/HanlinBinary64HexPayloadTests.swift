import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Typed binary64 hexadecimal payloads")
struct HanlinBinary64HexPayloadTests {
    @Test(arguments: ["+000000000000000", "+000000000000001"])
    func typedDecodersRejectSignedHexPayloads(_ payload: String) throws {
        let data = try JSONEncoder().encode(NumberEnvelope(value: payload))

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(HanlinValue.self, from: data)
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(HanlinJSONValue.self, from: data)
        }
        #expect(throws: HanlinContractError.self) {
            try HanlinValue.decodeCanonicalJSON(data)
        }
    }

    @Test
    func hexadecimalPayloadsPreserveExistingTypedWireAndBits() throws {
        let fixtures: [(input: String, canonical: String, bits: UInt64)] = [
            ("3FF0000000000000", "3ff0000000000000", 0x3ff0000000000000),
            ("8000000000000000", "8000000000000000", 0x8000000000000000),
            ("0000000000000001", "0000000000000001", 0x0000000000000001)
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        for fixture in fixtures {
            let data = try encoder.encode(NumberEnvelope(value: fixture.input))
            let richValue = try JSONDecoder().decode(HanlinValue.self, from: data)
            let jsonValue = try JSONDecoder().decode(HanlinJSONValue.self, from: data)
            guard case let .number(richNumber) = richValue,
                  case let .number(jsonNumber) = jsonValue else {
                Issue.record("A binary64 payload decoded as a different value case")
                return
            }
            #expect(richNumber.bitPattern == fixture.bits)
            #expect(jsonNumber.bitPattern == fixture.bits)

            let expected = try encoder.encode(NumberEnvelope(value: fixture.canonical))
            #expect(try encoder.encode(richValue) == expected)
            #expect(try encoder.encode(jsonValue) == expected)
        }
    }
}

private struct NumberEnvelope: Encodable {
    let type = "number"
    let value: String
}
