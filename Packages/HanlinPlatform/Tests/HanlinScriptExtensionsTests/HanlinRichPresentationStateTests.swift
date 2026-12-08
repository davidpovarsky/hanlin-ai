import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

struct HanlinRichPresentationStateTests {
    @Test func draftResumesWithoutReplacingEditsAndSessionsStayIsolated() throws {
        try withFixture { store, request, _ in
            let first = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            #expect(first.values["$input"] == request.parameters)
            #expect(first.values["$inputText"] == .string("מקור"))
            var values = first.values
            values["$draft"] = .string("typed but not submitted")
            let staged = try HanlinNativePresentationExecutor.stageRich(first, values: values, store: store)
            let reopened = HanlinScriptExtensionStore(root: store.root)
            let resumed = try HanlinNativePresentationExecutor.prepareRich(request, store: reopened)
            #expect(resumed.values["$draft"] == .string("typed but not submitted"))
            #expect(resumed.revision == staged.revision)
            let second = HanlinNativePresentationRequest(identity: request.identity, kind: .share,
                actionName: "edit", inputText: "second", requiresConfirmation: true)
            let isolated = try HanlinNativePresentationExecutor.prepareRich(second, store: reopened)
            #expect(isolated.values["$draft"] == nil)
            #expect(isolated.values["$inputText"] == .string("second"))
            do {
                _ = try HanlinNativePresentationExecutor.confirm(request, revision: resumed.revision, store: reopened)
                Issue.record("A draft without its explicit result must not complete.")
            } catch HanlinNativePresentationError.outputUnavailable {}
        }
    }

    @Test func exactResultAndNullUseOriginalDurableConfirmation() throws {
        try withFixture { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            var values = prepared.values
            values["$private"] = .string("must not escape")
            values["$result"] = .null
            let staged = try HanlinNativePresentationExecutor.stageRich(prepared, values: values, store: store)
            let reopened = HanlinScriptExtensionStore(root: store.root)
            #expect(try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: reopened) == .null)
            #expect(try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: reopened) == .null)
            try HanlinNativePresentationExecutor.cancel(request, store: reopened)
            #expect(try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: reopened) == .null)
            do {
                _ = try HanlinNativePresentationExecutor.stageRich(staged, values: values, store: reopened)
                Issue.record("No edit may follow the committed winner.")
            } catch HanlinNativePresentationError.sessionEnded {}
        }
    }

    @Test func staleCallbackCannotOverwriteNewerDraft() throws {
        try withFixture { store, request, _ in
            let original = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            var newerValues = original.values
            newerValues["$draft"] = .string("newer")
            let newer = try HanlinNativePresentationExecutor.stageRich(original, values: newerValues, store: store)
            do {
                _ = try HanlinNativePresentationExecutor.stageRich(original,
                    values: ["$result": .string("old callback")], store: store)
                Issue.record("A stale revision must be rejected.")
            } catch HanlinNativePresentationError.staleAction {}
            try HanlinNativePresentationExecutor.validateRich(newer, store: store)
            #expect(try HanlinNativePresentationExecutor.prepareRich(request, store: store).values == newerValues)
        }
    }

    @Test func profileChangeWithoutGenerationChangeInvalidatesExistingRenderer() throws {
        try withFixture { store, request, descriptor in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let changed = HanlinRichPresentationDescriptor(programRef: descriptor.programRef,
                programSHA256: descriptor.programSHA256, profileID: descriptor.profileID,
                profileVersion: 2, resultStateKey: descriptor.resultStateKey)
            try publish(changed, identity: request.identity, store: store)
            do {
                try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
                Issue.record("A changed profile must not retain the renderer lease.")
            } catch HanlinNativePresentationError.staleProgram {}
            do {
                _ = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
                Issue.record("Reopening cannot erase a draft after its binding changed.")
            } catch HanlinNativePresentationError.staleProgram {}
        }
    }

    @Test func cancellationBeforeMountPreventsLatePreparation() throws {
        try withFixture { store, request, _ in
            try HanlinNativePresentationExecutor.cancel(request, store: store)
            do {
                _ = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
                Issue.record("A cancelled invocation cannot mount later.")
            } catch HanlinNativePresentationError.sessionEnded {}
        }
    }

    @Test func cancellationAfterDraftFencesAcknowledgementAndConfirmation() throws {
        try withFixture { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let staged = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: ["$result": .string("value")], store: store)
            try HanlinNativePresentationExecutor.cancel(request, store: store)
            do {
                try HanlinNativePresentationExecutor.validateRich(staged, store: store)
                Issue.record("A cancelled presentation cannot acknowledge more input.")
            } catch HanlinNativePresentationError.sessionEnded {}
            do {
                _ = try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: store)
                Issue.record("A cancelled presentation cannot return a result.")
            } catch HanlinNativePresentationError.sessionEnded {}
        }
    }

    @Test func resultSelectionDoesNotNormalizeUnicodeKeys() throws {
        try withFixture(resultKey: "$é") { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let staged = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: ["$e\u{301}": .string("different UTF-8 key")], store: store)
            do {
                _ = try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: store)
                Issue.record("A canonically equivalent key is not the declared byte identity.")
            } catch HanlinNativePresentationError.outputUnavailable {}
        }
    }

    @Test func snippetCannotConsumeShareOnlyRichProgram() throws {
        try withFixture { store, request, _ in
            let snippet = HanlinNativePresentationRequest(identity: request.identity, kind: .snippet,
                actionName: "edit", requiresConfirmation: true)
            do {
                _ = try HanlinNativePresentationExecutor.prepareRich(snippet, store: store)
                Issue.record("OpenUI has no claimed Snippet renderer.")
            } catch HanlinNativePresentationError.unavailable {}
        }
    }

    @Test func removedInstallationAndBinaryDraftAreRejected() throws {
        try withFixture { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            do {
                _ = try HanlinNativePresentationExecutor.stageRich(prepared,
                    values: ["$result": .data(Data([1, 2]))], store: store)
                Issue.record("A binary draft must fail the exact JSON value boundary.")
            } catch let HanlinContractError.binaryNotRepresentable(destination, path) {
                #expect(destination == HanlinNumericDestination.javaScriptBinary64.rawValue)
                #expect(path == "/$result")
            }
            try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
            let reopened = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            #expect(reopened.revision == prepared.revision)
            #expect(reopened.values == prepared.values)
            try store.save(.init(schemaVersion: 2, generatedAt: .now))
            do {
                try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
                Issue.record("An uninstalled action cannot accept input.")
            } catch HanlinNativePresentationError.unavailable {}
        }
    }

    @Test func unchangedDraftKeepsItsAcknowledgedRevision() throws {
        try withFixture { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let unchanged = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: prepared.values, store: store)
            #expect(unchanged.revision == prepared.revision)
            try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
        }
    }

    @Test func declaredSchemaRequiresAValidatorBeforeTheTerminalWrite() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"string","minLength":5}"#.utf8), defaultDialect: .draft2020_12)
        try withFixture(outputSchema: schema) { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let staged = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: ["$result": .string("a draft")], store: store)
            #expect(throws: HanlinNativePresentationError.outputSchemaUnavailable) {
                try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: store)
            }
            let reopened = HanlinScriptExtensionStore(root: store.root)
            let retained = try HanlinNativePresentationExecutor.prepareRich(request, store: reopened)
            #expect(retained.revision == staged.revision && retained.values == staged.values)
        }
    }

    @Test func rejectedOutputRemainsCorrectableAndTheCommittedWinnerIsDurable() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"const":"approved"}"#.utf8), defaultDialect: .draft2020_12)
        try withFixture(outputSchema: schema) { store, request, _ in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let invalid = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: ["$result": .string("draft"), "$private": .string("keep my typing")], store: store)
            #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
                try HanlinNativePresentationExecutor.confirm(request, revision: invalid.revision, store: store) { received, output in
                    #expect(try received.canonicalJSONData() == schema.canonicalJSONData())
                    #expect(output == .string("draft"))
                    throw HanlinNativePresentationError.outputSchemaRejected
                }
            }
            let reopened = HanlinScriptExtensionStore(root: store.root)
            let retained = try HanlinNativePresentationExecutor.prepareRich(request, store: reopened)
            #expect(retained.revision == invalid.revision && retained.values == invalid.values)
            var values = retained.values
            values["$result"] = .string("approved")
            let corrected = try HanlinNativePresentationExecutor.stageRich(retained, values: values, store: reopened)
            let output = try HanlinNativePresentationExecutor.confirm(request, revision: corrected.revision, store: reopened) { received, value in
                let receivedJSON = try received.canonicalJSONData()
                let expectedJSON = try schema.canonicalJSONData()
                #expect(receivedJSON == expectedJSON)
                #expect(value == .string("approved"))
            }
            #expect(output == .string("approved"))
            // A completed winner does not depend on a later validator's availability.
            #expect(try HanlinNativePresentationExecutor.confirm(request, revision: corrected.revision, store: reopened) == output)
            try HanlinNativePresentationExecutor.cancel(request, store: reopened)
            #expect(try HanlinNativePresentationExecutor.confirm(request, revision: corrected.revision, store: reopened) == output)
            #expect(throws: HanlinNativePresentationError.sessionEnded) {
                try HanlinNativePresentationExecutor.stageRich(corrected, values: values, store: reopened)
            }
        }
    }

    @Test(arguments: [false, true])
    func schemaBindingUsesContentsInsteadOfTheClaimedHash(changedContent: Bool) throws {
        let schema = try HanlinJSONSchemaDocument(dialect: .draft2020_12,
            root: .object(["const": .string("first")]), contentHash: String(repeating: "0", count: 64))
        try withFixture(outputSchema: schema) { store, request, descriptor in
            let prepared = try HanlinNativePresentationExecutor.prepareRich(request, store: store)
            let staged = try HanlinNativePresentationExecutor.stageRich(prepared,
                values: ["$result": .string("first")], store: store)
            let changed = try HanlinJSONSchemaDocument(dialect: .draft2020_12,
                root: .object(["const": .string(changedContent ? "second" : "first")]),
                contentHash: String(repeating: changedContent ? "0" : "1", count: 64))
            try publish(descriptor.bindingOutputSchema(changed), identity: request.identity, store: store)
            if changedContent {
                #expect(throws: HanlinNativePresentationError.staleProgram) {
                    try HanlinNativePresentationExecutor.validateRich(staged, store: store)
                }
                #expect(throws: HanlinNativePresentationError.staleProgram) {
                    try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: store)
                }
                #expect(throws: HanlinNativePresentationError.staleProgram) {
                    try HanlinNativePresentationExecutor.prepareRich(request, store: store)
                }
            } else {
                try HanlinNativePresentationExecutor.validateRich(staged, store: store)
                #expect(try HanlinNativePresentationExecutor.prepareRich(request, store: store).values == staged.values)
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func declaredActionAuthorityMismatchCannotRemoveItsSchema(hasOutputSchema: Bool,
                                                               handlerMismatch: Bool) throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"string","minLength":5}"#.utf8), defaultDialect: .draft2020_12)
        let action = try declaredAction(outputSchema: hasOutputSchema ? schema : nil)
        try withFixture { _, _, descriptor in
            #expect(throws: HanlinNativePresentationError.invalidAction) {
                try descriptor.bindingActionOutputSchema(actionID: "edit",
                    exportedSymbol: handlerMismatch ? "edit" : "different.action",
                    requiredHandler: handlerMismatch ? "actions/different.json" : "actions/edit.json",
                    declaredActions: [action])
            }
        }
    }

    @Test func exactActionSchemaAndGenuineLegacyPresentationRemainDistinct() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"const":"approved"}"#.utf8), defaultDialect: .draft2020_12)
        let action = try declaredAction(outputSchema: schema)
        let withoutSchema = try declaredAction(outputSchema: nil)
        try withFixture(outputSchema: schema) { _, _, descriptor in
            let matched = try descriptor.bindingActionOutputSchema(actionID: "edit",
                exportedSymbol: "edit", requiredHandler: "actions/edit.json", declaredActions: [action])
            #expect(try matched.outputSchema?.canonicalJSONData() == schema.canonicalJSONData())
            let legacy = try descriptor.bindingActionOutputSchema(actionID: "presentationOnly",
                exportedSymbol: "presentationOnly", requiredHandler: nil, declaredActions: [action])
            #expect(legacy.outputSchema == nil)
            let omitted = try descriptor.bindingActionOutputSchema(actionID: "edit",
                exportedSymbol: nil, requiredHandler: nil, declaredActions: [withoutSchema])
            #expect(omitted.outputSchema == nil)
            #expect(throws: HanlinNativePresentationError.invalidAction) {
                try descriptor.bindingActionOutputSchema(actionID: "edit",
                    exportedSymbol: "edit", requiredHandler: "actions/edit.json",
                    declaredActions: [action, withoutSchema])
            }
        }
    }

    private func declaredAction(outputSchema: HanlinJSONSchemaDocument?) throws -> HanlinActionDescriptor {
        try HanlinActionDescriptor(id: .init(validating: "edit"),
            title: .init(["en": "Edit", "he": "עריכה"]),
            inputSchema: .init(dialect: .draft2020_12, root: .object([:])),
            outputSchema: outputSchema, handler: "actions/edit.json", risk: .write)
    }

    private func withFixture(resultKey: String = "$result", outputSchema: HanlinJSONSchemaDocument? = nil,
        _ body: (HanlinScriptExtensionStore, HanlinNativePresentationRequest,
                 HanlinRichPresentationDescriptor) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.rich-presentation"),
            packageID: try .init(validating: "package.rich-presentation"),
            generation: 1, entrypointID: "edit")
        let artifact = try store.storeArtifact(data: Data(#"root = Text("Fixture");"#.utf8),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let descriptor = HanlinRichPresentationDescriptor(programRef: artifact.ref,
            programSHA256: artifact.sha256, profileID: "hanlin.standard",
            profileVersion: 1, resultStateKey: resultKey, outputSchema: outputSchema)
        try publish(descriptor, identity: identity, store: store)
        let request = HanlinNativePresentationRequest(identity: identity, kind: .share,
            actionName: "edit", inputText: "מקור",
            parameters: .object(["input": .integer(7)]), requiresConfirmation: true)
        try body(store, request, descriptor)
    }

    private func publish(_ descriptor: HanlinRichPresentationDescriptor,
                         identity: HanlinScriptExtensionIdentity,
                         store: HanlinScriptExtensionStore) throws {
        try store.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "edit", displayName: "Edit",
                appID: try .init(validating: "fixture.rich-presentation"), richPresentation: descriptor)]))
    }
}
