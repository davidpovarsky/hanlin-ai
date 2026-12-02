#if HANLIN_A2UI_POC
import A2UICore
import A2UISwiftUI
import BasicCatalog
import BasicCatalogSwiftUI
import Foundation
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI
import Testing
@testable import HanlinA2UI

/// Literal test data and an original ComponentImplementation, not an alternate processor or form
/// store. The public-consumer tests feed these same frames through their existing engine fixture.
@MainActor
enum A2UICatalogConfigurationFixture {
    static let reference = PresentationReference("test.host-fields", version: 1)
    static let catalogID = "https://example.test/a2ui/host-fields/v1"
    static let componentName = "HostCatalogField"
    static let surfaceID = "host-form"

    static func component(
        named name: String = componentName,
        onBuild: @escaping @MainActor (Node) -> Void = { _ in }
    ) throws -> ComponentImplementation {
        let quotedName = String(decoding: try JSONEncoder().encode(name), as: UTF8.self)
        let api = AnyComponentAPI(name: name, schema: try .init(instance: """
        {
          "type":"object",
          "properties":{
            "id":{"type":"string","maxLength":128},
            "component":{"const":\(quotedName)},
            "label":{"type":"string"},
            "value":{"anyOf":[
              {"type":"string"},
              {"type":"object","properties":{"@path":{"type":"string"}},
               "required":["@path"],"additionalProperties":false}
            ]}
          },
          "required":["component","label","value"],
          "additionalProperties":false
        }
        """))
        return ComponentImplementation(api: api) { node in
            onBuild(node)
            return A2UITextField(node: node)
        }
    }

    static func configuration(
        onBuild: @escaping @MainActor (Node) -> Void = { _ in }
    ) throws -> HanlinA2UICatalogConfiguration {
        let implementation = try component(onBuild: onBuild)
        let installed = try HanlinA2UICatalogExtension(
            reference: reference, catalogID: catalogID, components: [implementation]
        )
        return try HanlinA2UICatalogConfiguration(extensions: [installed])
    }

    static let frames = [
        #"{"version":"1.0","createSurface":{"surfaceId":"host-form","catalogId":"https://example.test/a2ui/host-fields/v1"}}"#,
        #"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/","value":{"name":"Initial"}}}"#,
        #"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"HostCatalogField","label":"Host field","value":{"@path":"/name"}}]}}"#
    ]

    static func parts(message: UUID = UUID(), part: UUID = UUID()) throws -> [HanlinChatStructuredPart] {
        try frames.enumerated().map { index, json in
            try .init(messageID: message, partID: part, sequence: UInt64(index),
                      payload: .a2uiMessage(protocolVersion: "1.0", json: Data(json.utf8)))
        }
    }
}

@MainActor
private final class A2UICatalogTestSink: HanlinA2UIResultEventSink {
    private(set) var events: [RendererToAgentMessage] = []
    func receive(_ event: RendererToAgentMessage, for key: HanlinA2UIResultKey) {
        events.append(event)
    }
}

@Suite("Original A2UI catalog configuration", .serialized)
@MainActor
struct HanlinA2UICatalogConfigurationTests {
    private typealias Fixture = A2UICatalogConfigurationFixture
    private typealias Failure = HanlinA2UICatalogConfigurationError

    @Test func originalNamedEntryPointsAndPlatformCatalogsRemainAvailable() throws {
        let inspect = HanlinA2UIIngress.inspect(_:)
        let makeSession = HanlinA2UISession.init(presentation:onEvent:)
        let session = makeSession(.live, { _ in })
        defer { session.close() }
        let basic = #"{"version":"1.0","createSurface":{"surfaceId":"legacy","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}"#
        let inspected = try inspect(Data(basic.utf8))
        #expect(inspected.surfaceID == "legacy")
        try session.receive(basic).get()
        #expect(session.catalogConfiguration.extensionReferences.isEmpty)

        let store = HanlinA2UIResultStore()
        defer { store.discardAll() }
        let sink = A2UICatalogTestSink()
        let legacyTool = store.register(runID:resultID:callID:presentation:sink:)
        let legacyModel = store.registerModelPart(runID:messageID:partID:presentation:sink:)
        #expect(legacyTool(UUID(), UUID(), "original", .live, sink) != nil)
        #expect(legacyModel(UUID(), UUID(), UUID(), .history, sink) != nil)

        let standard = HanlinA2UICatalogConfiguration.standard
        #expect(standard.catalogIDs == [HanlinA2UIIngress.catalogID, HanlinA2UIIngress.mediaCatalogID])
        for language in ["en", "he"] {
            let catalogs = standard.nativeCatalogs(locale: Locale(identifier: language))
            #if os(iOS)
            #expect(catalogs.map(\.id) == standard.catalogIDs)
            #expect(catalogs[1].components["ImageGallery"] != nil)
            #else
            #expect(catalogs.map(\.id) == [HanlinA2UIIngress.catalogID])
            #endif
            #expect(catalogs[0].components.keys.sorted()
                == BasicCatalog.makeCatalog(version: .v10).components.keys.sorted())
            #expect(catalogs[0].functions.keys.sorted()
                == BasicCatalog.makeCatalog(version: .v10).functions.keys.sorted())
        }
    }

    @Test func invalidHostInputsFailBeforeOriginalCatalogDictionaryConstruction() throws {
        let implementation = try Fixture.component()
        #expect(throws: Failure.invalidReference) {
            try HanlinA2UICatalogExtension(reference: .init(" "), catalogID: Fixture.catalogID,
                                          components: [implementation])
        }
        #expect(throws: Failure.invalidReference) {
            try HanlinA2UICatalogExtension(reference: .init("host", version: 0), catalogID: Fixture.catalogID,
                                          components: [implementation])
        }
        #expect(throws: Failure.invalidCatalogID) {
            try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: " \(Fixture.catalogID)",
                                          components: [implementation])
        }
        for reserved in [HanlinA2UIIngress.catalogID, HanlinA2UIIngress.mediaCatalogID] {
            #expect(throws: Failure.reservedCatalogID) {
                try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: reserved,
                                              components: [implementation])
            }
        }
        #expect(throws: Failure.emptyCatalog) {
            try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: Fixture.catalogID, components: [])
        }
        for invalid in ["", " HostField", "Placeholder"] {
            let component = try Fixture.component(named: invalid)
            #expect(throws: Failure.invalidComponentName) {
                try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: Fixture.catalogID,
                                              components: [component])
            }
        }
        #expect(throws: Failure.duplicateComponentName) {
            try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: Fixture.catalogID,
                                          components: [implementation, implementation])
        }
    }

    @Test func referencesCatalogIDsAndCrossCatalogTypesCannotShadowInstalledComponents() throws {
        let first = try HanlinA2UICatalogExtension(reference: Fixture.reference, catalogID: Fixture.catalogID,
                                                 components: [Fixture.component()])
        let otherComponent = try Fixture.component(named: "AnotherHostField")
        let sameID = try HanlinA2UICatalogExtension(reference: .init("another"), catalogID: Fixture.catalogID,
                                                  components: [otherComponent])
        #expect(throws: Failure.duplicateCatalogID) {
            try HanlinA2UICatalogConfiguration(extensions: [first, sameID])
        }
        let sameReference = try HanlinA2UICatalogExtension(reference: Fixture.reference,
            catalogID: "https://example.test/a2ui/other/v1", components: [otherComponent])
        #expect(throws: Failure.duplicateReference) {
            try HanlinA2UICatalogConfiguration(extensions: [first, sameReference])
        }
        let sameType = try HanlinA2UICatalogExtension(reference: .init("another"),
            catalogID: "https://example.test/a2ui/other/v1", components: [Fixture.component()])
        #expect(throws: Failure.duplicateComponentName) {
            try HanlinA2UICatalogConfiguration(extensions: [first, sameType])
        }
        for reservedType in ["Text", "ImageGallery"] {
            let component = try Fixture.component(named: reservedType)
            let shadow = try HanlinA2UICatalogExtension(reference: Fixture.reference,
                catalogID: Fixture.catalogID, components: [component])
            #expect(throws: Failure.duplicateComponentName) {
                try HanlinA2UICatalogConfiguration(extensions: [shadow])
            }
        }
        let nextVersion = try HanlinA2UICatalogExtension(reference: .init(Fixture.reference.id, version: 2),
            catalogID: "https://example.test/a2ui/host-fields/v2", components: [otherComponent])
        let configuration = try HanlinA2UICatalogConfiguration(extensions: [nextVersion, first])
        #expect(configuration.extensionReferences == [Fixture.reference, nextVersion.reference])
    }

    @Test func actualProcessorAndNativeSurfaceUseTheSameSchemaBuilderAndBinding() throws {
        var builtNodes: [String] = []
        let configuration = try Fixture.configuration { node in builtNodes.append(node.id) }
        let session = HanlinA2UISession(catalogs: configuration, onEvent: { _ in })
        let standard = HanlinA2UISession(onEvent: { _ in })
        defer { session.close(); standard.close() }
        for frame in Fixture.frames { try session.receive(frame).get() }
        try session.validateCompleteGraphs()
        guard case .failure(let rejected) = standard.receive(Fixture.frames[0]) else {
            Issue.record("The standard session admitted a host catalog."); return
        }
        #expect(rejected.failure == .unsupportedCatalog && standard.surfaceIDs.isEmpty)

        let model = try #require(session.surface(Fixture.surfaceID))
        let node = try #require(model.rootNode)
        let identity = node.identity
        let surface = Surface(viewModel: model, catalogs: configuration.nativeCatalogs(locale: Locale(identifier: "he")))
        #expect(Surface.implementation(for: node, using: surface.catalogs)?.name == Fixture.componentName)
        #expect(Surface.render(node: node, using: surface.catalogs) != nil)
        #expect(builtNodes == ["root"])
        A2UITextField(node: node).valueBinding.wrappedValue = "טקסט מקומי"
        #expect(node.string(for: "value") == "טקסט מקומי")
        try session.receive(#"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/name","value":"Updated"}}"#).get()
        #expect(node.identity == identity && node.string(for: "value") == "Updated")

        let invalid = session.receive(#"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"HostCatalogField","label":"Invalid","value":42}]}}"#)
        guard case .failure(let schemaFailure) = invalid else {
            Issue.record("The original processor ignored the installed component schema."); return
        }
        #expect(schemaFailure.failure == .sdkValidation)
        #expect(schemaFailure.surfaceID == Fixture.surfaceID)
        #if DEBUG
        #expect(session.sdkProcessorForLifecycleTests.outboundListener == nil)
        #endif
    }

    @Test func capabilitySerializationContainsOnlyOriginalInstalledSchemasAndLocalIndex() throws {
        let configuration = try Fixture.configuration()
        let data = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        let decoded = try JSONSerialization.jsonObject(with: data)
        let root = try #require(decoded as? [String: Any])
        let v10 = try #require(root["1.0"] as? [String: Any])
        let ids = try #require(v10["supportedCatalogIds"] as? [String])
        #expect(ids == configuration.catalogIDs.sorted())
        let inline = try #require(v10["inlineCatalogs"] as? [[String: Any]])
        let custom = try #require(inline.first { $0["catalogId"] as? String == Fixture.catalogID })
        let components = try #require(custom["components"] as? [String: Any])
        let functions = try #require(custom["functions"] as? [String: Any])
        #expect(components.keys.sorted() == [Fixture.componentName])
        #expect(functions.keys.sorted() == ["@index"])
        #expect(custom["theme"] == nil)

        let standard = try HanlinA2UICatalogConfiguration.standard.rendererCapabilitiesJSON()
        let standardDecoded = try JSONSerialization.jsonObject(with: standard)
        let standardRoot = try #require(standardDecoded as? [String: Any])
        let standardV10 = try #require(standardRoot["1.0"] as? [String: Any])
        #expect(standardV10["supportedCatalogIds"] as? [String]
            == HanlinA2UICatalogConfiguration.standard.catalogIDs.sorted())
        #expect(standardV10["inlineCatalogs"] == nil)
    }

    @Test func configuredIngressRetainsOriginalSizeSurfaceAndSealedLifetimeGuards() throws {
        let configuration = try Fixture.configuration()
        let inspected = try HanlinA2UIIngress.inspect(Data(Fixture.frames[0].utf8), catalogs: configuration)
        #expect(inspected.surfaceID == Fixture.surfaceID)
        #expect(throws: HanlinA2UIIngress.Rejection(.unsupportedCatalog)) {
            try HanlinA2UIIngress.inspect(Data(Fixture.frames[0].utf8))
        }
        let oversized = Data(repeating: 32, count: HanlinA2UIIngress.maximumMessageBytes + 1)
        #expect(throws: HanlinA2UIIngress.Rejection(.messageTooLarge)) {
            try HanlinA2UIIngress.inspect(oversized, catalogs: configuration)
        }
        let session = HanlinA2UISession(catalogs: configuration, onEvent: { _ in })
        defer { session.close() }
        for index in 0..<HanlinA2UISession.maximumSurfaces {
            let frame = Fixture.frames[0].replacingOccurrences(of: Fixture.surfaceID, with: "owned-\(index)")
            try session.receive(frame).get()
        }
        guard case .failure(let limit) = session.receive(Fixture.frames[0]) else {
            Issue.record("A configured session exceeded the original surface bound."); return
        }
        #expect(limit.failure == .surfaceLimit && limit.surfaceID == nil)
        #expect(session.surfaceIDs.count == HanlinA2UISession.maximumSurfaces)
        session.seal()
        guard case .failure(let sealed) = session.receive(Fixture.frames[0]) else {
            Issue.record("A catalog configuration reopened sealed input."); return
        }
        #expect(sealed.failure == .inputSealed)
    }

    @Test func originalStoreReplacementRetainsCatalogAndRetiresWireIdentity() throws {
        let configuration = try Fixture.configuration()
        let store = HanlinA2UIResultStore()
        let sink = A2UICatalogTestSink()
        defer { store.discardAll() }
        let run = UUID(), result = UUID()
        let original = try #require(store.register(runID: run, resultID: result, callID: "first",
                                                   catalogs: configuration, sink: sink))
        for (index, frame) in Fixture.frames.enumerated() {
            try store.receive(frame, sequence: UInt64(index), for: original.key).get()
        }
        let replacement = try #require(store.replace(original.key, callID: "next", sink: sink))
        #expect(original.isClosed && replacement.key.generation != original.key.generation)
        for (index, frame) in Fixture.frames.enumerated() {
            try store.receive(frame, sequence: UInt64(index), for: replacement.key).get()
        }
        #expect(replacement.surface(Fixture.surfaceID)?.rootNode?.type == Fixture.componentName)
        let deleted = #"{"version":"1.0","deleteSurface":{"surfaceId":"host-form"}}"#
        try store.receive(deleted, sequence: 3, for: replacement.key).get()
        guard case .failure(let retired) = store.receive(Fixture.frames[0], sequence: 4, for: replacement.key) else {
            Issue.record("Configured FrameLifetime allowed a retired wire identity to reappear."); return
        }
        #expect(retired == .retiredSurfaceID)
        #expect(replacement.surfaceIDs.isEmpty)
        #expect(store.seal(replacement.key))
        #expect(store.replace(replacement.key, callID: "sealed", sink: sink) == nil)

        let model = try #require(store.registerModelPart(runID: UUID(), messageID: UUID(), partID: UUID(),
            presentation: .history, catalogs: configuration, sink: sink))
        for (index, frame) in Fixture.frames.enumerated() {
            try store.receive(frame, sequence: UInt64(index), for: model.key).get()
        }
        #expect(store.seal(model.key))
        #expect(model.isReadOnly && model.surface(Fixture.surfaceID)?.rootNode?.type == Fixture.componentName)
        #expect(sink.events.isEmpty)
    }
    @Test func explicitNodeCatalogsMixOriginalBasicAndCustomWithoutBroadeningAdmission() throws {
        var builtNodes: [String] = []
        let configuration = try Fixture.configuration { node in builtNodes.append(node.id) }
        let session = HanlinA2UISession(catalogs: configuration, onEvent: { _ in })
        defer { session.close() }
        let frames = [
            #"{"version":"1.0","createSurface":{"surfaceId":"mixed","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}"#,
            #"{"version":"1.0","updateDataModel":{"surfaceId":"mixed","path":"/","value":{"name":"Initial"}}}"#,
            #"{"version":"1.0","updateComponents":{"surfaceId":"mixed","components":[{"id":"root","component":"Column","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","children":["field","label"]},{"id":"field","component":"HostCatalogField","@catalogId":"https://example.test/a2ui/host-fields/v1","label":"Host field","value":{"@path":"/name"}},{"id":"label","component":"Text","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","text":{"@path":"/name"}}]}}"#
        ]
        for frame in frames { try session.receive(frame).get() }
        try session.validateCompleteGraphs()
        let model = try #require(session.surface("mixed"))
        let root = try #require(model.rootNode)
        let children = root.children(for: "children")
        let field = try #require(children.first { $0.id == "field" })
        let label = try #require(children.first { $0.id == "label" })
        #expect(root.catalogID == HanlinA2UIIngress.catalogID)
        #expect(field.catalogID == Fixture.catalogID)
        #expect(label.catalogID == HanlinA2UIIngress.catalogID)
        let surface = Surface(viewModel: model, catalogs: configuration.nativeCatalogs(locale: Locale(identifier: "he")))
        #expect(Surface.implementation(for: root, using: surface.catalogs)?.name == "Column")
        #expect(Surface.implementation(for: label, using: surface.catalogs)?.name == "Text")
        #expect(Surface.render(node: field, using: surface.catalogs) != nil)
        #expect(builtNodes == ["field"])
        A2UITextField(node: field).valueBinding.wrappedValue = "ערך משותף"
        #expect(field.string(for: "value") == "ערך משותף")
        #expect(label.string(for: "text") == "ערך משותף")

        // A type installed elsewhere must not bypass the original processor's exact catalog.
        let mismatched = session.receive(#"{"version":"1.0","updateComponents":{"surfaceId":"mixed","components":[{"id":"mismatched","component":"HostCatalogField","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","label":"Wrong catalog","value":"Must reject"}]}}"#)
        guard case .failure(let rejected) = mismatched else {
            Issue.record("A per-node catalog admitted another catalog's component through native fallback."); return
        }
        #expect(rejected.failure == .sdkValidation)
        #expect(model.componentsModel.components["mismatched"] == nil)
    }

    @Test func independentConfiguredSessionsKeepIdenticalWireAndBindingIDsIsolated() throws {
        let firstConfiguration = try Fixture.configuration()
        let secondCatalogID = "https://example.test/a2ui/other-fields/v1"
        let secondName = "OtherHostCatalogField"
        let secondImplementation = try Fixture.component(named: secondName)
        let secondExtension = try HanlinA2UICatalogExtension(
            reference: .init("test.other-fields", version: 1),
            catalogID: secondCatalogID, components: [secondImplementation]
        )
        let secondConfiguration = try HanlinA2UICatalogConfiguration(extensions: [secondExtension])
        let first = HanlinA2UISession(catalogs: firstConfiguration, onEvent: { _ in })
        let second = HanlinA2UISession(catalogs: secondConfiguration, onEvent: { _ in })
        defer { first.close(); second.close() }
        let secondFrames = [
            #"{"version":"1.0","createSurface":{"surfaceId":"host-form","catalogId":"https://example.test/a2ui/other-fields/v1"}}"#,
            #"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/","value":{"name":"Second"}}}"#,
            #"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"OtherHostCatalogField","label":"Second field","value":{"@path":"/name"}}]}}"#
        ]
        for frame in Fixture.frames { try first.receive(frame).get() }
        for frame in secondFrames { try second.receive(frame).get() }
        try first.validateCompleteGraphs()
        try second.validateCompleteGraphs()
        let firstModel = try #require(first.surface(Fixture.surfaceID))
        let secondModel = try #require(second.surface(Fixture.surfaceID))
        let firstNode = try #require(firstModel.rootNode)
        let secondNode = try #require(secondModel.rootNode)
        #expect(firstNode.id == secondNode.id && firstNode.identity != secondNode.identity)
        let firstSurface = Surface(viewModel: firstModel,
            catalogs: firstConfiguration.nativeCatalogs(locale: Locale(identifier: "en")))
        let secondSurface = Surface(viewModel: secondModel,
            catalogs: secondConfiguration.nativeCatalogs(locale: Locale(identifier: "he")))
        #expect(Surface.implementation(for: firstNode, using: firstSurface.catalogs)?.name == Fixture.componentName)
        #expect(Surface.implementation(for: secondNode, using: secondSurface.catalogs)?.name == secondName)
        A2UITextField(node: firstNode).valueBinding.wrappedValue = "ראשון"
        #expect(firstNode.string(for: "value") == "ראשון")
        #expect(secondNode.string(for: "value") == "Second")
        try second.receive(#"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/name","value":"Second updated"}}"#).get()
        #expect(firstNode.string(for: "value") == "ראשון")
        #expect(secondNode.string(for: "value") == "Second updated")

        guard case .failure(let firstRejection) = first.receive(secondFrames[0]),
              case .failure(let secondRejection) = second.receive(Fixture.frames[0]) else {
            Issue.record("An independently configured session admitted another session's installed catalog."); return
        }
        #expect(firstRejection.failure == .unsupportedCatalog)
        #expect(secondRejection.failure == .unsupportedCatalog)
        first.close()
        #expect(first.isClosed && !second.isClosed)
        try second.receive(#"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/name","value":"Still live"}}"#).get()
        #expect(second.surface(Fixture.surfaceID)?.rootNode?.string(for: "value") == "Still live")
    }

}
#endif
