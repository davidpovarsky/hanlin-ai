import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Original conversation authority for retained result files")
struct NativeUIFilePresentationBindingTests {
    private func session(namespace: HanlinConversationNamespace? = nil,
                         conversationID: UUID = UUID()) throws -> HanlinHostSession {
        .init(conversationID: conversationID, context: .init(
            namespace: try namespace ?? .init(app: "file-ui-tests", account: "account",
                workspace: "workspace", space: "space"),
            sceneID: UUID(), generation: UUID()))
    }

    private func reference(owner: HanlinAgentWorkspaceIdentity?) -> NativeUIFileReference {
        .init(virtualPath: "AppleOutputs/12345678-1234-1234-1234-123456789ABC/file.pdf",
            fileName: "file.pdf", mimeType: "application/pdf", byteCount: 0,
            sha256: String(repeating: "0", count: 64), agentWorkspace: owner)
    }

    private func call(session: HanlinHostSession, runID: UUID, providerCallID: String) throws -> HanlinHostCallIdentity {
        .init(session: session, runID: runID, step: 0, providerCallID: providerCallID,
            invocationID: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: .init(providerInstanceID: try .init(validating: "file-ui-tests"),
                localToolID: try .init(validating: "file-proof")))
    }

    private func binding(session: HanlinHostSession, runID: UUID,
                         rowID: UUID = UUID(), uiRunID: UUID = UUID()) -> HanlinAppAgentRowBinding {
        .init(reference: .init(rowID: rowID, uiRunID: uiRunID, messageID: rowID),
            session: session, canonicalRunID: runID)
    }

    @Test func referenceCannotChangeAccountSpaceProfileOrTemporaryBoundary() throws {
        let original = try session(), profileID = UUID()
        let context = HanlinHostCallContext.forAgent(session: original, profileID: profileID, temporary: false)
        try NativeUIRetainedFileResolver.validateOwner(reference(owner: context.agentWorkspace), context: context)
        let otherNamespace = try HanlinConversationNamespace(app: "file-ui-tests", account: "other",
            workspace: "workspace", space: "space")
        let otherSpace = try HanlinConversationNamespace(app: "file-ui-tests", account: "account",
            workspace: "workspace", space: "other")
        let owners = [
            HanlinHostCallContext.forAgent(session: try session(namespace: otherNamespace,
                conversationID: original.conversationID), profileID: profileID, temporary: false).agentWorkspace,
            HanlinHostCallContext.forAgent(session: try session(namespace: otherSpace,
                conversationID: original.conversationID), profileID: profileID, temporary: false).agentWorkspace,
            HanlinHostCallContext.forAgent(session: original, profileID: UUID(), temporary: false).agentWorkspace,
            HanlinHostCallContext.forAgent(session: original, profileID: profileID, temporary: true).agentWorkspace,
            nil
        ]
        for owner in owners {
            #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
                try NativeUIRetainedFileResolver.validateOwner(reference(owner: owner), context: context)
            }
        }
    }

    @Test func plainModelsAndTemporaryAgentsCannotCrossConversations() throws {
        let original = try session(), another = try session(namespace: original.context.namespace)
        for profile in [UUID?.none, UUID?.some(UUID())] {
            let context = HanlinHostCallContext.forAgent(session: original, profileID: profile, temporary: true)
            let foreign = HanlinHostCallContext.forAgent(session: another, profileID: profile, temporary: true)
            #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
                try NativeUIRetainedFileResolver.validateOwner(reference(owner: foreign.agentWorkspace), context: context)
            }
        }
        let context = HanlinHostCallContext.forAgent(session: original, profileID: nil, temporary: false)
        let foreign = HanlinHostCallContext.forAgent(session: another, profileID: nil, temporary: false)
        #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
            try NativeUIRetainedFileResolver.validateOwner(reference(owner: foreign.agentWorkspace), context: context)
        }
    }

    @Test func durableAgentReopensSameWorkspaceWithoutUsingReferenceAsAuthority() throws {
        let original = try session(), reopened = try session(namespace: original.context.namespace), profileID = UUID()
        let produced = HanlinHostCallContext.forAgent(session: original, profileID: profileID, temporary: false)
        let displayed = HanlinHostCallContext.forAgent(session: reopened, profileID: profileID, temporary: false)
        try NativeUIRetainedFileResolver.validateOwner(reference(owner: produced.agentWorkspace), context: displayed)
    }

    @Test func rowAndRunSelectionUsePinnedProfileAndRejectDifferentRow() throws {
        let original = try session(), run = UUID()
        let profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "original"))
        let receipt = binding(session: original, runID: run)
        let root = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0, agentProfileSnapshots: [run: profile])
        let context = try NativeUIFilePresentationBinding.context(root: root, children: [], bindings: [receipt],
            rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID, selection: nil, temporary: false)
        #expect(context.agentWorkspace?.profileID == profile.id)
        #expect(context.agentWorkspace?.conversationID == original.conversationID)
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.context(root: root, children: [], bindings: [receipt],
                rowIDs: [UUID()], uiRunID: receipt.reference.uiRunID, selection: nil, temporary: false)
        }
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.context(root: root, children: [], bindings: [receipt],
                rowIDs: [receipt.reference.rowID], uiRunID: UUID(), selection: nil, temporary: false)
        }
    }

    @Test func childRequiresActualResultIdentityAndOriginalParentLineage() throws {
        let parent = try session(), parentRun = UUID()
        let child = try session(namespace: parent.context.namespace), childRun = UUID(), resultID = UUID()
        let profile = HanlinAgentProfile(name: "Child", model: .init(provider: "fixture", modelID: "child"))
        let hostCall = try call(session: child, runID: childRun, providerCallID: "actual-child-call")
        let parentBinding = binding(session: parent, runID: parentRun)
        let root = HanlinConversationRecord(namespace: parent.context.namespace,
            conversationID: parent.conversationID, revision: 0)
        func childRecord(parentID: UUID, parentRunID: UUID, delegationID: UUID? = nil) -> HanlinConversationRecord {
            .init(namespace: child.context.namespace, conversationID: child.conversationID, revision: 0,
                entries: [.init(runID: childRun, step: 0, sequence: 0,
                    payload: .hostResultIdentity(resultID: resultID, call: hostCall))],
                agentProfileSnapshots: [childRun: profile],
                agentRunLineage: [childRun: .init(parentSessionID: parentID, parentRunID: parentRunID, delegationID: delegationID ?? child.conversationID)])
        }
        let selection = NativeUIRetainedFileAccess.ResultSelection(resultID: resultID, callID: hostCall.providerCallID)
        let context = try NativeUIFilePresentationBinding.context(root: root,
            children: [childRecord(parentID: parent.id, parentRunID: parentRun)], bindings: [parentBinding],
            rowIDs: [parentBinding.reference.rowID], uiRunID: parentBinding.reference.uiRunID,
            selection: selection, temporary: false)
        #expect(context.agentWorkspace?.profileID == profile.id)
        #expect(context.agentWorkspace?.conversationID == child.conversationID)

        let disconnected = try NativeUIFilePresentationBinding.context(root: root,
            children: [childRecord(parentID: UUID(), parentRunID: parentRun)], bindings: [parentBinding],
            rowIDs: [parentBinding.reference.rowID], uiRunID: parentBinding.reference.uiRunID,
            selection: selection, temporary: false)
        #expect(disconnected.agentWorkspace?.conversationID == parent.conversationID)
        let malformedLineage = try NativeUIFilePresentationBinding.context(root: root,
            children: [childRecord(parentID: parent.id, parentRunID: parentRun, delegationID: UUID())],
            bindings: [parentBinding], rowIDs: [parentBinding.reference.rowID],
            uiRunID: parentBinding.reference.uiRunID, selection: selection, temporary: false)
        #expect(malformedLineage.agentWorkspace?.conversationID == parent.conversationID)
        #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
            try NativeUIRetainedFileResolver.validateOwner(reference(owner: context.agentWorkspace), context: malformedLineage)
        }
        #expect(throws: NativeUIRetainedFileResolver.Failure.untrustedReference) {
            try NativeUIRetainedFileResolver.validateOwner(reference(owner: context.agentWorkspace), context: disconnected)
        }
    }

    @Test func ambiguousRowsNeverChooseTheCurrentlySelectedAgent() throws {
        let original = try session(), firstRun = UUID(), secondRun = UUID()
        let first = binding(session: original, runID: firstRun), second = binding(session: original, runID: secondRun)
        let one = HanlinAgentProfile(name: "One", model: .init(provider: "fixture", modelID: "one"))
        let two = HanlinAgentProfile(name: "Two", model: .init(provider: "fixture", modelID: "two"))
        let record = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0,
            agentProfileSnapshots: [firstRun: one, secondRun: two])
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.context(root: record, children: [], bindings: [first, second],
                rowIDs: [first.reference.rowID, second.reference.rowID], uiRunID: nil, selection: nil, temporary: false)
        }
    }


    @Test func workspaceWaitsForActualRootReceiptThenUsesExactCanonicalRun() throws {
        let original = try session(), run = UUID(), resultID = UUID()
        let receipt = binding(session: original, runID: run)
        let hostCall = try call(session: original, runID: run, providerCallID: "stored-root-call")
        let pending = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0)
        let selection = NativeUIRetainedFileAccess.ResultSelection(resultID: resultID,
            callID: hostCall.providerCallID, requiresExactResultIdentity: true)
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.workspaceRun(root: pending, children: [], bindings: [receipt],
                rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
                selection: selection, temporary: false)
        }
        let root = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 1,
            entries: [.init(runID: run, step: 0, sequence: 0,
                payload: .hostResultIdentity(resultID: resultID, call: hostCall))])
        let bound = try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [], bindings: [receipt],
            rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
            selection: selection, temporary: false)
        #expect(bound.runID == run)
        #expect(bound.sourceResultID == resultID)
        #expect(bound.context.appSessionID.rawValue == original.id.uuidString.lowercased())
        #expect(bound.context.agentWorkspace?.conversationID == original.conversationID)
    }

    @Test func explicitSourceMismatchCannotFallBackToMatchingLegacyCallID() throws {
        let original = try session(), run = UUID(), resultID = UUID()
        let receipt = binding(session: original, runID: run)
        let hostCall = try call(session: original, runID: run, providerCallID: "same-call")
        let root = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0,
            entries: [.init(runID: run, step: 0, sequence: 0,
                payload: .hostResultIdentity(resultID: resultID, call: hostCall))])
        let mismatched = NativeUIRetainedFileAccess.ResultSelection(resultID: UUID(),
            callID: hostCall.providerCallID, requiresExactResultIdentity: true)
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [], bindings: [receipt],
                rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
                selection: mismatched, temporary: false)
        }
        // Compatibility is explicit: an older UI result has no source UUID, but
        // still needs one actual root receipt with the same original provider call.
        let legacy = NativeUIRetainedFileAccess.ResultSelection(resultID: UUID(), callID: hostCall.providerCallID)
        let bound = try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [], bindings: [receipt],
            rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
            selection: legacy, temporary: false)
        #expect(bound.sourceResultID == resultID)
    }

    @Test func duplicateLegacyCallReceiptsDoNotChooseAnArbitraryWorkspaceResult() throws {
        let original = try session(), run = UUID()
        let receipt = binding(session: original, runID: run)
        let firstCall = try call(session: original, runID: run, providerCallID: "reused-call")
        let secondCall = try call(session: original, runID: run, providerCallID: "reused-call")
        let root = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0,
            entries: [.init(runID: run, step: 0, sequence: 0,
                          payload: .hostResultIdentity(resultID: UUID(), call: firstCall)),
                      .init(runID: run, step: 0, sequence: 1,
                          payload: .hostResultIdentity(resultID: UUID(), call: secondCall))])
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [], bindings: [receipt],
                rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
                selection: .init(resultID: UUID(), callID: "reused-call"), temporary: false)
        }
    }

    @Test func childWorkspaceRequiresExactReceiptAndConnectedCanonicalLineage() throws {
        let parent = try session(), parentRun = UUID()
        let child = try session(namespace: parent.context.namespace), childRun = UUID(), resultID = UUID()
        let parentBinding = binding(session: parent, runID: parentRun)
        let profile = HanlinAgentProfile(name: "Actual child", model: .init(provider: "fixture", modelID: "child"))
        let childCall = try call(session: child, runID: childRun, providerCallID: "child-call")
        let root = HanlinConversationRecord(namespace: parent.context.namespace,
            conversationID: parent.conversationID, revision: 0)
        func makeChild(parentSessionID: UUID, delegationID: UUID) -> HanlinConversationRecord {
            .init(namespace: child.context.namespace, conversationID: child.conversationID, revision: 0,
                entries: [.init(runID: childRun, step: 0, sequence: 0,
                    payload: .hostResultIdentity(resultID: resultID, call: childCall))],
                agentProfileSnapshots: [childRun: profile],
                agentRunLineage: [childRun: .init(parentSessionID: parentSessionID,
                    parentRunID: parentRun, delegationID: delegationID)])
        }
        let exact = NativeUIRetainedFileAccess.ResultSelection(resultID: resultID,
            callID: childCall.providerCallID, requiresExactResultIdentity: true)
        let childRecord = makeChild(parentSessionID: parent.id, delegationID: child.conversationID)
        let bound = try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [childRecord],
            bindings: [parentBinding], rowIDs: [parentBinding.reference.rowID],
            uiRunID: parentBinding.reference.uiRunID, selection: exact, temporary: false)
        #expect(bound.runID == childRun)
        #expect(bound.context.agentWorkspace?.profileID == profile.id)
        #expect(bound.context.appSessionID.rawValue == child.id.uuidString.lowercased())
        for invalid in [makeChild(parentSessionID: UUID(), delegationID: child.conversationID),
                        makeChild(parentSessionID: parent.id, delegationID: UUID())] {
            #expect(throws: HanlinHostError.staleContext) {
                try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [invalid],
                    bindings: [parentBinding], rowIDs: [parentBinding.reference.rowID],
                    uiRunID: parentBinding.reference.uiRunID, selection: exact, temporary: false)
            }
        }
        // A UI UUID plus a child call ID cannot infer the missing child's receipt.
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [childRecord],
                bindings: [parentBinding], rowIDs: [parentBinding.reference.rowID],
                uiRunID: parentBinding.reference.uiRunID,
                selection: .init(resultID: UUID(), callID: childCall.providerCallID), temporary: false)
        }
    }

    @Test func legacyFileRowPolicyDoesNotGrantWorkspaceWithoutAHostReceipt() throws {
        let original = try session(), run = UUID(), receipt = binding(session: original, runID: run)
        let root = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0)
        let selection = NativeUIRetainedFileAccess.ResultSelection(resultID: UUID(), callID: "unknown")
        let context = try NativeUIFilePresentationBinding.context(root: root, children: [], bindings: [receipt],
            rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
            selection: selection, temporary: false)
        #expect(context.agentWorkspace?.conversationID == original.conversationID)
        #expect(throws: HanlinHostError.staleContext) {
            try NativeUIFilePresentationBinding.workspaceRun(root: root, children: [], bindings: [receipt],
                rowIDs: [receipt.reference.rowID], uiRunID: receipt.reference.uiRunID,
                selection: selection, temporary: false)
        }
    }
}
