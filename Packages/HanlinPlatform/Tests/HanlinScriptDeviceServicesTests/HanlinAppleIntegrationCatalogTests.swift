import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Integrated original Apple API catalog")
struct HanlinAppleIntegrationCatalogTests {
    @Test func nativeFamiliesAreDiscoverableWithoutHostExposureClaims() throws {
        let expected = Set(HanlinMusicOperation.allCases.map { "music." + $0.rawValue } +
            HanlinShazamOperation.allCases.map { "shazam." + $0.rawValue } +
            ["image.capabilities", "image.metadata", "image.render", "image.generate_qr", "music_understanding.capabilities", "music_understanding.analyze"])
        let operations = HanlinAppleCapabilityCatalog.operations
        #expect(Set(operations.map(\.operationID)).count == operations.count)
        for identifier in expected {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: identifier))
            #expect(descriptor.implementationStatus == "implemented")
            #expect(descriptor.exposure["agent"] == "notExposed")
            #expect(descriptor.exposure["expo"] == "notExposed")
            #expect(descriptor.verification["device"] == "NOT_RUN")
        }
    }

    @Test func originalGeneratorExportsTheActualIntegratedSchemas() throws {
        let types = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(types.contains("\"image.render\""))
        #expect(types.contains("\"music.catalog_search\""))
        #expect(types.contains("\"shazam.match_audio\""))
        #expect(!types.contains(": any"))
        // A caller-selected evidence path allows the original generated output
        // to be checked by the existing TypeScript compiler and real consumers.
        if let destination = ProcessInfo.processInfo.environment["HANLIN_APPLE_DECLARATION_OUTPUT"] {
            try types.write(to: URL(fileURLWithPath: destination), atomically: true, encoding: .utf8)
        }
    }
}
