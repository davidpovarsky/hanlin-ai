import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Actual shipped SDK NativeScript values protocol")
struct ActualOriginalSDKNativeValuesTests {
    typealias Snapshot = MiniAppsVisualNativeValues

    private func root() throws -> URL {
        let path = try #require(ProcessInfo.processInfo.environment["HANLIN_ACTUAL_NATIVE_VALUES_EVIDENCE"])
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private func response(_ name: String) throws -> Snapshot.Response {
        try JSONDecoder().decode(Snapshot.Response.self,
            from: Data(contentsOf: root().appendingPathComponent(name)))
    }

    private func source() throws -> String {
        try String(contentsOf: root().appendingPathComponent("actual-sdk-input.ts"), encoding: .utf8)
    }

    private func snapshot(_ name: String) throws -> Snapshot {
        let response = try response(name)
        return try #require(response.visualNativeValues)
    }

    @Test
    func originalCompilerDeclarationSnapshotIsAcceptedByTheProductionSwiftConsumer() throws {
        let source = try source()
        let original = try snapshot("actual-sdk-opening.json")
        let digest = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(digest == original.context.sourceSHA256)
        #expect(original.context.compilerVersion == "5.9.3")
        let validated = try original.validatedProperty(source: source, file: "index.ts", version: 31, engine: "nativescript")
        let property = try #require(validated)
        #expect(property.name == "width")
        #expect(property.branches.map(\.type) == ["LengthDipUnit", "LengthPxUnit", "LengthPercentUnit"])
        #expect(property.branches.allSatisfy { $0.provenance.packageName == "@nativescript/core" && $0.provenance.packageVersion == "9.1.4" })
        #expect(property.branches.last?.documentation.contains("50% is represented as 0.5") == true)
        #expect((source as NSString).substring(with: .init(location: property.start, length: property.length))
            .utf8.elementsEqual(property.expectedText.utf8))
    }

    @Test
    func actualPixelAndPercentProposalsPassTheOriginalSwiftApplyGuards() throws {
        var source = try source()
        var original = try snapshot("actual-sdk-opening.json")
        for name in ["px", "percent"] {
            let result = try response("proposal-\(name).json")
            let proposal = try #require(result.visualNativeValuesEdit)
            let value = try #require(proposal.value)
            let branchID = try #require(proposal.branchID)
            let propertyID = try #require(proposal.propertyID)
            let request = try original.editRequest(propertyID: propertyID, branchID: branchID, value: value,
                source: source, file: "index.ts", version: 31, engine: "nativescript")
            #expect(request.sourceSHA256 == original.context.sourceSHA256)
            #expect(request.manifestSHA256 == original.context.manifestSHA256)
            #expect(request.branchID == branchID)
            let accepted = try original.validatedProposal(result,
                propertyID: propertyID, branchID: branchID, value: value,
                source: source, file: "index.ts", version: 31, engine: "nativescript")
            let replacement = try #require(proposal.replacement)
            let start = try #require(proposal.start)
            let proposed = try #require(proposal.source)
            #expect(accepted.source.utf8.elementsEqual(proposed.utf8))
            #expect(accepted.caret == start + replacement.utf16.count)
            #expect(accepted.source.contains("// שלום 😀 e\u{301}\r\n"))
            #expect(accepted.source.hasSuffix("\r\nexport const tail = 42;\n"))
            source = accepted.source
            original = try snapshot("reopened-\(name).json")
            let reopened = try original.validatedProperty(source: source, file: "index.ts", version: 31, engine: "nativescript")
            let property = try #require(reopened)
            let currentID = try #require(property.opening.branchID)
            let currentBranch = try #require(property.branches.first { $0.id == currentID })
            // Branch IDs authenticate the exact source. Reopening the edited
            // source must bind the same declared type to a fresh identity.
            #expect(currentID != branchID)
            #expect(currentBranch.type == (name == "px" ? "LengthPxUnit" : "LengthPercentUnit"))
            #expect(currentBranch.provenance.packageName == "@nativescript/core")
            #expect(property.opening.value.same(as: value))
        }
    }

    @Test(arguments: ["stale-source", "wrong-selected-unit", "unknown-alternative"])
    func actualRejectedResponsesCannotBecomeSuccessfulSwiftEdits(_ name: String) throws {
        let source = try source()
        let original = try snapshot("actual-sdk-opening.json")
        let validResponse = try response("proposal-px.json")
        let valid = try #require(validResponse.visualNativeValuesEdit)
        let propertyID = try #require(valid.propertyID)
        let branchID = try #require(valid.branchID)
        let value = try #require(valid.value)
        let rejected = try response("rejected-\(name).json")
        let reason = try #require(rejected.visualNativeValuesEdit?.message)
        #expect(rejected.visualNativeValuesEdit?.status == "rejected")
        #expect(throws: Snapshot.Failure.rejected(reason)) {
            try original.validatedProposal(rejected, propertyID: propertyID, branchID: branchID, value: value,
                source: source, file: "index.ts", version: 31, engine: "nativescript")
        }
    }
}
