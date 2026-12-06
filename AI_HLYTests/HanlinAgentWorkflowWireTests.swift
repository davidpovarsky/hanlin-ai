import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinAgentWorkflowWireTests {
    @Test
    func emptyPublicInputsRetainTheOriginalDurableCodec() throws {
        let command = try HanlinAgentWorkflowTools.command(
            argumentsJSON: #"{"operation":"run","inputs":{},"variables":{}}"#)
        #expect(command.operation == .run)
        #expect(command.inputs == .object([:]))
        #expect(command.variables == [:])

        let defaulted = try HanlinAgentWorkflowTools.command(argumentsJSON:
            #"{"operation":"save","definition":{"title":"Defaults","inputSchema":null,"defaultInputs":null,"steps":null,"outputs":null}}"#)
        #expect(defaulted.definition?.inputSchema == .object(["type": .string("object")]))
        #expect(defaulted.definition?.steps == [])
        #expect(defaulted.definition?.defaultInputs == [:])

        let durable = try JSONEncoder().encode(command)
        let restored = try JSONDecoder().decode(HanlinAgentWorkflowCommand.self, from: durable)
        #expect(restored.inputs == command.inputs)
        #expect(restored.variables == command.variables)
        let encoded = try HanlinJSONValue.decodeCanonicalJSON(durable, limits: .unbounded)
        guard case .object(let object) = encoded,
              case .object(let inputs)? = object["inputs"] else {
            Issue.record("Persisted commands must retain the original typed value object.")
            return
        }
        #expect(inputs["type"] == .string("object"))
        #expect(inputs["value"] == .array([]))
    }

    @Test
    func publicObjectsArraysAndScalarsKeepTheirValues() throws {
        let command = try HanlinAgentWorkflowTools.command(argumentsJSON: #"""
        {
          "operation":"intervene",
          "inputs":{"empty":{},"values":[null,true,false,7,1.25,"text",{"type":"string","value":"literal"}]},
          "variables":{"type":"number","value":17,"nested":{"array":[null,{"kind":"literal","value":false}]}}
        }
        """#)
        #expect(command.inputs == .object([
            "empty": .object([:]),
            "values": .array([.null, .bool(true), .bool(false), .integer(7), .number(1.25), .string("text"),
                .object(["type": .string("string"), "value": .string("literal")])])
        ]))
        #expect(command.variables == [
            "type": .string("number"),
            "value": .integer(17),
            "nested": .object(["array": .array([.null,
                .object(["kind": .string("literal"), "value": .bool(false)])])])
        ])
    }

    @Test
    func definitionExpressionsAndConditionsUsePublicLiterals() throws {
        let command = try HanlinAgentWorkflowTools.command(argumentsJSON: #"""
        {
          "operation":"save",
          "definition":{
            "id":"10000000-0000-0000-0000-000000000001",
            "title":"Public JSON workflow",
            "inputSchema":{"type":"object","properties":{"name":{"type":"string"}}},
            "defaultInputs":{"name":"Ada","literal":{"type":"null","value":4}},
            "steps":[{
              "id":"branch","kind":"branch",
              "condition":{"kind":"all","conditions":[
                {"kind":"equals","left":{"kind":"literal","value":true},"right":{"kind":"literal","value":true}},
                {"kind":"any","conditions":[
                  {"kind":"exists","pointer":"/inputs/name"},
                  {"kind":"not","condition":{"kind":"exists","pointer":"/inputs/missing"}}
                ]}
              ]},
              "steps":[{"id":"assign","kind":"assign","variable":"result","value":{
                "kind":"object","members":{
                  "name":{"kind":"reference","pointer":"/inputs/name"},
                  "items":{"kind":"array","items":[
                    {"kind":"literal","value":null},{"kind":"template","text":"Hello ${/inputs/name}"}
                  ]}
                }
              }}],
              "otherwise":[{"id":"fallback","kind":"assign","variable":"result","value":{"kind":"literal","value":false}}],
              "onFailure":[{"id":"failure","kind":"assign","variable":"result","value":{"kind":"literal","value":{"type":"string","value":"failed"}}}]
            }],
            "outputs":{"literal":{"kind":"literal","value":{"kind":"literal","value":[1,2]}}}
          }
        }
        """#)
        let definition = try #require(command.definition)
        try definition.validate()
        #expect(definition.inputSchema == .object(["type": .string("object"),
            "properties": .object(["name": .object(["type": .string("string")])])]))
        #expect(definition.defaultInputs == ["name": .string("Ada"),
            "literal": .object(["type": .string("null"), "value": .integer(4)])])
        let branch = try #require(definition.steps.first)
        let root: HanlinJSONValue = .object(["inputs": .object(["name": .string("Ada")])])
        #expect(try branch.condition?.evaluate(in: root) == true)
        let value = try #require(branch.steps.first?.value)
        #expect(try value.resolve(in: root) == .object([
            "name": .string("Ada"), "items": .array([.null, .string("Hello Ada")])
        ]))
        #expect(branch.otherwise.first?.value == .literal(.bool(false)))
        #expect(branch.onFailure.first?.value == .literal(.object([
            "type": .string("string"), "value": .string("failed")
        ])))
        #expect(definition.outputs["literal"] == .literal(.object([
            "kind": .string("literal"), "value": .array([.integer(1), .integer(2)])
        ])))
    }

    @Test(arguments: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
    func malformedCommandFieldsRemainRejected(_ index: Int) throws {
        let arguments = [
            #"{}"#,
            #"{"operation":"unknown"}"#,
            #"{"operation":7}"#,
            #"{"operation":"run","workflowID":"invalid"}"#,
            #"{"operation":"run","runID":"invalid"}"#,
            #"{"operation":"run","expectedRevision":"1"}"#,
            #"{"operation":"run","checkpointPath":[]}"#,
            #"{"operation":"run","inputs":[]}"#,
            #"{"operation":"intervene","variables":[]}"#,
            #"{"operation":"save","definition":[]}"#,
            #"{"operation":"save","definition":{"title":"Invalid","outputs":{"value":{"kind":"literal"}}}}"#,
            #"{"operation":"save","definition":{"title":"Invalid","steps":[{"id":"branch","kind":"branch","condition":{"kind":"unknown"}}]}}"#
        ]
        #expect(throws: (any Error).self) {
            try HanlinAgentWorkflowTools.command(argumentsJSON: arguments[index])
        }
    }
}
