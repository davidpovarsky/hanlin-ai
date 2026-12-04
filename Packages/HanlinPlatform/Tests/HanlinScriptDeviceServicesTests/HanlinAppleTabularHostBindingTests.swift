import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original tabular Host resource binding")
struct HanlinAppleTabularHostBindingTests {
    private let inline = #"{"csvBase64":"aWQKMQo="}"#

    @Test(arguments: [false, true], [false, true])
    func joinBindsOnlyExternalSidesInNativeOrder(_ externalLeft: Bool, _ externalRight: Bool) throws {
        let left = externalLeft ? "{}" : inline
        let right = externalRight ? "{}" : inline
        let count = (externalLeft ? 1 : 0) + (externalRight ? 1 : 0)
        let binding = try HanlinAppleTabularHostRequest.decode(operationID: "tabular.join",
            parametersJSON: "{\"input\":\(left),\"right\":\(right),\"join\":{\"leftColumn\":\"id\",\"rightColumn\":\"id\",\"kind\":\"inner\"}}",
            inputCount: count)
        #expect(binding.request.operation == .join)
        #expect(binding.inputIndex == (externalLeft ? 0 : nil))
        #expect(binding.rightInputIndex == (externalRight ? (externalLeft ? 1 : 0) : nil))
        #expect(binding.request.input?.csvBase64 == (externalLeft ? nil : "aWQKMQo="))
        #expect(binding.request.right?.csvBase64 == (externalRight ? nil : "aWQKMQo="))
    }

    @Test(arguments: [false, true])
    func oneInputAndCSVOptionsRetainExplicitFalse(_ external: Bool) throws {
        let source = external ? #"{"csvOptions":{"hasHeaderRow":false,"delimiter":";"}}"# : inline
        let binding = try HanlinAppleTabularHostRequest.decode(operationID: "tabular.inspect",
            parametersJSON: "{\"input\":\(source)}", inputCount: external ? 1 : 0)
        #expect(binding.inputIndex == (external ? 0 : nil))
        #expect(binding.rightInputIndex == nil)
        if external {
            #expect(binding.request.input?.csvOptions?.hasHeaderRow == false)
            #expect(binding.request.input?.csvOptions?.delimiter == ";")
        }
    }

    @Test(arguments: [
        (#"{"input":{}}"#, 0),
        (#"{"input":{}}"#, 2),
        (#"{"input":{"csvBase64":"aWQKMQo="}}"#, 1),
        (#"{"input":{"url":"file:///tmp/private.csv"}}"#, 1),
        (#"{"input":{"path":"/tmp/private.csv"}}"#, 1),
        (#"{"input":{"csvBase64":null}}"#, 1),
        (#"{"input":null}"#, 1),
        (#"{"operation":"sort","input":{}}"#, 1),
        (#"{"input":{},"right":{}}"#, 2)
    ])
    func malformedOrUnmatchedInputsCannotReadLeases(_ json: String, _ count: Int) {
        #expect(throws: (any Error).self) {
            try HanlinAppleTabularHostRequest.decode(operationID: "tabular.inspect",
                parametersJSON: json, inputCount: count)
        }
    }

    @Test
    func capabilitiesHasNoResourceSideEffectsAndStrictFamily() throws {
        let binding = try HanlinAppleTabularHostRequest.decode(operationID: "tabular.capabilities",
            parametersJSON: "{}", inputCount: 0)
        #expect(binding.inputIndex == nil && binding.rightInputIndex == nil)
        for (operation, json, count) in [
            ("tabular.capabilities", "{}", 1),
            ("tabular.capabilities", #"{"input":{}}"#, 0),
            ("tabular.unknown", "{}", 0),
            ("image.inspect", "{}", 0),
            ("tabular.inspect", #"{"input":{}}"#, -1),
            ("tabular.inspect", #"{"input":{}}"#, 3)
        ] {
            #expect(throws: (any Error).self) {
                try HanlinAppleTabularHostRequest.decode(operationID: operation,
                    parametersJSON: json, inputCount: count)
            }
        }
    }

    @Test
    func typedIntegerAndMissingValuesNeverPassThroughBinary64() throws {
        let json = #"{"input":{"table":{"columns":[{"name":"id","type":"integer","values":["-9223372036854775808","9223372036854775807",null]}]}}}"#
        let binding = try HanlinAppleTabularHostRequest.decode(operationID: "tabular.inspect",
            parametersJSON: json, inputCount: 0)
        #expect(binding.request.input?.table?.columns.first?.values ==
            ["-9223372036854775808", "9223372036854775807", nil])
        #expect(binding.inputIndex == nil)
    }
}
