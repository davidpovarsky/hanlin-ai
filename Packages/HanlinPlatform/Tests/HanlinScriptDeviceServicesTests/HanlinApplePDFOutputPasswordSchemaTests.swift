import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("PDF output-password schema dependencies")
struct HanlinApplePDFOutputPasswordSchemaTests {
    @Test(arguments: ["outputUserPassword", "outputPermissions"])
    func outputOptionsDeclareOwnerPasswordDependency(_ option: String) throws {
        for operation in HanlinPDFOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "pdf." + operation.rawValue))
            let schema = try descriptor.requestSchemaObject()
            let properties = try #require(schema["properties"] as? [String: Any])
            let required = try #require(schema["required"] as? [String])
            #expect(!required.contains("outputOwnerPassword"))
            if properties[option] != nil {
                let dependencies = try #require(schema["dependentRequired"] as? [String: Any])
                #expect(dependencies[option] as? [String] == ["outputOwnerPassword"])
                #expect(properties["outputOwnerPassword"] != nil)
            } else {
                #expect(schema["dependentRequired"] == nil)
            }
        }

        var request = HanlinPDFOperationRequest(operation: .export)
        if option == "outputUserPassword" {
            request.outputUserPassword = "fixture-reader"
        } else {
            request.outputPermissions = 0
        }
        let withoutOwner = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("pdf_output_owner_password_required")) {
            try HanlinPDFOperationRequest.decode(withoutOwner, externalInputCount: 1)
        }

        request.outputOwnerPassword = "fixture-owner"
        let withOwner = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinPDFOperationRequest.decode(withOwner, externalInputCount: 1)
        #expect(decoded.outputOwnerPassword == "fixture-owner")
        #expect(decoded.outputUserPassword == request.outputUserPassword)
        #expect(decoded.outputPermissions == request.outputPermissions)
    }
}
