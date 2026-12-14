import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinHostNativeUITests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private struct Fixture {
        let context: HanlinHostContext
        let tool: HanlinHostTool
        let invocation: HanlinHostInvocation

        func request(now: Date) throws -> HanlinHostNativeUIRequest {
            try .init(invocation: invocation, tool: tool, placement: .sheet, currentContext: context, now: now)
        }

        func replacing(run: UUID? = nil, result: UUID? = nil, call: String? = nil,
                       step: Int? = nil, revision: String? = nil,
                       raw: Data? = nil, request: HanlinToolInvocationRequest? = nil) -> HanlinHostInvocation {
            .init(request: request ?? invocation.request, session: invocation.session,
                  runID: run ?? invocation.runID, step: step ?? invocation.step,
                  providerCallID: call ?? invocation.providerCallID,
                  writeGuarantee: invocation.writeGuarantee, expectedRevision: revision ?? invocation.expectedRevision,
                  originalArgumentsJSON: raw ?? invocation.originalArgumentsJSON, resultID: result ?? invocation.resultID)
        }
    }

    private func fixture(kind: HanlinHostNativeUIKind = .picker,
                         outputBytes: Int = 4096, deadline: Date? = nil) throws -> Fixture {
        let namespace = try HanlinConversationNamespace(app: "native-fixture", account: "original",
                                                        workspace: "workspace", space: "space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "fixture"),
                                        localToolID: try .init(validating: "installed-picker"))
        let revision = try HanlinDescriptorRevision(1)
        let input = try HanlinHostNativeUIComponent.credentialInputSchema
        let output = try kind == .credential ? HanlinHostNativeUIComponent.credentialOutputSchema :
            HanlinJSONSchemaDocument.decodeCanonicalJSON(
                Data(#"{"type":"object","properties":{"selectedID":{"type":"string"}},"required":["selectedID"],"additionalProperties":false}"#.utf8),
                defaultDialect: .draft2020_12)
        let descriptor = HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision, owner: .system,
            title: try .init(["en": "Original picker", "he": "בחירה מקורית"]),
            summary: try .init(["en": "Installed host component"]), inputSchema: input, outputSchema: output,
            risk: kind == .credential ? .write : .read, presentation: .init())
        let guarantee: HanlinHostWriteGuarantee = kind == .credential ? .hostManagedMutation : .readOnly
        let tool = HanlinHostTool(route: .init(alias: "original_picker", logicalToolID: logical, descriptorRevision: revision),
            descriptor: descriptor, writeGuarantee: guarantee,
            nativeUI: .init(kind: kind, placements: [.sheet, .inspector]))
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: logical, aliasUsed: tool.route.alias, descriptorRevision: revision,
            routingTableRevision: .init(1), arguments: .object([:]), origin: .assistantModel,
            deadline: deadline ?? now.addingTimeInterval(60), limits: try .init(maximumOutputBytes: outputBytes))
        return Fixture(context: context, tool: tool,
            invocation: .init(request: request, session: .init(conversationID: UUID(), context: context),
                              runID: UUID(), step: 0, providerCallID: "original-call", writeGuarantee: guarantee,
                              originalArgumentsJSON: Data("{}".utf8)))
    }

    private func request(_ invocation: HanlinHostInvocation, in fixture: Fixture) throws -> HanlinHostNativeUIRequest {
        try .init(invocation: invocation, tool: fixture.tool, placement: .sheet, currentContext: fixture.context, now: now)
    }

    @Test func oldToolsKeepTheirCatalogAndCannotImplyNativeUI() throws {
        let f = try fixture()
        let old = HanlinHostTool(route: f.tool.route, descriptor: f.tool.descriptor, writeGuarantee: .readOnly)
        try HanlinHostCatalog(revision: .init(1), context: f.context, tools: [old]).validate()
        #expect(old.nativeUI == nil)
        #expect(throws: HanlinHostError.unknownTool) {
            try HanlinHostNativeUIRequest(invocation: f.invocation, tool: old, placement: .sheet,
                                          currentContext: f.context, now: now)
        }
    }

    @Test func versionAndPlacementMetadataCannotBypassCatalogValidation() throws {
        let f = try fixture()
        let variants: [HanlinHostNativeUIComponent] = [
            .init(schemaVersion: 2, kind: .picker, placements: [.sheet]),
            .init(kind: .picker, placements: []), .init(kind: .picker, placements: [.sheet, .sheet])
        ]
        for component in variants {
            let tool = HanlinHostTool(route: f.tool.route, descriptor: f.tool.descriptor,
                                     writeGuarantee: .readOnly, nativeUI: component)
            #expect(throws: (any Error).self) {
                try HanlinHostCatalog(revision: .init(1), context: f.context, tools: [tool]).validate()
            }
        }
        #expect(try JSONDecoder().decode(HanlinHostNativeUIComponent.self,
            from: JSONEncoder().encode(f.tool.nativeUI)) == f.tool.nativeUI)
        #expect(throws: (any Error).self) {
            try HanlinHostNativeUIRequest(invocation: f.invocation, tool: f.tool, placement: .fullScreen,
                                          currentContext: f.context, now: now)
        }
    }

    @Test func credentialsRequireOriginalClosedSchemasAndWritingClassification() throws {
        let f = try fixture(kind: .credential)
        try HanlinHostCatalog(apiVersion: .init(major: 1, minor: 1), revision: .init(1),
                              context: f.context, tools: [f.tool]).validate()
        let readOnly = HanlinHostTool(route: f.tool.route, descriptor: f.tool.descriptor,
                                     writeGuarantee: .readOnly, nativeUI: f.tool.nativeUI)
        #expect(throws: HanlinHostError.invalidArguments) { try f.tool.nativeUI?.validate(tool: readOnly) }
        let picker = try fixture()
        let wrongSchemas = HanlinHostTool(route: picker.tool.route, descriptor: picker.tool.descriptor,
                                         writeGuarantee: .hostManagedMutation, nativeUI: f.tool.nativeUI)
        #expect(throws: HanlinHostError.invalidArguments) { try f.tool.nativeUI?.validate(tool: wrongSchemas) }
        let overriddenInput = HanlinHostTool(route: f.tool.route, descriptor: f.tool.descriptor,
            writeGuarantee: .hostManagedMutation, originalInputSchemaJSON: Data("{}".utf8), nativeUI: f.tool.nativeUI)
        #expect(throws: HanlinHostError.invalidArguments) { try f.tool.nativeUI?.validate(tool: overriddenInput) }
    }

    @Test func credentialOriginalInputCannotHideExtraDataBehindAnEmptyProjection() throws {
        let f = try fixture(kind: .credential)
        #expect(throws: HanlinHostError.invalidArguments) {
            try request(f.replacing(raw: Data(#"{"secret":"synthetic-do-not-forward"}"#.utf8)), in: f)
        }
        _ = try request(f.replacing(raw: Data(" { } \n".utf8)), in: f)
    }

    @Test func routeAliasAndDescriptorRevisionMustMatchTheInstalledTool() throws {
        let f = try fixture()
        let wrongAlias = HanlinHostTool(route: .init(alias: "another", logicalToolID: f.tool.route.logicalToolID,
                                                     descriptorRevision: f.tool.route.descriptorRevision),
                                        descriptor: f.tool.descriptor, writeGuarantee: .readOnly, nativeUI: f.tool.nativeUI)
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinHostNativeUIRequest(invocation: f.invocation, tool: wrongAlias, placement: .sheet,
                                          currentContext: f.context, now: now)
        }
        let wrongRevision = HanlinHostTool(route: .init(alias: f.tool.route.alias, logicalToolID: f.tool.route.logicalToolID,
                                                        descriptorRevision: try .init(2)),
                                           descriptor: f.tool.descriptor, writeGuarantee: .readOnly, nativeUI: f.tool.nativeUI)
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinHostNativeUIRequest(invocation: f.invocation, tool: wrongRevision, placement: .sheet,
                                          currentContext: f.context, now: now)
        }
    }

    @Test func mountAndDeliveryRejectChangedAccountSceneAndGeneration() throws {
        let f = try fixture(kind: .credential), ui = try f.request(now: now)
        let mount = try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: now)
        let result = try HanlinHostNativeUIResult(request: ui, status: .completed, mount: mount)
        let other = try HanlinConversationNamespace(app: "native-fixture", account: "other",
                                                    workspace: "workspace", space: "space")
        let contexts = [
            HanlinHostContext(namespace: other, sceneID: f.context.sceneID, generation: f.context.generation),
            HanlinHostContext(namespace: f.context.namespace, sceneID: UUID(), generation: f.context.generation),
            HanlinHostContext(namespace: f.context.namespace, sceneID: f.context.sceneID, generation: UUID())
        ]
        for changed in contexts {
            #expect(throws: HanlinHostError.staleContext) {
                try HanlinHostNativeUIMount(presented: ui, currentContext: changed, now: now)
            }
            #expect(throws: HanlinHostError.staleContext) {
                try result.modelValue(for: ui, currentContext: changed, now: now) { _, _ in Issue.record("Unexpected validation") }
            }
        }
    }

    @Test func completedRequiresMountForTheSameOriginalRunCallAndResult() throws {
        let f = try fixture(kind: .credential), ui = try f.request(now: now)
        #expect(throws: HanlinHostError.resultMismatch) { try HanlinHostNativeUIResult(request: ui, status: .completed) }
        for changed in [f.replacing(run: UUID()), f.replacing(result: UUID()), f.replacing(call: "another-call"),
                        f.replacing(step: 1), f.replacing(revision: "another-revision")] {
            let other = try request(changed, in: f)
            let mount = try HanlinHostNativeUIMount(presented: other, currentContext: f.context, now: now)
            #expect(throws: HanlinHostError.resultMismatch) {
                try HanlinHostNativeUIResult(request: ui, status: .completed, mount: mount)
            }
        }
    }

    @Test func credentialResultsExposeOnlyBoundedStatus() throws {
        let f = try fixture(kind: .credential), ui = try f.request(now: now)
        let mount = try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: now)
        for status in HanlinHostNativeUIStatus.allCases {
            let result = try HanlinHostNativeUIResult(request: ui, status: status, mount: mount)
            let expected: HanlinJSONValue = .object(["status": .string(status.rawValue)])
            let value = try result.modelValue(for: ui, currentContext: f.context, now: now) { value, schema in
                #expect(value == expected)
                #expect(schema == f.tool.descriptor.outputSchema)
            }
            #expect(value == expected)
            #expect(throws: HanlinHostError.invalidArguments) {
                try HanlinHostNativeUIResult(request: ui, status: status,
                                              payload: .string("synthetic-secret"), mount: mount)
            }
        }
    }

    @Test func pickerPreservesOriginalBusinessOutputWithoutAnEnvelope() throws {
        let f = try fixture(), ui = try f.request(now: now)
        let mount = try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: now)
        let output: HanlinJSONValue = .object(["selectedID": .string("בחירה-original")])
        let result = try HanlinHostNativeUIResult(request: ui, status: .completed, payload: output, mount: mount)
        var validated = false
        let value = try result.modelValue(for: ui, currentContext: f.context, now: now) { actual, schema in
            validated = true
            #expect(actual == output)
            #expect(schema == f.tool.descriptor.outputSchema)
        }
        #expect(validated && value == output)
    }

    @Test func originalSchemaValidatorFailurePreventsModelOutput() throws {
        let f = try fixture(), ui = try f.request(now: now)
        let mount = try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: now)
        let result = try HanlinHostNativeUIResult(request: ui, status: .completed,
                                                payload: .object(["unexpected": .bool(true)]), mount: mount)
        #expect(throws: HanlinHostError.invalidArguments) {
            try result.modelValue(for: ui, currentContext: f.context, now: now) { _, _ in
                throw HanlinHostError.invalidArguments
            }
        }
    }

    @Test func nonCredentialFailuresUseCanonicalOutcomesAndCannotSmugglePayloads() throws {
        let f = try fixture(), ui = try f.request(now: now)
        for status in HanlinHostNativeUIStatus.allCases where status != .completed {
            #expect(throws: HanlinHostError.invalidArguments) {
                try HanlinHostNativeUIResult(request: ui, status: status, payload: .string("unexpected"))
            }
            let result = try HanlinHostNativeUIResult(request: ui, status: status)
            #expect(throws: HanlinHostError.invalidArguments) {
                try result.modelValue(for: ui, currentContext: f.context, now: now) { _, _ in Issue.record("Unexpected validation") }
            }
        }
    }

    @Test func deadlineCannotBeRevivedByMountOrCompletion() throws {
        let f = try fixture(kind: .credential), ui = try f.request(now: now)
        let later = now.addingTimeInterval(61)
        #expect(throws: HanlinHostError.deadlineExceeded) {
            try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: later)
        }
        let cancelled = try HanlinHostNativeUIResult(request: ui, status: .cancelled)
        #expect(throws: HanlinHostError.deadlineExceeded) {
            try cancelled.modelValue(for: ui, currentContext: f.context, now: later) { _, _ in Issue.record("Unexpected validation") }
        }
        let timeout = try HanlinHostNativeUIResult(request: ui, status: .timedOut)
        #expect(try timeout.modelValue(for: ui, currentContext: f.context, now: later) { _, _ in } == .object(["status": .string("timedOut")]))
        #expect(throws: HanlinHostError.deadlineExceeded) {
            try fixture(deadline: now).request(now: now)
        }
    }

    @Test func valueBoundsAreCheckedBeforeTheHostValidator() throws {
        let f = try fixture(outputBytes: 64), ui = try f.request(now: now)
        let mount = try HanlinHostNativeUIMount(presented: ui, currentContext: f.context, now: now)
        let result = try HanlinHostNativeUIResult(request: ui, status: .completed,
            payload: .object(["selectedID": .string(String(repeating: "x", count: 200))]), mount: mount)
        #expect(throws: HanlinHostError.outputLimitExceeded) {
            try result.modelValue(for: ui, currentContext: f.context, now: now) { _, _ in Issue.record("Unexpected validation") }
        }
    }

    @Test func resultCannotBeRetargetedAfterItWasCreated() throws {
        let f = try fixture(kind: .credential), ui = try f.request(now: now)
        let result = try HanlinHostNativeUIResult(request: ui, status: .cancelled)
        let changed = try request(f.replacing(result: UUID()), in: f)
        #expect(throws: HanlinHostError.resultMismatch) {
            try result.modelValue(for: changed, currentContext: f.context, now: now) { _, _ in Issue.record("Unexpected validation") }
        }
    }
}
