import AppIntents
import Darwin
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinPlatformContracts
import HanlinHostContracts
import HanlinRichUI
import HanlinPresentationKit
import SwiftData
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import AI_Hanlin

@Suite("Ask Hanlin Shortcuts")
struct HanlinAskShortcutsTests {
    @Test func responseUsesOnlyTheAdmittedAssistantTurn() throws {
        let conversation = UUID(), first = UUID(), last = UUID(), group = UUID(), model = UUID()
        let rows: [HanlinConversationMessageSnapshot] = [
            .init(id: UUID(), text: "Earlier answer", modelName: "old-model"),
            .init(id: first, text: "תשובה", reasoning: "private reasoning",
                  modelName: "actual-model", groupID: group, timestamp: .init(timeIntervalSince1970: 1)),
            .init(id: UUID(), role: "tool", text: "tool output", modelName: "actual-model", groupID: group),
            .init(id: last, text: "答案", modelName: "actual-model", groupID: group,
                  timestamp: .init(timeIntervalSince1970: 2))
        ]
        let result = try HanlinAskResultEnvelope.completed(conversationID: conversation,
            responseRowID: first, modelRecordID: model, agentID: nil, state: .completed, rows: rows)
        #expect(result.response == "תשובה\n\n答案")
        #expect(result.messages.map(\.id) == [first, last])
        #expect(result.conversationID == conversation && result.modelRecordID == model)
        #expect(result.modelID == "actual-model")
        #expect(result.status == .success)
    }

    @Test(arguments: [
        HanlinConversationControllerState.preparing, .streaming, .cancelled, .failed("Actual provider failure")
    ])
    func incompleteOrCancelledRunsNeverBecomeSuccess(state: HanlinConversationControllerState) throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "Partial answer", modelName: "actual-model")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: row.id,
                modelRecordID: UUID(), agentID: nil, state: state, rows: [row])
        }
    }

    @Test func resultRequiresTheActualAdmittedRowAndModel() throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "Unrelated answer", modelName: "actual-model")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: UUID(),
                modelRecordID: UUID(), agentID: nil, state: .completed, rows: [row])
        }
        let missingModel = HanlinConversationMessageSnapshot(id: UUID(), text: "Answer without routing identity")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: missingModel.id,
                modelRecordID: UUID(), agentID: nil, state: .completed, rows: [missingModel])
        }
    }

    @Test func finishPreservesTheActualAnswerAndVersionedJSON() throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "שלום 世界 👋",
            nativeUIBlocksJSON: #"{"source":"actual retained payload"}"#,
            presentationSnapshot: Data([0, 1, 127, 255]), modelName: "original-routing")
        var result = try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: row.id,
            modelRecordID: UUID(), agentID: UUID(), state: .completed, rows: [row])
        let successful = result
        result.status = .finish
        #expect(result.response == successful.response)
        #expect(result.conversationID == successful.conversationID)
        #expect(result.messages == successful.messages && result.agentID == successful.agentID)
        #expect(try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: result.jsonData()) == result)
        let entity = try HanlinAskResponseEntity(result)
        #expect(entity.status == "finish" && entity.schemaVersion == 1)
        #expect(entity.response == result.response)
        #expect(try JSONDecoder().decode(HanlinAskResultEnvelope.self,
            from: Data(entity.responseJSON.utf8)) == result)
    }

    @Test func storedCapabilitySelectionCannotResolveANewerRevision() {
        let original = HanlinCapabilityReference(kind: .skill, sourceID: "מקור", capabilityID: "a:b", revision: "r1")
        var updated = original
        updated.revision = "r2"
        #expect(original.id == updated.id)
        #expect(HanlinAskCapabilityEntity.selectionID(original) != HanlinAskCapabilityEntity.selectionID(updated))
        updated.revision = nil
        let absent = HanlinAskCapabilityEntity.selectionID(updated)
        updated.revision = ""
        #expect(absent != HanlinAskCapabilityEntity.selectionID(updated))
    }

    @Test func documentsSurviveTheOSInputAndUnadmittedCleanupPreservesTheSource() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let input = directory.appendingPathComponent("שאלה.txt")
        let bytes = Data("Actual Shortcuts input — שלום 世界".utf8)
        try bytes.write(to: input)
        let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(fileURL: input, type: .plainText)])
        defer { prepared.discardUnadmitted() }
        let copied = try #require(prepared.documents.first)
        #expect(copied != input && copied.lastPathComponent == input.lastPathComponent)
        #expect(try Data(contentsOf: copied) == bytes)
        try manager.removeItem(at: input)
        #expect(try Data(contentsOf: copied) == bytes)
        try bytes.write(to: input)
        prepared.discardUnadmitted()
        #expect(!manager.fileExists(atPath: copied.path))
        #expect(try Data(contentsOf: input) == bytes)
    }


    @Test func systemPreviewKeepsOnlyAdmittedSnapshotsAndOriginalCitationIdentity() throws {
        let current = UUID(), group = UUID(), model = UUID()
        let row = HanlinConversationMessageSnapshot(id: current, text: "Actual answer",
            nativeUIBlocksJSON: #"{"original":"payload"}"#,
            agentRunJSON: "invalid legacy value",
            presentationSnapshot: Data([4, 5, 6]), modelName: "actual-model", groupID: group)
        let other = HanlinConversationMessageSnapshot(id: UUID(), text: "Earlier answer",
            modelName: "old-model")
        let tool = HanlinConversationMessageSnapshot(id: UUID(), role: "tool",
            text: "Private tool output", modelName: "actual-model", groupID: group)
        let value = try HanlinAskCompletedResponse.completed(conversationID: UUID(),
            responseRowID: current, modelRecordID: model, agentID: nil,
            state: .completed, rows: [other, tool, row])
        #expect(value.messages.map(\.id) == [current])
        #expect(value.messages.first?.nativeUIBlocksJSON == row.nativeUIBlocksJSON)
        #expect(value.messages.first?.presentationSnapshot == row.presentationSnapshot)
        #expect(value.output.response == "Actual answer")
        let citations = HanlinAskCompletedResponse.citations(for: row)
        #expect(citations.messageID == current && citations.isComplete)
        #expect(citations.sources.isEmpty)
        let encoded = String(decoding: try value.output.jsonData(), as: UTF8.self)
        #expect(!encoded.contains("Private tool output") && !encoded.contains("Earlier answer"))
        #expect(!encoded.contains("invalid legacy value"))
    }

    @Test func imageInputKeepsItsBytesAndDoesNotCreateDocumentStorage() throws {
        let bytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==")!
        let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(data: bytes, filename: "pixel.png", type: .png)])
        #expect(prepared.images == [bytes])
        #expect(prepared.documents.isEmpty && prepared.directory == nil)
    }
}

/// Runs the original canonical publication/dispatch and request-session boundaries.
/// Recording executors observe admission; these tests do not contact providers.
@MainActor
@Suite("Ask Hanlin restricted capabilities", .serialized)
struct HanlinAskRestrictedCapabilityTests {
    @Test func nilAndEmptySelectionsDifferAtPublicationAndDispatch() async throws {
        let fixture = try fixture()
        let calls = Calls()
        let original = prepared(fixture, calls: calls)
        let unbounded = try await original.applyingCapabilityRestriction(scope(nil))
        let empty = try await original.applyingCapabilityRestriction(scope([]))
        #expect(HanlinConversationRequest(text: "Default").capabilityRestriction == nil)
        #expect(HanlinConversationRequest(text: "Empty", capabilityRestriction: []).capabilityRestriction == [])
        #expect(unbounded.schemas.count == 2 && empty.schemas.isEmpty)
        #expect(empty.search(query: "", limit: 20).isEmpty)

        let session = AssistantCapabilitySession(isTemporaryChat: true,
            initialExposedAliases: [fixture.selectedAlias, fixture.otherAlias], capabilityRestriction: [])
        try await session.prepareExplicitSelections(using: empty)
        let adapter = HanlinAISDKToolAdapter(session: session, preparedTools: empty)
        #expect(try adapter.allToolDefinitions().isEmpty)
        #expect(adapter.currentActiveToolAliases().isEmpty && session.exposedToolAliases.isEmpty)
        let admitted = await unbounded.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en"))
        #expect(admitted?.modelText == "recorded" && calls.names.count == 1)
        let denied = await empty.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: session))
        let detached = await empty.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en"))
        #expect(denied?.outcome == .rejectedByAvailability && detached?.outcome == .rejectedByAvailability)
        #expect(calls.names.count == 1)
    }

    @Test func onlyOriginalSelectedIdentityPublishesAndDispatches() async throws {
        let fixture = try fixture()
        let calls = Calls(), selection = [fixture.selected]
        let preferences = NativeToolCatalog.shared.preferenceRevision
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let session = AssistantCapabilitySession(isTemporaryChat: true,
            capabilityAttachments: selection, capabilityRestriction: selection)
        try await session.prepareExplicitSelections(using: restricted)
        #expect(fixture.selectedAlias != fixture.selected.reference.capabilityID)
        #expect(schemaNames(restricted.schemas) == [fixture.selectedAlias])
        #expect(restricted.search(query: "", limit: 20).map(\.alias) == [fixture.selectedAlias])
        #expect(Set(restricted.schemaSizes().keys) == [fixture.selectedAlias])
        let adapter = HanlinAISDKToolAdapter(session: session, preparedTools: restricted)
        let names = Set(try adapter.allToolDefinitions().map(\.name))
        #expect(names.contains(fixture.selectedAlias) && !names.contains(fixture.otherAlias))

        let arguments = #"{ "query": "actual unchanged arguments" }"#
        let allowed = await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: arguments,
            context: .init(localeIdentifier: "en", capabilitySession: session))
        #expect(allowed?.modelText == "recorded" && calls.arguments == [arguments])
        let denied = await restricted.execute(alias: fixture.otherAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: session))
        let foreign = await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: AssistantCapabilitySession(isTemporaryChat: true)))
        let absent = await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en"))
        #expect(denied?.outcome == .rejectedByAvailability)
        #expect(foreign?.outcome == .rejectedByAvailability && absent?.outcome == .rejectedByAvailability)
        #expect(calls.names == [fixture.selected.reference.capabilityID])
        #expect(NativeToolCatalog.shared.preferenceRevision == preferences)
    }

    @Test func unknownSelectionCannotFallBackToTheDefaultCatalog() async throws {
        let fixture = try fixture(), calls = Calls()
        var unknown = fixture.selected
        unknown.reference.capabilityID = "unavailable-" + UUID().uuidString
        let original = prepared(fixture, calls: calls)
        await #expect(throws: HanlinComposerCapabilityError.self) {
            _ = try await original.applyingCapabilityRestriction(scope([unknown]))
        }
        let session = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: [unknown])
        session.exposeTools(aliases: [fixture.selectedAlias, fixture.otherAlias])
        #expect(session.exposedToolAliases.isEmpty && !session.permitsToolAlias(fixture.selectedAlias))
        #expect(calls.names.isEmpty)
    }

    @Test func staleSelectionRevisionFailsBeforeAnyExecution() async throws {
        let fixture = try fixture(), calls = Calls()
        var stale = fixture.selected
        stale.reference.revision = "revision-that-was-not-selected"
        await #expect(throws: HanlinComposerCapabilityError.self) {
            _ = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope([stale]))
        }
        #expect(calls.names.isEmpty)
    }

    @Test func refreshCannotRemoveOrReplaceTheFrozenRestriction() async throws {
        let fixture = try fixture(), calls = Calls()
        let restricted = try await prepared(fixture, calls: calls)
            .applyingCapabilityRestriction(scope([fixture.selected]))
        await #expect(throws: HanlinHostError.self) {
            _ = try await restricted.refreshingMCPTools(scope: scope(nil))
        }
        await #expect(throws: HanlinHostError.self) {
            _ = try await restricted.refreshingMCPTools(scope: scope([fixture.selected, fixture.other]))
        }
        #expect(calls.names.isEmpty && schemaNames(restricted.schemas) == [fixture.selectedAlias])
    }

    @Test func refreshedAliasCannotTransferPermissionToAnotherLogicalTool() async throws {
        let original = try fixture(selectedAlias: "old_allowed", otherAlias: "old_other")
        let remapped = try fixture(selectedAlias: "new_allowed", otherAlias: "old_allowed")
        let calls = Calls(), selection = [original.selected, original.other]
        var initialScope = scope(selection)
        initialScope.capabilityToolCeiling = [original.selectedIdentity]
        let first = try await prepared(original, calls: calls).applyingCapabilityRestriction(initialScope)
        let refreshed = try await prepared(remapped, calls: calls).applyingCapabilityRestriction(scope(selection),
            previousTools: Set(try #require(first.restrictedToolRoutes).values),
            previousSkills: first.restrictedSkillIDs)
        #expect(schemaNames(refreshed.schemas) == [remapped.selectedAlias])
        #expect(!refreshed.permitsAlias(remapped.otherAlias))
        #expect(remapped.otherAlias == original.selectedAlias)
        #expect(try #require(refreshed.restrictedToolRoutes)[remapped.selectedAlias] == original.selectedIdentity)
        #expect(calls.names.isEmpty)
    }

    @Test func childUsesTheParentsLogicalCeilingAndLiveRevocation() async throws {
        let original = try fixture(selectedAlias: "parent_allowed", otherAlias: "parent_other")
        let childFixture = try fixture(selectedAlias: "child_allowed", otherAlias: "parent_allowed")
        let calls = Calls(), selection = [original.selected, original.other]
        let parentPrepared = try await prepared(original, calls: calls).applyingCapabilityRestriction(scope(selection))
        let parent = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await parent.prepareExplicitSelections(using: parentPrepared)
        try parent.bindCapabilityRestriction(attachments: selection,
            routes: [original.selectedAlias: original.selectedIdentity], skills: [])
        let childScope = try parent.restrictingChildScope(scope(selection))
        let childPrepared = try await prepared(childFixture, calls: calls).applyingCapabilityRestriction(childScope)
        let child = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try child.inheritCapabilityRestriction(from: parent)
        try await child.prepareExplicitSelections(using: childPrepared)
        #expect(child.permitsToolAlias(childFixture.selectedAlias))
        #expect(!child.permitsToolAlias(childFixture.otherAlias))
        let allowed = await childPrepared.execute(alias: childFixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: child))
        let wrongIdentity = await childPrepared.execute(alias: childFixture.otherAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: child))
        #expect(allowed?.modelText == "recorded" && wrongIdentity?.outcome == .rejectedByAvailability)
        parent.revokeCapabilityRestriction()
        let revoked = await childPrepared.execute(alias: childFixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: child))
        #expect(revoked?.outcome == .rejectedByAvailability && calls.names.count == 1)
        #expect(!child.permitsToolAlias(childFixture.selectedAlias))
    }

    @Test func inheritedRestrictionCannotOutliveItsOriginalParent() async throws {
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        var parent: AssistantCapabilitySession? = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await parent!.prepareExplicitSelections(using: restricted)
        weak var observedParent = parent
        let child = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try child.inheritCapabilityRestriction(from: parent!)
        try await child.prepareExplicitSelections(using: restricted)
        #expect(child.permitsToolAlias(fixture.selectedAlias))
        parent = nil
        #expect(observedParent == nil)
        let result = await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: child))
        #expect(result?.outcome == .rejectedByAvailability && calls.names.isEmpty)
        #expect(!child.permitsToolAlias(fixture.selectedAlias))
    }

    @Test func cancelledChildInvocationCannotDispatchOrRevokeItsParent() async throws {
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let parent = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await parent.prepareExplicitSelections(using: restricted)
        let child = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try child.inheritCapabilityRestriction(from: parent)
        try await child.prepareExplicitSelections(using: restricted)
        let invocation = Task { @MainActor in
            await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
                context: .init(localeIdentifier: "en", capabilitySession: child))
        }
        invocation.cancel()
        let result = await invocation.value
        #expect(result?.outcome == .rejectedByAvailability && calls.names.isEmpty)
        try parent.requireCurrentCapabilityRestriction()
        let originalParent = await restricted.execute(alias: fixture.selectedAlias, argumentsJSON: "{}",
            context: .init(localeIdentifier: "en", capabilitySession: parent))
        #expect(originalParent?.modelText == "recorded" && calls.names.count == 1)
    }

    @Test func resolutionAndResetCannotReopenRemovedPermissions() async throws {
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected, fixture.other]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let session = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await session.prepareExplicitSelections(using: restricted)
        try session.bindCapabilityRestriction(attachments: selection,
            routes: [fixture.selectedAlias: fixture.selectedIdentity], skills: [])
        try await session.prepareExplicitSelections(using: restricted)
        #expect(session.permitsToolAlias(fixture.selectedAlias) && !session.permitsToolAlias(fixture.otherAlias))
        session.reset()
        await #expect(throws: HanlinHostError.self) { try await session.prepareExplicitSelections(using: restricted) }
        #expect(!session.permitsToolAlias(fixture.selectedAlias) && session.exposedToolAliases.isEmpty)
        #expect(calls.names.isEmpty)
    }

    @Test func mcpManagementCannotExpandOrRestoreARestrictedRequest() async throws {
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let chat = UUID(), first = UUID(), second = UUID()
        let session = AssistantCapabilitySession(chatID: chat.uuidString, isTemporaryChat: true,
            capabilityRestriction: selection)
        try await session.prepareExplicitSelections(using: restricted)
        session.boundToolScope = .init(chatID: chat, mcpServerIDs: [first], mcpGloballyEnabled: true,
            isTemporaryChat: true, capabilityRestriction: selection)
        session.reconcileManagedMCPSelection(second, from: .init(chatID: chat,
            mcpServerIDs: [first, second], mcpGloballyEnabled: true, isTemporaryChat: true))
        #expect(session.boundToolScope?.mcpServerIDs == [first])
        session.reconcileManagedMCPSelection(first, from: .init(chatID: chat,
            mcpServerIDs: [], mcpGloballyEnabled: true, isTemporaryChat: true))
        #expect(!session.permitsToolAlias(fixture.selectedAlias))
        session.reconcileManagedMCPSelection(first, from: .init(chatID: chat,
            mcpServerIDs: [first], mcpGloballyEnabled: true, isTemporaryChat: true))
        #expect(session.boundToolScope?.mcpServerIDs.isEmpty == true)
        #expect(!session.permitsToolAlias(fixture.selectedAlias) && calls.names.isEmpty)
    }

    @Test func skillRestrictionUsesOriginalPreferredAliasesAndInvocationPolicy() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-restricted-skill-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let catalog = HanlinSkillCatalog()
        let id = try HanlinSkillID(validating: "ask-restricted-original-skill")
        let skill = try HanlinSkillDescriptor(id: id, title: "Original instruction fixture",
            summary: "Uses the existing Skill catalog and store", instructions: .inline("Original instructions"),
            preferredToolIDs: ["available-original-alias", "not-admitted-by-the-provider"])
        catalog.register(descriptor: skill)
        let descriptor = HanlinComposerCapabilityDescriptor(reference: .init(kind: .skill,
            sourceID: "hanlin.skills", capabilityID: id.rawValue, revision: "original-fixture-source"),
            title: "Original instruction fixture")
        let selected = [descriptor.makeAttachment()]
        let resolved = try await HanlinComposerCapabilities.resolveRestriction(selected,
            availableAliases: ["available-original-alias"], resolveAliases: { _ in
                Issue.record("A Skill must use its original preferred aliases, not a fabricated tool route")
                return []
            }, catalog: catalog, store: store, capabilityCatalog: [descriptor])
        #expect(resolved.skills == [id] && resolved.aliases == ["available-original-alias"])
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        await #expect(throws: HanlinComposerCapabilityError.self) {
            _ = try await HanlinComposerCapabilities.resolveRestriction(selected,
                availableAliases: ["available-original-alias"], resolveAliases: { _ in [] },
                catalog: catalog, store: store, capabilityCatalog: [descriptor])
        }
    }

    @Test func unselectedSkillsCannotLoadInstructionsResourcesOrToolHints() async throws {
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let session = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await session.prepareExplicitSelections(using: restricted)
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-unselected-skill-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let catalog = HanlinSkillCatalog()
        let id = try HanlinSkillID(validating: "ask-unselected-original-skill")
        var resourceReads = 0
        let skill = try HanlinSkillDescriptor(id: id, title: "Unselected original fixture",
            summary: "Must stay outside this request", instructions: .inline("UNSELECTED_INSTRUCTIONS"),
            preferredToolIDs: [fixture.otherAlias])
        catalog.register(descriptor: skill, resourceResolver: { _ in resourceReads += 1; return nil })
        session.recordSkillLoaded(id: id, instructionText: "UNSELECTED_INSTRUCTIONS", preferredToolIDs: [fixture.otherAlias])
        let load = await LoadSkillTool.execute(argumentsJSON: #"{"skill_id":"ask-unselected-original-skill"}"#,
            session: session, catalog: catalog, store: store)
        let read = await ReadSkillResourceTool.execute(argumentsJSON:
            #"{"skill_id":"ask-unselected-original-skill","relative_path":"guide.md"}"#,
            session: session, catalog: catalog, store: store)
        #expect(load.hasPrefix("Error:") && read.hasPrefix("Error:"))
        #expect(!load.contains("UNSELECTED_INSTRUCTIONS") && resourceReads == 0)
        #expect(session.loadedSkillIDs.isEmpty && session.loadedSkillInstructions.isEmpty)
        #expect(!session.activeSkillToolHints.contains(fixture.otherAlias) && calls.names.isEmpty)
    }

    @Test func selectedWorkflowCannotAcquireTheProfilesRawAppleAPIPermission() async throws {
        // The exact final-dispatch gate used after the workflow receipt lookup
        // must distinguish legacy defaults from both explicit restrictions.
        let unrestricted = AssistantCapabilitySession(isTemporaryChat: true)
        try unrestricted.requireUnrestrictedAppleAPI()
        let empty = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: [])
        try empty.bindCapabilityRestriction(attachments: [], routes: [:], skills: [])
        #expect(throws: HanlinHostError.self) { try empty.requireUnrestrictedAppleAPI() }
        let fixture = try fixture(), calls = Calls(), selection = [fixture.selected]
        let restricted = try await prepared(fixture, calls: calls).applyingCapabilityRestriction(scope(selection))
        let parent = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try await parent.prepareExplicitSelections(using: restricted)
        let child = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: selection)
        try child.inheritCapabilityRestriction(from: parent)
        try await child.prepareExplicitSelections(using: restricted)
        #expect(throws: HanlinHostError.self) { try child.requireUnrestrictedAppleAPI() }
        parent.revokeCapabilityRestriction()
        await Task.yield()
        #expect(throws: HanlinHostError.self) { try child.requireUnrestrictedAppleAPI() }
        #expect(calls.names.isEmpty)
    }

    @Test func instructionLoaderCannotPublishAfterItsSelectedParentIsRevoked() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-suspended-skill-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try await selectedSkillFixture(root: root), suspension = Suspension()
        fixture.catalog.register(descriptor: fixture.skill, instructionLoader: {
            await suspension.wait()
            return "REVOKED_PRIVATE_INSTRUCTIONS"
        })
        let task = Task { @MainActor in
            await LoadSkillTool.execute(argumentsJSON: "{\"skill_id\":\"\(fixture.skill.id.rawValue)\"}",
                session: fixture.child, catalog: fixture.catalog, store: fixture.store)
        }
        await suspension.waitUntilEntered()
        fixture.parent.revokeCapabilityRestriction()
        suspension.resume()
        let result = await task.value
        #expect(result.hasPrefix("Error:") && !result.contains("REVOKED_PRIVATE_INSTRUCTIONS"))
        #expect(fixture.child.loadedSkillIDs.isEmpty && fixture.child.loadedSkillInstructions.isEmpty)
    }

    @Test func cancelledInstructionLoadCannotPublishOrRevokeItsParent() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-cancelled-skill-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try await selectedSkillFixture(root: root), suspension = Suspension()
        fixture.catalog.register(descriptor: fixture.skill, instructionLoader: {
            await suspension.wait()
            return "CANCELLED_PRIVATE_INSTRUCTIONS"
        })
        let task = Task { @MainActor in
            await LoadSkillTool.execute(argumentsJSON: "{\"skill_id\":\"\(fixture.skill.id.rawValue)\"}",
                session: fixture.child, catalog: fixture.catalog, store: fixture.store)
        }
        await suspension.waitUntilEntered()
        task.cancel()
        suspension.resume()
        let result = await task.value
        #expect(result.hasPrefix("Error:") && !result.contains("CANCELLED_PRIVATE_INSTRUCTIONS"))
        #expect(fixture.child.loadedSkillIDs.isEmpty && fixture.child.loadedSkillInstructions.isEmpty)
        try fixture.parent.requireCurrentCapabilityRestriction()
        #expect(fixture.parent.permitsSkill(fixture.skill.id))
    }

    @Test func explicitSelectionPreparationCannotPublishAfterItsParentIsRevoked() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-revoked-preparation-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try await selectedSkillFixture(root: root), suspension = Suspension()
        fixture.catalog.register(descriptor: fixture.skill, instructionLoader: {
            await suspension.wait()
            return "REVOKED_PREPARED_INSTRUCTIONS"
        })
        let task = Task { @MainActor in
            do {
                try await fixture.child.prepareExplicitSelections(availableAliases: [], resolveAliases: { _ in [] },
                    catalog: fixture.catalog, store: fixture.store)
                return false
            } catch { return true }
        }
        await suspension.waitUntilEntered()
        fixture.parent.revokeCapabilityRestriction()
        suspension.resume()
        #expect(await task.value)
        #expect(fixture.child.loadedSkillIDs.isEmpty && fixture.child.loadedSkillInstructions.isEmpty)
        #expect(fixture.child.explicitSelectionInstruction == nil)
    }

    @Test func originalResourceResolverCannotReadAfterRevokingItsSelectedOwner() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ask-revoked-resource-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try await selectedSkillFixture(root: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let resource = root.appending(path: "private.txt")
        try Data("REVOKED_PRIVATE_RESOURCE".utf8).write(to: resource)
        var resolutions = 0
        fixture.catalog.register(descriptor: fixture.skill, resourceResolver: { path in
            #expect(path == "private.txt")
            resolutions += 1
            fixture.parent.revokeCapabilityRestriction()
            return resource
        })
        fixture.child.recordSkillLoaded(id: fixture.skill.id, instructionText: "Original selected fixture", preferredToolIDs: [])
        #expect(fixture.child.isSkillLoaded(fixture.skill.id))
        let result = await ReadSkillResourceTool.execute(argumentsJSON:
            "{\"skill_id\":\"\(fixture.skill.id.rawValue)\",\"relative_path\":\"private.txt\"}",
            session: fixture.child, catalog: fixture.catalog, store: fixture.store)
        #expect(resolutions == 1 && result.hasPrefix("Error:"))
        #expect(!result.contains("REVOKED_PRIVATE_RESOURCE"))
        #expect(fixture.child.loadedSkillIDs.isEmpty && fixture.child.loadedSkillInstructions.isEmpty)
    }

    private struct SelectedSkillFixture {
        let skill: HanlinSkillDescriptor
        let catalog: HanlinSkillCatalog
        let store: SkillStore
        let parent: AssistantCapabilitySession
        let child: AssistantCapabilitySession
    }

    private func selectedSkillFixture(root: URL) async throws -> SelectedSkillFixture {
        let descriptor = try #require(HanlinComposerCapabilities.catalog().first { $0.reference.kind == .skill })
        let skill = try #require(HanlinSkillCatalog.shared.resolve(rawID: descriptor.reference.capabilityID))
        let catalog = HanlinSkillCatalog(), store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        catalog.register(descriptor: skill)
        let selections = [descriptor.makeAttachment()]
        let resolved = try await HanlinComposerCapabilities.resolveRestriction(selections,
            availableAliases: [], resolveAliases: { _ in [] }, catalog: catalog, store: store)
        #expect(resolved.skills == [skill.id] && resolved.aliases.isEmpty)
        let parent = AssistantCapabilitySession(isTemporaryChat: true,
            capabilityAttachments: selections, capabilityRestriction: selections)
        try parent.bindCapabilityRestriction(attachments: selections, routes: [:], skills: resolved.skills)
        let child = AssistantCapabilitySession(isTemporaryChat: true,
            capabilityAttachments: selections, capabilityRestriction: selections)
        try child.inheritCapabilityRestriction(from: parent)
        try child.bindCapabilityRestriction(attachments: selections, routes: [:], skills: resolved.skills)
        return .init(skill: skill, catalog: catalog, store: store, parent: parent, child: child)
    }

    @MainActor private final class Suspension {
        private var entered = false
        private var pending: CheckedContinuation<Void, Never>?
        private var observer: CheckedContinuation<Void, Never>?

        func wait() async {
            await withCheckedContinuation { continuation in
                pending = continuation
                entered = true
                observer?.resume()
                observer = nil
            }
        }

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { observer = $0 }
        }

        func resume() {
            pending?.resume()
            pending = nil
        }
    }

    @MainActor private final class Calls {
        var names: [String] = []
        var arguments: [String] = []
    }

    private struct Fixture {
        let selected: HanlinCapabilityAttachment
        let other: HanlinCapabilityAttachment
        let selectedAlias: String
        let otherAlias: String
        let selectedIdentity: HanlinLogicalToolID
        let authority: HanlinCanonicalToolAuthority
    }

    private func fixture(selectedAlias: String = "ask_selected_search", otherAlias: String = "ask_other_calculator") throws -> Fixture {
        let catalog = NativeToolCatalog.shared
        let descriptors = HanlinComposerCapabilities.catalog()
        var sources: [HanlinCanonicalToolAuthority.NativeSource] = []
        var attachments: [HanlinCapabilityAttachment] = []
        for (name, alias) in [("sefaria_search", selectedAlias), ("quick_calculate", otherAlias)] {
            let entry = try #require(catalog.entry(named: name))
            let tool = try #require(catalog.tool(named: name, enabledOnly: false))
            let provider = try NativeToolCanonicalShadowAdapter.providerInstanceID(for: entry)
            let descriptor = try #require(descriptors.first {
                $0.reference.kind == .tool && $0.reference.sourceID == provider.rawValue && $0.reference.capabilityID == name
            })
            var attachment = descriptor.makeAttachment()
            if name == "sefaria_search" { attachment.setValue(.integer(2), forKey: "limit") }
            try HanlinComposerCapabilities.validate([attachment], catalog: descriptors)
            attachments.append(attachment)
            sources.append(.init(entry: entry, canonicalSchema: tool.openAIToolSchema(),
                modelSchema: tool.openAIToolSchema(), preferredAlias: alias))
        }
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: sources, mcpTools: [])
        let selected = try #require(authority.resolution(alias: selectedAlias))
        return Fixture(selected: attachments[0], other: attachments[1], selectedAlias: selectedAlias,
            otherAlias: otherAlias, selectedIdentity: selected.route.logicalToolID, authority: authority)
    }

    private func prepared(_ fixture: Fixture, calls: Calls) -> AssistantToolBridge.PreparedTools {
        .init(authority: fixture.authority, executors: .init(executeNative: { _, name, arguments, _ in
            calls.names.append(name); calls.arguments.append(arguments)
            return NativeToolResult(modelText: "recorded")
        }, executeScripting: { _, _ in
            Issue.record("No script belongs to the original selected native fixture")
            return NativeToolResult(modelText: "unexpected", outcome: .failed)
        }))
    }

    private func scope(_ restriction: [HanlinCapabilityAttachment]?) -> AssistantToolRequestScope {
        .init(chatID: nil, mcpServerIDs: [], mcpGloballyEnabled: false,
            isTemporaryChat: true, capabilityAttachments: restriction ?? [], capabilityRestriction: restriction)
    }

    private func schemaNames(_ schemas: [[String: Any]]) -> Set<String> {
        Set(schemas.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
    }
}

/// These cases exercise the original SwiftData rows, canonical transient store,
/// stream projection and main-queue presentation writer. No external provider
/// endpoint is called; the original engine and request pipeline use local HTTP bytes.
@MainActor
@Suite("Ask Hanlin temporary conversation ownership", .serialized)
struct HanlinAskTemporaryConversationTests {
    @Test func twoActualControllerTurnsReuseTheSameTransientCanonicalHistory() async throws {
        try await withFixture { f in
            // Select the original SDK route while leaving tool invocation disabled.
            f.model.supportsToolUse = true
            try #require(f.model.agentCapabilities.supportsNativeToolCalling)
            let owner = try f.create(), host = UUID().uuidString.lowercased() + ".temporary-owner.invalid"
            HanlinAskTemporaryURLProtocol.configure(host: host, answers: ["First original answer", "Second original answer"])
            defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
            f.provider.requestURL = "https://" + host + "/v1/chat/completions"
            try f.context.save()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [HanlinAskTemporaryURLProtocol.self]
            var first: HanlinConversationController? = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            weak var released = first
            let stream = try #require(first).send(.init(text: "First original question", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original temporary owner acceptance", userInitiated: false))
            for try await _ in stream { }
            #expect(first?.state == .completed)
            #expect(first?.messages.contains { $0.text == "First original answer" } == true)
            try #require(owner.sessionOwner.session != nil)
            let before = try #require(try owner.sessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true))
            #expect(!before.entries.isEmpty)
            first = nil
            #expect(released == nil)
            let second = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            let followup = try second.send(.init(text: "Second original question", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original temporary owner acceptance", userInitiated: false))
            for try await _ in followup { }
            let bodies = HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies
            #expect(second.state == .completed && bodies.count == 2)
            let continuationBody = String(decoding: try #require(bodies.last), as: UTF8.self)
            #expect(continuationBody.contains("First original question") && continuationBody.contains("First original answer"))
            #expect(continuationBody.contains("Second original question"))
            #expect(second.messages.filter { $0.role == "assistant" }.map(\.text) == ["First original answer", "Second original answer"])
            let after = try #require(try owner.sessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true))
            #expect(after.revision > before.revision && after.entries.count > before.entries.count)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func twoPlainTextControllerTurnsReuseTheSameDetachedHistory() async throws {
        try await withFixture { f in
            try #require(!f.model.supportsToolUse && !f.model.agentCapabilities.supportsNativeToolCalling)
            let owner = try f.create(), host = UUID().uuidString.lowercased() + ".temporary-owner.invalid"
            HanlinAskTemporaryURLProtocol.configure(host: host, answers: ["First plain answer", "Second plain answer"])
            defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
            f.provider.requestURL = "https://" + host + "/v1/chat/completions"
            try f.context.save()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [HanlinAskTemporaryURLProtocol.self]
            var first: HanlinConversationController? = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            weak var released = first
            let stream = try #require(first).send(.init(text: "First plain question", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original plain temporary owner acceptance", userInitiated: false))
            for try await _ in stream { }
            #expect(first?.state == .completed)
            #expect(first?.messages.contains { $0.text == "First plain answer" } == true)
            let firstRows = owner.record.messages ?? []
            #expect(firstRows.count == 2 && firstRows.allSatisfy(owner.owns))
            #expect(owner.sessionOwner.session == nil)
            first = nil
            #expect(released == nil)
            let second = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            let followup = try second.send(.init(text: "Second plain question", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original plain temporary owner acceptance", userInitiated: false))
            for try await _ in followup { }
            let bodies = HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies
            #expect(second.state == .completed && bodies.count == 2)
            let continuationBody = String(decoding: try #require(bodies.last), as: UTF8.self)
            #expect(continuationBody.contains("First plain question") && continuationBody.contains("First plain answer"))
            #expect(continuationBody.contains("Second plain question"))
            #expect(second.messages.filter { $0.role == "assistant" }.map(\.text) == ["First plain answer", "Second plain answer"])
            #expect(firstRows.allSatisfy { original in owner.record.messages?.contains { $0 === original } == true })
            #expect(owner.sessionOwner.session == nil && owner.record.agentSDKRecordData == nil)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func closeCancelsTheActualPausedProviderAndItsQueuedRichWrite() async throws {
        try await withFixture { f in
            let owner = try f.create(), host = UUID().uuidString.lowercased() + ".temporary-owner.invalid"
            HanlinAskTemporaryURLProtocol.configure(host: host, answers: ["Late answer must not return"], pauseFirst: true)
            defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
            f.provider.requestURL = "https://" + host + "/v1/chat/completions"
            try f.context.save()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [HanlinAskTemporaryURLProtocol.self]
            let controller = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            let updates = try controller.send(.init(text: "Pause this original request", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original temporary owner cancellation", userInitiated: false))
            let consumer = Task { @MainActor in for try await _ in updates { } }
            defer { consumer.cancel(); controller.stop() }
            let deadline = Date().addingTimeInterval(20)
            while HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies.isEmpty && Date() < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(controller.isRunning)
            try #require(HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies.count == 1)
            let admission = try #require(controller.lastAdmission)
            let row = try #require(owner.record.messages?.first { $0.id == admission.responseRowID })
            let rich = owner.richPresentation
            let state = try #require(rich.state(for: row, conversation: owner.record,
                conversationID: owner.conversationID, context: f.context, temporary: true))
            let originalBytes = row.presentationSnapshotData
            state.set(.string("Queued immediately before close"), for: "field")
            #expect(rich.hasPendingSnapshotWrites)
            try await f.application.closeTemporaryConversation(owner.conversationID)
            let result = await consumer.result
            if case .success = result { Issue.record("A cancelled original provider request completed successfully") }
            #expect(controller.state == .cancelled && owner.isClosed)
            #expect(row.presentationSnapshotData == originalBytes && !rich.hasPendingSnapshotWrites)
            #expect(row.text?.contains("Late answer") != true)
            #expect((owner.record.messages ?? []).isEmpty)
            #expect(!HanlinAskTemporaryURLProtocol.releasePaused(host: host))
            #expect(HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies.count == 1)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func originalModelSelectionCreatesANeverInsertedConversation() async throws {
        try await withFixture { f in
            let owner = try f.create()
            #expect(owner.record.selectedModelID == f.model.id)
            #expect(owner.record.name == "Temporary original owner")
            #expect(try f.application.temporaryConversation(owner.conversationID).id == owner.conversationID)
            #expect(throws: HanlinApplicationError.self) { try f.application.conversation(owner.conversationID) }
            #expect(throws: HanlinApplicationError.self) { try f.application.createTemporaryConversation(modelID: UUID()) }
            f.model.isHidden = true
            #expect(throws: HanlinApplicationError.self) { try f.application.createTemporaryConversation(modelID: f.model.id) }
            f.model.isHidden = false
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func originalRichSearchSplitAndCanvasProjectionRemainsDetached() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner)
            let first = projection.assistantMessage
            let resource = Resource(icon: "link", title: "Original temporary source", link: "https://example.org/temporary")
            projection.consume(StreamData(content: "Original first segment", reasoning: "<think>Original reasoning</think>",
                resources: [resource], searchEngine: "Original search", search_text: "Actual source text",
                events: [.init(type: "calendar", title: "Original event")],
                code_info: [.init(codeType: "python", code: "1 + 1", output: "2")],
                canvas_info: .init(title: "Original canvas", content: "Retained in memory", type: "text")))
            projection.consume(StreamData(splitMarkers: .init(groupID: first.groupID,
                modelName: "temporary-model", modelDisplayName: "Temporary model")))
            projection.consume(StreamData(content: "Original second segment", errorInfo: "length"))
            try projection.finish()
            #expect(projection.completionStatus == "completed")
            #expect(first.text == "Original first segment")
            #expect(first.reasoning?.contains("<think>") == false)
            #expect(first.resources?.first?.link == resource.link)
            #expect(first.events?.first?.title == "Original event")
            #expect(first.codeBlockData?.first?.output == "2")
            #expect(owner.record.canvas?.content == "Retained in memory")
            #expect(owner.record.canvas?.history == ["Retained in memory"])
            #expect(projection.messages.filter { $0.role == "assistant" }.count == 2)
            #expect(projection.messages.contains { $0.role == "search" && $0.text == "Actual source text" })
            #expect(projection.messages.contains { $0.role == "information" })
            #expect(owner.record.messages?.map(\.id) == projection.messages.map(\.id))
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func originalFailureProjectionCannotInsertTemporaryRows() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner)
            projection.fail(FixtureFailure())
            try projection.requireNoPersistenceFailure()
            #expect(projection.assistantMessage.role == "error")
            #expect(projection.assistantMessage.text?.contains("Original temporary failure") == true)
            #expect(projection.groupBeginMessage.agentRun?.status == .failed)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func originalCancellationKeepsItsNoticeWithoutSaving() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner)
            projection.consume(StreamData(content: "Partial original answer"))
            projection.cancel()
            try projection.requireNoPersistenceFailure()
            #expect(projection.completionStatus == "cancelled")
            #expect(projection.groupBeginMessage.agentRun?.status == .cancelled)
            #expect(projection.messages.last?.role == "information")
            #expect(projection.messages.last?.text?.contains("🛑") == true)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func controllerRecreationKeepsTheOriginalCanonicalStoreAndScene() async throws {
        try await withFixture { f in
            let owner = try f.create()
            var first: HanlinConversationController? = try f.application.temporaryConversationController(owner.conversationID)
            weak var released = first
            let originalSessionOwner = try #require(first).sessionOwner
            let scene = owner.sceneID
            try await originalSessionOwner.restoreHistory(conversation: owner.record, conversationID: owner.conversationID,
                sceneID: scene, temporary: true, modelContext: f.context)
            let replacement = try originalSessionOwner.clearHistory(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true, replacementText: "Original transient revision")
            try owner.admit(replacement)
            try owner.replaceProjection([replacement])
            let before = try #require(try originalSessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true))
            first = nil
            #expect(released == nil)
            let second = try f.application.temporaryConversationController(owner.conversationID)
            #expect(second.isTemporary && second.sessionOwner === originalSessionOwner && owner.sceneID == scene)
            try await second.sessionOwner.restoreHistory(conversation: owner.record, conversationID: owner.conversationID,
                sceneID: scene, temporary: true, modelContext: f.context)
            #expect(try second.sessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true) == before)
            #expect(second.messages.first?.text == "Original transient revision")
            #expect(owner.record.agentSDKRecordData == nil)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func sameIdentifiersAndReparentingCannotTransferTemporaryOwnership() async throws {
        try await withFixture { f in
            let first = try f.create(), second = try f.create()
            let projection = try f.projection(first), row = projection.assistantMessage
            let replacement = ChatMessages(role: "assistant", text: "Foreign same ID", record: first.record)
            replacement.id = row.id
            #expect(throws: HanlinHostError.self) { try first.admit(replacement) }
            row.record = second.record
            #expect(throws: HanlinHostError.self) { try second.admit(row) }
            row.record = first.record
            let foreignContext = ModelContext(f.application.modelContainer)
            #expect(throws: HanlinHostError.self) {
                try first.performMutation(on: first.record, in: foreignContext) { _ in row.text = "Wrong context" }
            }
            #expect(row.text == "")
            replacement.record = nil
            try first.replaceProjection([row])
            try second.replaceProjection([])
            try f.verifyNeverInserted(first)
            try f.verifyNeverInserted(second)
        }
    }

    @Test func closeRevokesTheLeaseAndJoinsItsActualRetainedProducer() async throws {
        try await withFixture { f in
            let owner = try f.create(), gate = TailGate()
            let lease = try HanlinConversationRunLease.acquire(container: f.application.modelContainer,
                conversationID: owner.conversationID)
            defer { lease.release(); gate.release() }
            let producer = Task { @MainActor in await gate.wait() }
            owner.trackRetirement(producer)
            for _ in 0..<1_000 where !gate.entered { await Task.yield() }
            try #require(gate.entered)
            var finished = false
            let close = Task { @MainActor in
                try await f.application.closeTemporaryConversation(owner.conversationID)
                finished = true
            }
            for _ in 0..<1_000 where !owner.isClosed { await Task.yield() }
            #expect(owner.isClosed && lease.isRevoked && !finished)
            #expect(throws: HanlinHostError.self) { try owner.requireCurrent() }
            gate.release()
            try await close.value
            #expect(finished && gate.finished)
            #expect(throws: HanlinApplicationError.self) { try f.application.temporaryConversation(owner.conversationID) }
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func closeClearsOriginalTransientChildrenSecretsAndCanonicalHistory() async throws {
        try await withFixture { f in
            let owner = try f.create()
            try await owner.sessionOwner.restoreHistory(conversation: owner.record, conversationID: owner.conversationID,
                sceneID: owner.sceneID, temporary: true, modelContext: f.context)
            let replacement = try owner.sessionOwner.clearHistory(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true, replacementText: "Original temporary history")
            try owner.admit(replacement)
            try owner.replaceProjection([replacement])
            let before = try #require(try owner.sessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true))
            let childID = UUID()
            let child = HanlinAppConversationStore(context: f.context, conversation: owner.record, namespace: owner.namespace,
                conversationID: owner.conversationID, temporary: true, childConversationID: childID)
            try await child.save(.init(namespace: owner.namespace, conversationID: childID,
                revision: 0, draft: "Original child state"), replacing: nil)
            owner.record.agentTransientWorkflowSecrets["owned-test-secret"] = Data([1, 2, 3])
            #expect(owner.record.agentTransientChildSDKRecordsData != nil)
            try await f.application.closeTemporaryConversation(owner.conversationID)
            let after = try #require(try owner.sessionOwner.canonicalPresentationSnapshot(conversation: owner.record,
                conversationID: owner.conversationID, modelContext: f.context, temporary: true))
            #expect(after.revision == before.revision + 1 && after.entries.isEmpty && after.draft.isEmpty)
            #expect((owner.record.messages ?? []).isEmpty)
            #expect(owner.record.agentSDKRecordData == nil)
            #expect(owner.record.agentTransientChildSDKRecordsData == nil && owner.record.agentTransientWorkflowSecrets.isEmpty)
            await #expect(throws: HanlinHostError.self) {
                try await child.save(.init(namespace: owner.namespace, conversationID: childID,
                    revision: 1, draft: "Late child must not return"), replacing: 0)
            }
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func closedControllerAndProjectionCannotReopenOrWriteTheirRows() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner)
            let controller = try f.application.temporaryConversationController(owner.conversationID)
            let row = projection.assistantMessage
            projection.consume(StreamData(content: "Before close"))
            try await f.application.closeTemporaryConversation(owner.conversationID)
            #expect(throws: HanlinHostError.self) { try controller.refreshHistory() }
            #expect(throws: HanlinHostError.self) { try controller.send(.init(text: "Cannot send after close")) }
            projection.consume(StreamData(content: " must not appear"))
            #expect(throws: HanlinHostError.self) { try projection.finish() }
            projection.cancel()
            projection.fail(FixtureFailure())
            #expect(row.text == "Before close" && row.role == "assistant")
            #expect((owner.record.messages ?? []).isEmpty)
            #expect(throws: HanlinApplicationError.self) { try f.application.temporaryConversationController(owner.conversationID) }
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func originalRichWriterUsesTheBoundApplicationAndDetachedRows() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner), rich = owner.richPresentation
            let row = projection.assistantMessage
            let state = try #require(rich.state(for: row, conversation: owner.record,
                conversationID: owner.conversationID, context: f.context, temporary: true))
            state.set(.string("Actual original rich state"), for: "field")
            try await rich.drainSnapshotWrites()
            let bytes = try #require(row.presentationSnapshotData)
            let snapshot = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(snapshot.identity.appID == f.application.configuration.appIdentifier)
            #expect(snapshot.identity.messageID == row.id && snapshot.identity.conversationID == owner.conversationID)
            #expect(rich.state(for: row, conversation: owner.record, conversationID: owner.conversationID,
                context: f.context, temporary: true) === state)
            rich.select("hanlin.research", conversation: owner.record, conversationID: owner.conversationID,
                context: f.context, temporary: true)
            #expect(try rich.profile(for: owner.record, conversationID: owner.conversationID).profile.id == "hanlin.research")
            let assignment = owner.record.presentationAssignmentData
            try await f.application.closeTemporaryConversation(owner.conversationID)
            rich.select("hanlin.standard", conversation: owner.record, conversationID: owner.conversationID,
                context: f.context, temporary: true)
            #expect(owner.record.presentationAssignmentData == assignment)
            #expect(rich.state(for: row, conversation: owner.record, conversationID: owner.conversationID,
                context: f.context, temporary: true) == nil)
            #expect(row.presentationSnapshotData == bytes)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func closeCancelsTheAlreadyQueuedInitialSnapshot() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner), rich = owner.richPresentation
            let row = projection.assistantMessage
            let state = try #require(rich.state(for: row, conversation: owner.record,
                conversationID: owner.conversationID, context: f.context, temporary: true))
            #expect(rich.hasPendingSnapshotWrites && row.presentationSnapshotData == nil)
            try await f.application.closeTemporaryConversation(owner.conversationID)
            #expect(!rich.hasPendingSnapshotWrites && row.presentationSnapshotData == nil)
            state.set(.string("Retired original field"), for: "field")
            #expect(!rich.hasPendingSnapshotWrites && row.presentationSnapshotData == nil)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func sameMessageIdentifierCannotBorrowACachedRichState() async throws {
        try await withFixture { f in
            let owner = try f.create(), projection = try f.projection(owner), rich = owner.richPresentation
            let row = projection.assistantMessage
            _ = try #require(rich.state(for: row, conversation: owner.record,
                conversationID: owner.conversationID, context: f.context, temporary: true))
            try await rich.drainSnapshotWrites()
            let replacement = ChatMessages(role: "assistant", text: "Same ID, different original object", record: owner.record)
            replacement.id = row.id
            #expect(rich.state(for: replacement, conversation: owner.record,
                conversationID: owner.conversationID, context: f.context, temporary: true) == nil)
            #expect(replacement.presentationSnapshotData == nil)
            replacement.record = nil
            try owner.replaceProjection([row])
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func temporaryStorageRetainsTheVersionedOriginalResponseValue() throws {
        var value = HanlinAskResultEnvelope(schemaVersion: 1, status: .success,
            response: "Original response with files and context", conversationID: UUID(),
            modelID: "original-temporary-model", modelRecordID: UUID(), agentID: nil, messages: [])
        let legacyBytes = try value.jsonData()
        let legacy = try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: legacyBytes)
        #expect(legacy.conversationStorage == nil)
        #expect(try HanlinAskResponseEntity(legacy).conversationStorage == .saved)
        value.conversationStorage = .temporary
        value.status = .finish
        let entity = try HanlinAskResponseEntity(value)
        let returned = try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: Data(entity.responseJSON.utf8))
        #expect(returned == value && returned.schemaVersion == 1)
        #expect(entity.conversationStorage == .temporary && entity.status == "finish")
        #expect(entity.response == value.response && entity.conversationID == value.conversationID.uuidString)
    }

    @Test func temporaryModelReadUsesTheOriginalCurrentSelectionPolicy() async throws {
        try await withFixture { f in
            let owner = try f.create()
            #expect(try f.application.selectedModel(forTemporaryConversation: owner.conversationID)?.id == f.model.id)
            f.model.isHidden = true
            #expect(throws: HanlinApplicationModelConfigurationError.self) {
                try f.application.selectedModel(forTemporaryConversation: owner.conversationID)
            }
            f.model.isHidden = false
            try await f.application.closeTemporaryConversation(owner.conversationID)
            #expect(throws: HanlinApplicationError.self) {
                try f.application.selectedModel(forTemporaryConversation: owner.conversationID)
            }
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func publicAskRejectsCrossStorageUnknownAndClosedConversationIDs() async throws {
        try await withFixture { f in
            let owner = try f.create()
            let savedID = try f.application.createConversation(modelID: f.model.id)
            let saved = try f.application.record(savedID)
            defer { f.context.delete(saved); try? f.context.save() }
            for (id, storage) in [(owner.conversationID, HanlinAskConversationStorage.saved),
                                  (savedID, .temporary), (UUID(), .temporary)] {
                do {
                    _ = try await runAsk(f, id: id, storage: storage)
                    Issue.record("An unknown or cross-storage conversation was admitted")
                } catch HanlinApplicationError.conversationNotFound(let missing) { #expect(missing == id) }
            }
            #expect(!owner.isClosed && owner.record.messages?.isEmpty != false)
            #expect(try f.application.conversation(savedID).id == savedID)
            try await f.application.closeTemporaryConversation(owner.conversationID)
            do {
                _ = try await runAsk(f, id: owner.conversationID, storage: .temporary)
                Issue.record("A closed temporary conversation was recreated")
            } catch HanlinApplicationError.conversationNotFound(let missing) { #expect(missing == owner.conversationID) }
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func rejectedInputRemovesOnlyItsReservedTemporaryCopies() async throws {
        try await withFixture { f in
            let owner = try f.create()
            let input = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            let bytes = Data("Caller-owned input survives rejection".utf8)
            try bytes.write(to: input)
            defer { try? FileManager.default.removeItem(at: input) }
            let prefix = "HanlinConversation-" + owner.sceneID.uuidString + "-"
            let before = try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
                .filter { $0.hasPrefix(prefix) }
            let files = [IntentFile(fileURL: input, type: .plainText),
                         IntentFile(data: Data([1, 2, 3]), filename: "image.png", type: .png)]
            do {
                _ = try await runAsk(f, id: owner.conversationID, storage: .temporary, files: files)
                Issue.record("A model without image input accepted a supplied image")
            } catch HanlinAskError.unsupportedImages { }
            let after = try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
                .filter { $0.hasPrefix(prefix) }
            #expect(after == before && !owner.isClosed && owner.record.messages?.isEmpty != false)
            #expect(try Data(contentsOf: input) == bytes)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func ownedInputCopiesRemainReadableUntilTheOriginalProducerIsJoined() async throws {
        try await withFixture { f in
            let owner = try f.create()
            let input = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            let bytes = Data("Original copied input".utf8)
            try bytes.write(to: input)
            defer { try? FileManager.default.removeItem(at: input) }
            let directory = try owner.reserveAttachmentDirectory()
            let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(fileURL: input, type: .plainText)],
                                                             ownedDirectory: directory)
            let copied = try #require(prepared.documents.first)
            let copiedIsOwned = try owner.ownsAttachment(copied)
            let sourceIsOwned = try owner.ownsAttachment(input)
            #expect(copied != input && copiedIsOwned && !sourceIsOwned)
            let gate = TailGate()
            let producer = Task { @MainActor in await gate.wait() }
            owner.trackRetirement(producer)
            defer { gate.release() }
            while !gate.entered { await Task.yield() }
            var returned = false
            let closing = Task { @MainActor in
                try await f.application.closeTemporaryConversation(owner.conversationID)
                returned = true
            }
            while !owner.isClosed { await Task.yield() }
            #expect(!returned && !gate.finished)
            #expect(try Data(contentsOf: copied) == bytes)
            gate.release()
            try await closing.value
            #expect(returned && gate.finished && !FileManager.default.fileExists(atPath: directory.path))
            #expect(try Data(contentsOf: input) == bytes)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func replacingAnOwnedPathCannotAuthorizeDeletingAnotherDirectory() async throws {
        try await withFixture { f in
            let owner = try f.create(), manager = FileManager.default
            let directory = try owner.reserveAttachmentDirectory()
            let moved = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let original = directory.appendingPathComponent("original.txt")
            try Data("Original private copy".utf8).write(to: original)
            try manager.moveItem(at: directory, to: moved)
            defer { try? manager.removeItem(at: directory); try? manager.removeItem(at: moved) }
            try manager.createDirectory(at: directory, withIntermediateDirectories: false)
            let replacement = directory.appendingPathComponent("different.txt")
            try Data("Different directory identity".utf8).write(to: replacement)
            #expect(throws: HanlinHostError.self) { try owner.discardUnadmittedAttachmentDirectory(directory) }
            #expect(manager.fileExists(atPath: replacement.path))
            #expect(manager.fileExists(atPath: moved.appendingPathComponent("original.txt").path))
            try manager.removeItem(at: directory)
            try manager.moveItem(at: moved, to: directory)
            try owner.discardUnadmittedAttachmentDirectory(directory)
            #expect(!manager.fileExists(atPath: directory.path) && !owner.isClosed)
        }
    }

    @Test func anOlderResultCannotCloseANewerControllersPreAdmissionRequest() async throws {
        try await withFixture { f in
            let owner = try f.create()
            let (original, oldTicket) = try await completedFrontDoorController(f, owner: owner)
            let host = UUID().uuidString.lowercased() + ".temporary-front.invalid"
            HanlinAskTemporaryURLProtocol.configure(host: host, answers: ["Late newer response"], pauseFirst: true)
            defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
            f.provider.requestURL = "https://" + host + "/v1/chat/completions"
            try f.context.save()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [HanlinAskTemporaryURLProtocol.self]
            let replacement = try HanlinConversationController(application: f.application,
                conversationID: owner.conversationID, temporaryOwner: owner,
                chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
            let updates = try replacement.send(.init(text: "New original turn", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original temporary front-door acceptance", userInitiated: false))
            let current = try HanlinAskTemporaryRequestLifetime(application: f.application, controller: replacement, owner: owner)
            #expect(replacement.state == .preparing && replacement.lastAdmission == nil)
            #expect(original.lastRequestID != replacement.lastRequestID && owner.lastRequestID == replacement.lastRequestID)
            #expect(throws: HanlinHostError.self) { try oldTicket.requireCurrent() }
            try await oldTicket.closeAfterFailureIfCurrent()
            #expect(!owner.isClosed && replacement.isRunning)
            try await current.finish()
            do { for try await _ in updates { }; Issue.record("Closed current request reported success") }
            catch is CancellationError { }
            #expect(owner.isClosed && replacement.state == .cancelled)
            #expect(!HanlinAskTemporaryURLProtocol.releasePaused(host: host))
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func returnedOwnedDocumentsSurviveFinishWithoutAdoptingOtherFiles() async throws {
        try await withFixture { f in
            let owner = try f.create(), manager = FileManager.default
            let (controller, ticket) = try await completedFrontDoorController(f, owner: owner)
            let input = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            let otherOutput = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            let alias = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-owned-alias.txt")
            let bytes = Data("Explicit returned owned document".utf8)
            try bytes.write(to: input)
            try Data("Original independently owned output".utf8).write(to: otherOutput)
            defer {
                try? manager.removeItem(at: input)
                try? manager.removeItem(at: otherOutput)
                try? manager.removeItem(at: alias)
            }
            let directory = try owner.reserveAttachmentDirectory()
            let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(fileURL: input, type: .plainText)],
                                                             ownedDirectory: directory)
            let ownedCopy = try #require(prepared.documents.first)
            try manager.createSymbolicLink(at: alias, withDestinationURL: ownedCopy)
            let outsideLink = directory.appendingPathComponent("unowned-output-link.txt")
            try manager.createSymbolicLink(at: outsideLink, withDestinationURL: otherOutput)
            let ownsAlias = try owner.ownsAttachment(alias)
            let ownsOutside = try owner.ownsAttachment(outsideLink)
            #expect(ownsAlias && !ownsOutside)
            let admission = try #require(controller.lastAdmission)
            let row = try #require(owner.record.messages?.first { $0.id == admission.responseRowID })
            try owner.performMutation(on: owner.record, in: f.context) { save in
                row.documentURLs = [ownedCopy, alias, otherOutput]
                try save()
            }
            try controller.refreshHistory()
            var original = try HanlinAskResultEnvelope.completed(conversationID: owner.conversationID,
                responseRowID: admission.responseRowID, modelRecordID: f.model.id, agentID: nil,
                state: controller.state, rows: controller.messages)
            original.conversationStorage = .temporary
            original.status = .finish
            let realMessage = try #require(original.messages.first)
            var wrongRow = original
            wrongRow.messages = [.init(id: UUID(), text: realMessage.text, documents: realMessage.documents,
                nativeUIBlocksJSON: realMessage.nativeUIBlocksJSON, presentationSnapshot: realMessage.presentationSnapshot)]
            #expect(throws: HanlinHostError.self) { try ticket.prepareReturnedDocuments(wrongRow) }
            let returned = try ticket.prepareReturnedDocuments(original)
            defer { returned.copies?.discardUnadmitted() }
            let documents = try #require(returned.output.messages.first).documents
            try #require(documents.count == 3)
            #expect(documents[0] != ownedCopy && documents[0] == documents[1])
            #expect(documents[1] != alias && documents[2] == otherOutput)
            #expect(returned.output.response == original.response && returned.output.status == .finish)
            #expect(try HanlinAskResponseEntity(returned.output).conversationStorage == .temporary)
            try await ticket.finish()
            #expect(!manager.fileExists(atPath: directory.path))
            #expect(try Data(contentsOf: documents[0]) == bytes)
            #expect(try Data(contentsOf: documents[1]) == bytes)
            #expect(try Data(contentsOf: input) == bytes)
            #expect(manager.fileExists(atPath: otherOutput.path))
            try f.verifyNeverInserted(owner)
        }
    }

    @Test func publicTemporaryReturnOnlyAcceptsPDFAndTextWithoutPrompt() async throws {
        try await withFixture { f in
            try await withPublicEntryTransport(f, answers: ["Original files-only answer"]) { host in
                let manager = FileManager.default
                let input = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try manager.createDirectory(at: input, withIntermediateDirectories: false)
                defer { try? manager.removeItem(at: input) }
                let textMarker = "PUBLIC-TEXT-" + UUID().uuidString
                let pdfMarker = "PUBLIC-PDF-" + UUID().uuidString
                let text = input.appendingPathComponent("OriginalPublicInput.txt")
                let pdf = input.appendingPathComponent("OriginalPublicInput.pdf")
                let textBytes = Data(textMarker.utf8)
                try textBytes.write(to: text)
                let pdfBytes = UIGraphicsPDFRenderer(bounds: .init(x: 0, y: 0, width: 600, height: 180))
                    .pdfData { renderer in
                        renderer.beginPage()
                        (pdfMarker as NSString).draw(at: .init(x: 16, y: 20),
                            withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
                    }
                try pdfBytes.write(to: pdf)
                var intent = try publicEntryIntent(f, storage: .temporary)
                intent.prompt = nil
                intent.files = [IntentFile(fileURL: text, type: .plainText), IntentFile(fileURL: pdf, type: .pdf)]
                let performed = try await intent.perform()
                let value = try #require(performed.value)
                let id = try #require(UUID(uuidString: value.conversationID))
                let owner = try f.application.temporaryConversationOwner(id)
                do {
                    #expect(value.response == "Original files-only answer" && value.status == "success")
                    #expect(value.conversationStorage == .temporary && value.modelRecordID == f.model.id.uuidString)
                    let envelope = try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: Data(value.responseJSON.utf8))
                    #expect(envelope.schemaVersion == 1 && envelope.conversationID == id)
                    #expect(envelope.response == value.response && envelope.conversationStorage == .temporary)
                    let bodies = HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies
                    try #require(bodies.count == 1)
                    let body = String(decoding: try #require(bodies.first), as: UTF8.self)
                    #expect(body.contains(textMarker) && body.contains(pdfMarker))
                    let user = try #require(owner.record.messages?.first { $0.role == "user" })
                    #expect(user.text == "")
                    let documents = try #require(user.documentURLs)
                    try #require(documents.count == 2)
                    #expect(documents[0] != text && documents[1] != pdf)
                    #expect(try Data(contentsOf: documents[0]) == textBytes)
                    #expect(try Data(contentsOf: documents[1]) == pdfBytes)
                    try f.verifyNeverInserted(owner)
                    try await f.application.closeTemporaryConversation(id)
                    #expect(documents.allSatisfy { !manager.fileExists(atPath: $0.path) })
                    #expect(try Data(contentsOf: text) == textBytes)
                    #expect(try Data(contentsOf: pdf) == pdfBytes)
                } catch {
                    try? await f.application.closeTemporaryConversation(id)
                    throw error
                }
            }
        }
    }

    @Test func publicTemporaryIntentInstancesKeepTheOriginalTwoTurnHistory() async throws {
        try await withFixture { f in
            try await withPublicEntryTransport(f, answers: ["First public answer", "Second public answer"]) { host in
                var first = try publicEntryIntent(f, storage: .temporary)
                first.prompt = "First public question"
                let performed = try await first.perform()
                let initial = try #require(performed.value)
                let id = try #require(UUID(uuidString: initial.conversationID))
                let owner = try f.application.temporaryConversationOwner(id)
                do {
                    let firstRows = owner.record.messages ?? []
                    try #require(firstRows.count == 2)
                    let firstRequest = try #require(owner.lastRequestID)
                    var second = try publicEntryIntent(f, storage: .temporary)
                    second.model = nil // Continue through the original saved selection on this detached owner.
                    second.conversationID = initial.conversationID
                    second.prompt = "Second public question"
                    let continued = try await second.perform()
                    let final = try #require(continued.value)
                    #expect(initial.response == "First public answer" && final.response == "Second public answer")
                    #expect(initial.status == "success" && final.status == "success")
                    #expect(final.conversationID == initial.conversationID && final.conversationStorage == .temporary)
                    #expect(final.modelRecordID == initial.modelRecordID && final.modelRecordID == f.model.id.uuidString)
                    #expect(owner.lastRequestID != firstRequest && owner.record.messages?.count == 4)
                    #expect(firstRows.allSatisfy { original in owner.record.messages?.contains { $0 === original } == true })
                    let bodies = HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies
                    try #require(bodies.count == 2)
                    let secondBody = String(decoding: try #require(bodies.last), as: UTF8.self)
                    #expect(secondBody.contains("First public question") && secondBody.contains("First public answer"))
                    #expect(secondBody.contains("Second public question"))
                    let output = try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: Data(final.responseJSON.utf8))
                    #expect(output.messages.map(\.text) == ["Second public answer"])
                    try f.verifyNeverInserted(owner)
                    try await f.application.closeTemporaryConversation(id)
                    #expect(throws: HanlinApplicationError.self) { try f.application.temporaryConversation(id) }
                } catch {
                    try? await f.application.closeTemporaryConversation(id)
                    throw error
                }
            }
        }
    }

    @Test func publicReturnOnlyUsesTheOriginalSavedDefaultAndTypedValue() async throws {
        try await withFixture { f in
            try await withPublicEntryTransport(f, answers: [
                "Original saved public answer",
                #"{"title":"Original saved public metadata","icon":"doc.text"}"#
            ]) { host in
                var intent = AskHanlinIntent()
                #expect(intent.conversationStorage == .saved && intent.responseMode == .returnOnly)
                let models = try f.application.models()
                intent.model = HanlinAskModelEntity(try #require(models.first { $0.id == f.model.id }))
                intent.toolMode = .off
                intent.prompt = "Original saved public question"
                // The original optimizer preference resolver must select this
                // owned fixture too; never dispatch to a different configured provider.
                guard case .sdk(let metadataTarget) = try SystemOptimizer(context: f.context)
                    .metadataTarget(fallbackModelID: f.model.id) else {
                    Issue.record("The original metadata target must be the owned loopback fixture")
                    return
                }
                try #require(metadataTarget.modelID == f.model.name)
                try #require(metadataTarget.endpoint.absoluteString == f.provider.requestURL)
                let performed = try await intent.perform()
                let value = try #require(performed.value)
                let id = try #require(UUID(uuidString: value.conversationID))
                defer { try? f.application.deleteConversation(id) }
                let original = try f.application.record(id)
                // Saved conversations schedule the original second engine request.
                // Keep its owner/transport alive until the real metadata apply completes.
                for _ in 0..<500 {
                    if original.name == "Original saved public metadata" && original.icon == "doc.text" { break }
                    try await Task.sleep(for: .milliseconds(10))
                }
                try #require(original.name == "Original saved public metadata" && original.icon == "doc.text")
                #expect(original.modelContext === f.context && original.selectedModelID == f.model.id)
                #expect(value.response == "Original saved public answer" && value.status == "success")
                #expect(value.conversationStorage == .saved && value.modelRecordID == f.model.id.uuidString)
                let output = try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: Data(value.responseJSON.utf8))
                #expect(output.response == value.response && output.conversationID == id)
                #expect(output.messages.map(\.text) == [value.response])
                let allBodies = HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies
                try #require(allBodies.count == 2)
                let metadataInstruction = HanlinConversationMetadataPolicy.instruction(
                    languageTag: Locale.preferredLanguages.first ?? "en")
                var bodies: [Data] = []
                var metadataBodies: [Data] = []
                for data in allBodies {
                    let request = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
                    let messages = try #require(request["messages"] as? [[String: Any]])
                    #expect(request["model"] as? String == f.model.name)
                    #expect(request["stream"] as? Bool == true)
                    #expect(messages.contains {
                        $0["role"] as? String == "user" && $0["content"] as? String == "Original saved public question"
                    })
                    if messages.contains(where: {
                        $0["role"] as? String == "system" && $0["content"] as? String == metadataInstruction
                    }) {
                        metadataBodies.append(data)
                    } else {
                        bodies.append(data)
                    }
                }
                #expect(metadataBodies.count == 1)
                #expect(bodies.count == 1)
                #expect(try f.application.conversations().contains { $0.id == id })
                try f.context.save()
                let reader = ModelContext(f.application.modelContainer)
                reader.autosaveEnabled = false
                let optionalID: UUID? = id
                let persisted = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == optionalID }))
                try #require(persisted.count == 1)
                #expect(persisted[0].name == "Original saved public metadata" && persisted[0].icon == "doc.text")
                #expect(persisted[0].messages?.filter { $0.role == "assistant" }.map(\.text) == [value.response])
                #expect(throws: HanlinApplicationError.self) { try f.application.temporaryConversation(id) }
            }
        }
    }

    @Test func publicIntentCancellationJoinsItsDefaultProducerBeforeInputCleanup() async throws {
        try await withFixture { f in
            try await withPublicEntryTransport(f, answers: ["Late public answer must never publish"], pauseFirst: true) { host in
                let owner = try f.create(), manager = FileManager.default
                let input = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
                let bytes = Data("Original paused public input".utf8)
                try bytes.write(to: input)
                defer { try? manager.removeItem(at: input) }
                var intent = try publicEntryIntent(f, storage: .temporary)
                intent.conversationID = owner.conversationID.uuidString
                intent.prompt = "Pause the original public request"
                intent.files = [IntentFile(fileURL: input, type: .plainText)]
                let request = intent
                let running = Task { @MainActor in try await request.perform() }
                defer { running.cancel() }
                do {
                    for _ in 0..<500 {
                        if !HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies.isEmpty { break }
                        try await Task.sleep(for: .milliseconds(10))
                    }
                    try #require(HanlinAskTemporaryURLProtocol.snapshot(host: host).bodies.count == 1)
                    let user = try #require(owner.record.messages?.first { $0.role == "user" })
                    let copies = try #require(user.documentURLs)
                    try #require(copies.count == 1)
                    let copiedBytes = try Data(contentsOf: copies[0])
                    #expect(copies[0] != input && copiedBytes == bytes)
                    running.cancel()
                    do {
                        _ = try await running.value
                        Issue.record("A cancelled public Intent returned a successful value")
                    } catch is CancellationError {
                    } catch HanlinChatError.cancelled {
                    } catch let error as URLError where error.code == .cancelled {
                    }
                    #expect(owner.isClosed)
                    // The real producer has joined above; peer EOF is observed asynchronously.
                    for _ in 0..<500 {
                        if HanlinAskTemporaryURLProtocol.snapshot(host: host).stopped >= 1 { break }
                        try await Task.sleep(for: .milliseconds(10))
                    }
                    #expect(HanlinAskTemporaryURLProtocol.snapshot(host: host).stopped >= 1)
                    #expect(copies.allSatisfy { !manager.fileExists(atPath: $0.path) })
                    #expect(try Data(contentsOf: input) == bytes)
                    #expect(owner.record.messages?.isEmpty != false)
                    try f.verifyNeverInserted(owner)
                } catch {
                    running.cancel()
                    _ = await running.result
                    throw error
                }
            }
        }
    }

    private func publicEntryIntent(_ fixture: Fixture, storage: HanlinAskConversationStorage) throws -> AskHanlinIntent {
        var intent = AskHanlinIntent()
        let models = try fixture.application.models()
        intent.model = HanlinAskModelEntity(try #require(models.first { $0.id == fixture.model.id }))
        intent.conversationStorage = storage
        intent.responseMode = .returnOnly
        intent.toolMode = .off
        return intent
    }

    /// Exercise the unchanged default controller/engine over an owned loopback
    /// socket. The already accepted fixture still owns SSE bytes and captures.
    private func withPublicEntryTransport(_ fixture: Fixture, answers: [String], pauseFirst: Bool = false,
                                         _ body: (String) async throws -> Void) async throws {
        let server = try HanlinAskPublicEntryLoopbackServer()
        let host = "127.0.0.1"
        HanlinAskTemporaryURLProtocol.configure(host: host, answers: answers, pauseFirst: pauseFirst)
        defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
        do {
            fixture.provider.requestURL = server.endpoint.absoluteString
            try fixture.context.save()
            try await body(host)
        } catch {
            try await server.stopAndDrain()
            throw error
        }
        try await server.stopAndDrain()
    }

    private func runAsk(_ fixture: Fixture, id: UUID, storage: HanlinAskConversationStorage,
                        files: [IntentFile] = []) async throws -> HanlinAskCompletedResponse {
        try await HanlinAskConversation.run(prompt: "Original front-door boundary", files: files, urls: [],
            conversationID: id.uuidString, modelID: fixture.model.id, tools: false, capabilities: [],
            search: false, knowledge: false, reasoning: false, thinkingLength: 0,
            temperature: nil, topP: nil, maxTokens: nil, systemMessage: nil, storage: storage) { _ in
                Issue.record("An input validation case cannot request tool approval")
                return false
            }
    }

    private func completedFrontDoorController(_ fixture: Fixture, owner: HanlinTemporaryConversationOwner)
        async throws -> (HanlinConversationController, HanlinAskTemporaryRequestLifetime) {
        let host = UUID().uuidString.lowercased() + ".temporary-front.invalid"
        HanlinAskTemporaryURLProtocol.configure(host: host, answers: ["Original completed front-door response"])
        defer { HanlinAskTemporaryURLProtocol.remove(host: host) }
        fixture.provider.requestURL = "https://" + host + "/v1/chat/completions"
        try fixture.context.save()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HanlinAskTemporaryURLProtocol.self]
        let controller = try HanlinConversationController(application: fixture.application,
            conversationID: owner.conversationID, temporaryOwner: owner,
            chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
        let updates = try controller.send(.init(text: "Original temporary front-door request", modelRecordID: fixture.model.id,
            tools: false, systemMessage: "Original temporary front-door acceptance", userInitiated: false))
        let ticket = try HanlinAskTemporaryRequestLifetime(application: fixture.application, controller: controller, owner: owner)
        for try await _ in updates { }
        try #require(controller.state == .completed)
        return (controller, ticket)
    }

    private func withFixture(_ body: (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture()
        do { try await body(fixture) }
        catch { try? await fixture.close(); throw error }
        try await fixture.close()
    }

    private struct FixtureFailure: LocalizedError {
        var errorDescription: String? { "Original temporary failure" }
    }

    @MainActor
    private final class TailGate {
        var entered = false
        var finished = false
        private var continuation: CheckedContinuation<Void, Never>?
        func wait() async {
            entered = true
            await withCheckedContinuation { continuation = $0 }
            finished = true
        }
        func release() { continuation?.resume(); continuation = nil }
    }

    @MainActor
    private final class Fixture {
        let application: HanlinApplicationContext
        let context: ModelContext
        let model: AllModels
        let provider: APIKeys
        private var owners: [HanlinTemporaryConversationOwner] = []

        init() throws {
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            context = application.modelContainer.mainContext
            let company = "TEMPORARY_OWNER_TEST_" + UUID().uuidString
            model = AllModels(name: "original-temporary-model", displayName: "Original temporary model",
                position: 99_999, company: company, systemProvision: false)
            provider = APIKeys(name: "Original temporary owner fixture", company: company,
                key: "fixture-only-never-network", isHidden: false, from: .custom, autoProbeCapabilities: false)
            context.insert(model); context.insert(provider)
            try context.save()
            try #require(provider.resolvedKey == "fixture-only-never-network")
            try #require(!model.systemProvision && !model.isDeleted && model.modelContext === context)
        }

        func create() throws -> HanlinTemporaryConversationOwner {
            try #require(!model.isDeleted && model.modelContext === context)
            let id = try application.createTemporaryConversation(title: "Temporary original owner", modelID: model.id)
            let owner = try application.temporaryConversationOwner(id)
            try #require(!model.isDeleted && owner.record.selectedModelID == model.id)
            owners.append(owner)
            return owner
        }

        func projection(_ owner: HanlinTemporaryConversationOwner) throws -> HanlinConversationStreamProjection {
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "", record: owner.record)
            try owner.admit(assistant)
            let rows = (owner.record.messages ?? []).filter { $0 !== assistant } + [assistant]
            try owner.replaceProjection(rows)
            return HanlinConversationStreamProjection(record: owner.record, context: context,
                messages: rows, assistant: assistant,
                coordinator: AgentRunCoordinator(groupID: assistant.groupID, providerID: "temporary-owner-test", modelID: "original-temporary-model"),
                temporaryOwner: owner)
        }

        func verifyNeverInserted(_ owner: HanlinTemporaryConversationOwner) throws {
            let rows = owner.record.messages ?? []
            #expect(owner.record.modelContext == nil && rows.allSatisfy { $0.modelContext == nil })
            #expect(!context.insertedModelsArray.contains { $0 === owner.record })
            // A real unrelated save catches implicit relationship insertion.
            model.displayName = "Unrelated saved model edit"
            try context.save()
            let reader = ModelContext(application.modelContainer)
            reader.autosaveEnabled = false
            let id: UUID? = owner.conversationID
            #expect(try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })).isEmpty)
            let allRows = try reader.fetch(FetchDescriptor<ChatMessages>())
            let rowIDs = Set(rows.map(\.id))
            #expect(!allRows.contains { $0.record?.id == id || rowIDs.contains($0.id) })
            #expect(try application.conversations().allSatisfy { $0.id != owner.conversationID })
        }

        func close() async throws {
            var failure: (any Error)?
            for owner in owners where !owner.isClosed {
                do { try await application.closeTemporaryConversation(owner.conversationID) }
                catch { if failure == nil { failure = error } }
            }
            context.delete(model); context.delete(provider)
            try context.save()
            if let failure { throw failure }
        }
    }
}

/// Only HTTP bytes are controlled. The production HanlinChatEngine, APIManager,
/// original Session and store still perform the real request and cancellation.
private final class HanlinAskTemporaryURLProtocol: URLProtocol, @unchecked Sendable {
    struct Snapshot { let bodies: [Data]; let stopped: Int }
    private struct Fixture {
        var answers: [String]
        var bodies: [Data] = []
        var pauseFirst: Bool
        var paused: HanlinAskTemporaryURLProtocol?
        var stopped = 0
    }
    private static let lock = NSLock()
    private nonisolated(unsafe) static var fixtures: [String: Fixture] = [:]
    private var pausedAnswer: String?

    static func configure(host: String, answers: [String], pauseFirst: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        fixtures[host] = Fixture(answers: answers, pauseFirst: pauseFirst)
    }
    static func snapshot(host: String) -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        return .init(bodies: fixtures[host]?.bodies ?? [], stopped: fixtures[host]?.stopped ?? 0)
    }
    static func remove(host: String) {
        lock.lock()
        let old = fixtures.removeValue(forKey: host)?.paused
        lock.unlock()
        if let old { old.client?.urlProtocol(old, didFailWithError: URLError(.cancelled)) }
    }
    static func releasePaused(host: String) -> Bool {
        lock.lock()
        let value = fixtures[host]?.paused
        fixtures[host]?.paused = nil
        lock.unlock()
        guard let value, let answer = value.pausedAnswer else { return false }
        value.deliver(answer)
        return true
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let host = request.url?.host else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        let body = Self.bodyData(request)
        Self.lock.lock()
        guard var fixture = Self.fixtures[host], !fixture.answers.isEmpty else {
            Self.lock.unlock()
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let answer = fixture.answers.removeFirst()
        fixture.bodies.append(body)
        let shouldPause = fixture.pauseFirst && fixture.bodies.count == 1
        if shouldPause { fixture.paused = self; pausedAnswer = answer }
        Self.fixtures[host] = fixture
        Self.lock.unlock()
        if !shouldPause { deliver(answer) }
    }
    override func stopLoading() {
        guard let host = request.url?.host else { return }
        Self.lock.lock(); defer { Self.lock.unlock() }
        Self.fixtures[host]?.stopped += 1
        if Self.fixtures[host]?.paused === self { Self.fixtures[host]?.paused = nil }
        pausedAnswer = nil
    }
    private func deliver(_ text: String) {
        let payload: [String: Any] = ["choices": [["index": 0, "delta": ["role": "assistant", "content": text], "finish_reason": "stop"]]]
        do {
            let json = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            let bytes = Data(("data: " + String(decoding: json, as: UTF8.self) + "\n\ndata: [DONE]\n\n").utf8)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream", "x-request-id": "temporary-owner-test"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: bytes)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open(); defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}

/// The original provider-redirect loopback socket/parser, with an owned worker
/// join and the accepted URLProtocol fixture as its response/capture adapter.
/// No global URLProtocol registration or production session injection is used.
private final class HanlinAskPublicEntryLoopbackServer: @unchecked Sendable {
    let port: UInt16
    private let listenFD: Int32
    private let lock = NSLock()
    private let completed = DispatchGroup()
    private var stopped = false
    private var activeClient: Int32?
    private var failure: Error?

    var endpoint: URL { URL(string: "http://127.0.0.1:\(port)/v1/chat/completions")! }
    private var isStopped: Bool { lock.withLock { stopped } }

    init() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw URLError(.cannotCreateFile) }
        var ownsFD = true
        defer { if ownsFD { Darwin.close(fd) } }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 4) == 0 else { throw URLError(.cannotConnectToHost) }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &length)
            }
        }
        guard named == 0 else { throw URLError(.cannotConnectToHost) }
        let flags = Darwin.fcntl(fd, F_GETFL)
        guard flags >= 0, Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            throw URLError(.cannotConnectToHost)
        }
        listenFD = fd
        port = UInt16(bigEndian: address.sin_port)
        ownsFD = false
        completed.enter()
        Thread.detachNewThread { [self] in run() }
    }

    func stopAndDrain() async throws {
        lock.withLock {
            stopped = true
            if let activeClient { Darwin.shutdown(activeClient, SHUT_RDWR) }
        }
        let joined = await withCheckedContinuation { continuation in
            let pending = JoinOnce(continuation)
            completed.notify(queue: .global()) { pending.finish(true) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { pending.finish(false) }
        }
        guard joined else { throw URLError(.timedOut) }
        if let failure = lock.withLock({ failure }) { throw failure }
    }

    private func run() {
        defer {
            Darwin.close(listenFD)
            completed.leave()
        }
        while !isStopped {
            // A bounded poll is the wake guarantee; shutdown on an unconnected
            // listening socket is not required to unblock accept on Darwin.
            var ready = pollfd(fd: listenFD, events: Int16(POLLIN), revents: 0)
            let count = Darwin.poll(&ready, 1, 100)
            if isStopped { break }
            if count == 0 { continue }
            if count < 0, errno == EINTR { continue }
            guard count > 0, ready.revents & Int16(POLLIN) != 0 else {
                lock.withLock { failure = URLError(.cannotConnectToHost) }
                break
            }
            let client = Darwin.accept(listenFD, nil, nil)
            if client < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { continue }
                if !isStopped { lock.withLock { failure = URLError(.cannotConnectToHost) } }
                break
            }
            let admitted = lock.withLock {
                guard !stopped else { return false }
                activeClient = client
                return true
            }
            if !admitted { Darwin.close(client); break }
            serve(client)
            lock.withLock {
                Darwin.shutdown(client, SHUT_RDWR)
                Darwin.close(client)
                activeClient = nil
            }
        }
    }

    private func serve(_ client: Int32) {
        // Accepted sockets must not inherit the listener's nonblocking mode:
        // the original bounded request reader uses receive/send timeouts.
        let flags = Darwin.fcntl(client, F_GETFL)
        guard flags >= 0, Darwin.fcntl(client, F_SETFL, flags & ~O_NONBLOCK) == 0 else {
            lock.withLock { failure = URLError(.cannotConnectToHost) }
            return
        }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        var noSignal: Int32 = 1
        guard Darwin.setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              Darwin.setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              Darwin.setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            lock.withLock { failure = URLError(.cannotConnectToHost) }
            return
        }
        guard let request = Self.readRequest(client, endpoint: endpoint),
              request.httpMethod == "POST", request.url == endpoint else {
            if !isStopped { lock.withLock { failure = URLError(.badServerResponse) } }
            return
        }
        let receiver = SocketClient(fd: client)
        let original = HanlinAskTemporaryURLProtocol(request: request, cachedResponse: nil, client: receiver)
        original.startLoading()
        if receiver.finished {
            if let error = receiver.error { lock.withLock { failure = error } }
            return
        }
        // The paused original fixture emits no bytes. Observe actual peer EOF
        // from URLSession cancellation; owner cleanup must not manufacture it.
        let deadline = Date().addingTimeInterval(30)
        var byte: UInt8 = 0
        while !isStopped {
            let count = Darwin.recv(client, &byte, 1, 0)
            let code = errno
            if count == 0 || (count < 0 && code == ECONNRESET) {
                if !isStopped { original.stopLoading() }
                return
            }
            if count < 0 && (code == EINTR || code == EAGAIN || code == EWOULDBLOCK),
               Date() < deadline { continue }
            if !isStopped { lock.withLock { failure = URLError(.timedOut) } }
            return
        }
    }

    private static func readRequest(_ fd: Int32, endpoint: URL) -> URLRequest? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count < 65_536 {
            let count = Darwin.recv(fd, &buffer, buffer.count, 0)
            guard count > 0 else { return nil }
            data.append(contentsOf: buffer.prefix(count))
            guard let boundary = data.range(of: Data("\r\n\r\n".utf8)) else { continue }
            let lines = String(decoding: data[..<boundary.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
            guard let first = lines.first else { return nil }
            let components = first.split(separator: " ")
            guard components.count == 3, let url = URL(string: String(components[1]), relativeTo: endpoint) else { return nil }
            var request = URLRequest(url: url.absoluteURL)
            request.httpMethod = String(components[0])
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                request.setValue(value, forHTTPHeaderField: String(line[..<colon]))
            }
            let length = Int(request.value(forHTTPHeaderField: "Content-Length") ?? "0") ?? 0
            guard length >= 0, length <= 65_536 else { return nil }
            if data.count < boundary.upperBound + length { continue }
            request.httpBody = data.subdata(in: boundary.upperBound..<(boundary.upperBound + length))
            return request
        }
        return nil
    }

    /// Group completion and the finite timeout race through one continuation.
    /// No cooperative executor thread blocks while the owned worker drains.
    private final class JoinOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Bool, Never>?
        init(_ continuation: CheckedContinuation<Bool, Never>) { self.continuation = continuation }
        func finish(_ joined: Bool) {
            let pending = lock.withLock {
                let current = continuation
                continuation = nil
                return current
            }
            pending?.resume(returning: joined)
        }
    }

    private final class SocketClient: NSObject, URLProtocolClient, @unchecked Sendable {
        let fd: Int32
        private var response: HTTPURLResponse?
        private var bytes = Data()
        private(set) var finished = false
        private(set) var error: Error?
        init(fd: Int32) { self.fd = fd }

        func urlProtocol(_ task: URLProtocol, didReceive response: URLResponse,
                         cacheStoragePolicy policy: URLCache.StoragePolicy) {
            self.response = response as? HTTPURLResponse
        }
        func urlProtocol(_ task: URLProtocol, didLoad data: Data) { bytes.append(data) }
        func urlProtocolDidFinishLoading(_ task: URLProtocol) {
            finished = true
            guard let response, response.statusCode == 200 else {
                error = URLError(.badServerResponse); return
            }
            let header = "HTTP/1.1 200 OK\r\nContent-Type: \(response.value(forHTTPHeaderField: "Content-Type") ?? "text/event-stream")\r\nContent-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
            let wire = Data(header.utf8) + bytes
            wire.withUnsafeBytes { buffer in
                guard let base = buffer.baseAddress else { return }
                var sent = 0
                while sent < wire.count {
                    let count = Darwin.send(fd, base.advanced(by: sent), wire.count - sent, 0)
                    guard count > 0 else { error = URLError(.networkConnectionLost); return }
                    sent += count
                }
            }
        }
        func urlProtocol(_ task: URLProtocol, didFailWithError error: Error) {
            self.error = error; finished = true
        }
        func urlProtocol(_ task: URLProtocol, wasRedirectedTo request: URLRequest, redirectResponse: URLResponse) {
            error = URLError(.httpTooManyRedirects); finished = true
        }
        func urlProtocol(_ task: URLProtocol, cachedResponseIsValid cachedResponse: CachedURLResponse) {}
        func urlProtocol(_ task: URLProtocol, didReceive challenge: URLAuthenticationChallenge) {
            error = URLError(.userAuthenticationRequired); finished = true
        }
        func urlProtocol(_ task: URLProtocol, didCancel challenge: URLAuthenticationChallenge) {}
    }
}
