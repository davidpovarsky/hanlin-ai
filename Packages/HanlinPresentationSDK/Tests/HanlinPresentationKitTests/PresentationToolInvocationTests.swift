import Foundation
import Testing
@testable import HanlinPresentationKit

struct PresentationToolInvocationTests {
    private let identity = PresentationMessageIdentity(appID: "hanlin",
        conversationID: UUID(uuidString: "65006AE9-63D2-4A6B-BBD2-E2127211BFF3")!,
        messageID: UUID(uuidString: "E784E03C-BA45-49A6-A825-F8C5143AE9B9")!)
    private let invocationID = UUID(uuidString: "CA5E2DCF-4F82-4CBE-B0C7-99142C6A7921")!

    private var renderer: PresentationRendererGeneration {
        .init(rendererID: UUID(uuidString: "5DFF5340-F531-418C-8E5B-8766DFB59231")!,
            identity: identity, partID: "home", generation: 3)
    }

    private var wire: [String: PresentationValue] {
        ["version": .number(1), "invocationID": .string(invocationID.uuidString.lowercased()),
         "purpose": .string("query"), "statementID": .string("results"), "generation": .number(3)]
    }

    @Test func oldActionPayloadAndInitializerRemainCompatibleWithoutToolAuthority() throws {
        let legacy = #"{"identity":{"appID":"hanlin","conversationID":"65006AE9-63D2-4A6B-BBD2-E2127211BFF3","messageID":"E784E03C-BA45-49A6-A825-F8C5143AE9B9"},"partID":"home","name":"tool","parameters":{"name":"lookup","args":{"query":"שלום"}}}"#
        let decoded = try JSONDecoder().decode(PresentationAction.self, from: Data(legacy.utf8))
        let originalInitializer = PresentationAction(identity: identity, partID: "home", name: "tool",
            parameters: ["name": .string("lookup"), "args": .object(["query": .string("שלום")])])
        #expect(decoded == originalInitializer)
        #expect(decoded.toolInvocation == nil)
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any]
        #expect(encoded?["toolInvocation"] == nil)
        #expect(decoded.parameters["args"] == .object(["query": .string("שלום")]))
    }

    @Test func typedContextRetainsReceiptIdentityAndActualParentAcrossCodableRoundTrip() throws {
        let context = try PresentationToolInvocationContext(bridge: .object(wire), renderer: renderer)
        #expect(context.invocationID == invocationID)
        #expect(context.identity == identity)
        #expect(context.partID == "home")
        #expect(context.generation == 3)
        #expect(context.rendererGeneration == renderer)
        #expect(context.statementID == "results")
        #expect(context.purpose == .query)
        let action = PresentationAction(identity: identity, partID: "home", name: "tool",
            parameters: ["invocation": .object(wire)], toolInvocation: context)
        let restored = try JSONDecoder().decode(PresentationAction.self, from: JSONEncoder().encode(action))
        #expect(restored == action)
        #expect(restored.toolInvocation == context)
        let replay = try PresentationToolInvocationContext(bridge: .object(wire), renderer: renderer)
        #expect(replay == context)
        #expect(Set([context, replay]).count == 1)
        let newOperation = PresentationToolInvocationContext(invocationID: UUID(), identity: identity,
            partID: "home", rendererID: renderer.rendererID, generation: 3, statementID: "results", purpose: .query)
        #expect(Set([context, newOperation]).count == 2)
    }

    @Test func malformedOrUnknownMetadataNeverFallsBackToLegacyAuthority() throws {
        var variants: [PresentationValue] = [.null, .array([]), .object([:])]
        for (key, value) in [("version", PresentationValue.number(2)), ("invocationID", .string("results-1")),
                             ("invocationID", .number(1)), ("invocationID", .array([.string(invocationID.uuidString)])),
                             ("invocationID", .string("CA5E2DCF-4F82-1CBE-B0C7-99142C6A7921")),
                             ("invocationID", .string("CA5E2DCF-4F82-4CBE-10C7-99142C6A7921")),
                             ("purpose", .string("automatic")), ("purpose", .null),
                             ("statementID", .string(" \n")), ("generation", .bool(true)),
                             ("generation", .number(2)), ("generation", .number(.infinity)),
                             ("identity", .string("forged")), ("rendererID", .string(UUID().uuidString))] {
            var invalid = wire; invalid[key] = value; variants.append(.object(invalid))
        }
        for value in variants {
            #expect(throws: (any Error).self) {
                try PresentationToolInvocationContext(bridge: value, renderer: renderer)
            }
        }
        #expect(throws: (any Error).self) {
            try PresentationToolInvocationContext(bridge: .object(wire), renderer: .init(
                rendererID: renderer.rendererID, identity: identity, partID: "home", generation: 4))
        }
    }

    @Test func explicitActionPurposeIsTypedAndCannotDecodeAnUnknownFuturePurpose() throws {
        var actionWire = wire; actionWire["purpose"] = .string("explicitAction")
        let context = try PresentationToolInvocationContext(bridge: .object(actionWire), renderer: renderer)
        #expect(context.purpose == .explicitAction)
        #expect(context.invocationID == invocationID)
        let data = try JSONEncoder().encode(context)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["purpose"] = "unknown"
        let invalid = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(PresentationToolInvocationContext.self, from: invalid)
        }
    }
}
