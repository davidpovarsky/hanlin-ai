import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import Testing

struct HanlinOpenUIPresentationMetadataTests {
    @Test func originalWidgetDeclarationKeepsItsWireContract() throws {
        let original = HanlinNativePresentationMetadata(engine: .scriptwidget,
            sourcePath: "native/panel.tsx", sourceFormat: "tsx")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(original)
        let declared = try JSONDecoder().decode(HanlinNativePresentationDeclaration.self, from: bytes)
        #expect(declared == .widget(original))
        #expect(try encoder.encode(declared) == bytes)
    }

    @Test func openUIDeclarationRetainsExplicitProfileAndResult() throws {
        let bytes = Data(#"{"contentType":"openUI","sourcePath":"native/form.openui","profileID":"hanlin.standard","profileVersion":1,"resultStateKey":"$result"}"#.utf8)
        let declared = try JSONDecoder().decode(HanlinNativePresentationDeclaration.self, from: bytes)
        #expect(declared == .openUI(.init(sourcePath: "native/form.openui",
            profileID: "hanlin.standard", profileVersion: 1, resultStateKey: "$result")))
        #expect(try JSONDecoder().decode(HanlinNativePresentationDeclaration.self,
            from: JSONEncoder().encode(declared)) == declared)
    }

    @Test func unsupportedContentTypeDoesNotBecomeAWidget() {
        let bytes = Data(#"{"contentType":"unknown","engine":"scriptwidget","sourcePath":"a.tsx","sourceFormat":"tsx"}"#.utf8)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HanlinNativePresentationDeclaration.self, from: bytes)
        }
    }

    @Test(arguments: ["", "bad\tkey", "$\nresult"])
    func invalidResultVariableIsRejected(_ key: String) {
        #expect(throws: HanlinOpenUIPresentationMetadataError.self) {
            try HanlinOpenUIPresentationMetadata(sourcePath: "native/form.openui",
                profileID: "hanlin.standard", profileVersion: 1, resultStateKey: key).validate()
        }
    }

    @Test func ordinaryFormResultKeyIsAcceptedButNullDiscriminatorIsRejected() throws {
        try HanlinOpenUIPresentationMetadata(sourcePath: "native/form.openui",
            profileID: "hanlin.standard", profileVersion: 1, resultStateKey: "contact").validate()
        let bytes = Data(#"{"contentType":null,"engine":"scriptwidget","sourcePath":"a.tsx","sourceFormat":"tsx"}"#.utf8)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HanlinNativePresentationDeclaration.self, from: bytes)
        }
    }

    @Test func unpinnedProfileIsRejected() {
        #expect(throws: HanlinOpenUIPresentationMetadataError.self) {
            try HanlinOpenUIPresentationMetadata(sourcePath: "native/form.openui",
                profileID: "hanlin.standard", profileVersion: 0, resultStateKey: "$result").validate()
        }
    }

    @Test(arguments: [Data([0xff]), Data(" \n\t".utf8)])
    func invalidUTF8AndEmptyProgramsAreRejected(_ bytes: Data) {
        #expect(throws: HanlinOpenUIPresentationMetadataError.self) {
            try HanlinOpenUIPresentationMetadata.validatedProgram(bytes)
        }
    }
}
