import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import SwiftData
import Testing
@testable import AI_Hanlin

/// Uses the original rowless owner, Host, dispatcher and record. Operation cases
/// replace only the original adapter's native executor with a controlled probe.
/// These are component tests, not real OS permission or mounted UI acceptance;
/// no model engine, replacement Host, dispatcher or store is introduced.
@MainActor
struct HanlinApplicationAgentHomeTests {
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalPresentationStateReopensWithoutCreatingAChatRow(temporary: Bool) async throws {
        let fixture = try await makeFixture(temporary: temporary)
        defer { fixture.owner.cancel() }
        let home = fixture.home
        #expect(home.recordRevision == nil && !home.hasUnsavedState)
        home.state.set(.string("Original form אבג 🙂"), for: "note")
        home.state.setExpanded(true, activityID: "original-activity")
        let expected = home.state.snapshot
        #expect(home.state.revision == 2 && home.hasUnsavedState)

        let saved = try home.saveState()
        #expect(saved.recordRevision == 0 && home.recordRevision == 0)
        #expect(!home.hasUnsavedState && home.stateError == nil)
        let reopened = try facade(fixture, binding: fixture.binding)
        #expect(reopened.state.snapshot == expected)
        #expect(reopened.state.revision == 0 && reopened.recordRevision == 0)
        #expect(!reopened.hasUnsavedState)
        #expect(fixture.row.messages?.isEmpty ?? true)
        #expect(fixture.owner.bindings.isEmpty && fixture.owner.session?.isRunning == false)
        #expect(fixture.profile.home.content == .object(["source": .string(Self.source)]))
        do {
            _ = try await reopened.catalog(forToolKey: "undeclared-operation")
            Issue.record("Source-only Home acquired a tool route")
        } catch { #expect(error as? HanlinHostError == .unknownTool) }
        if temporary {
            #expect(fixture.row.agentSDKRecordData == nil && fixture.row.modelContext == nil)
        } else {
            let record = try JSONDecoder().decode(HanlinConversationRecord.self,
                from: #require(fixture.row.agentSDKRecordData))
            #expect(record.agentHomeStates == [try #require(saved.state)])
            #expect(record.entries.isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func stateConflictKeepsLocalDraftUntilExplicitRecovery() async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        let home = fixture.home
        home.state.set(.string("Accepted"), for: "note")
        let accepted = try home.saveState()
        home.state.set(.string("Unsaved local change"), for: "note")
        let local = home.state.snapshot
        var external = fixture.initial
        external.values["note"] = .string("Another writer")
        let latest = try fixture.owner.saveAgentHomeState(value(external), binding: fixture.binding,
            replacing: accepted.recordRevision)
        let originalBytes = fixture.row.agentSDKRecordData

        #expect(throws: HanlinHostError.storeConflict) { try home.saveState() }
        #expect(home.recordRevision == accepted.recordRevision)
        #expect(home.state.snapshot == local && home.hasUnsavedState)
        #expect(home.stateError as? HanlinHostError == .storeConflict)
        #expect(fixture.row.agentSDKRecordData == originalBytes)
        #expect(throws: HanlinHostError.storeConflict) { try home.reloadState() }
        #expect(home.state.snapshot == local && fixture.row.agentSDKRecordData == originalBytes)

        var changeNotifications = 0
        home.state.onChange = { _ in changeNotifications += 1 }
        try home.reloadState(discardingLocalChanges: true)
        #expect(changeNotifications == 0)
        #expect(home.state.snapshot == external && home.recordRevision == latest.recordRevision)
        #expect(!home.hasUnsavedState && home.stateError == nil)
        #expect(fixture.row.agentSDKRecordData == originalBytes)
        home.state.set(.string("Edit after recovery"), for: "note")
        #expect(changeNotifications == 1 && home.hasUnsavedState)
        #expect(fixture.row.agentSDKRecordData == originalBytes)
    }

    @Test(.timeLimit(.minutes(1)))
    func twoOriginalScenesKeepSeparateStateAndWholeRecordCAS() async throws {
        let fixture = try await makeFixture()
        let secondOwner = HanlinAppAgentSessionOwner()
        defer { fixture.owner.cancel(); secondOwner.cancel() }
        fixture.home.state.set(.string("First scene"), for: "note")
        _ = try fixture.home.saveState()
        let secondBinding = try await secondOwner.prepareAgentHome(conversation: fixture.row,
            conversationID: fixture.binding.stateKey.conversationID, sceneID: UUID(), temporary: false,
            modelContext: fixture.container.mainContext, profile: fixture.profile,
            toolAdapter: adapter(conversationID: fixture.binding.stateKey.conversationID,
                temporary: false, profile: fixture.profile), requireCurrentProfile: {})
        let second = try HanlinApplicationAgentHome(owner: secondOwner, binding: secondBinding,
            profile: fixture.profile, part: fixture.part, initialPresentation: fixture.initial)
        #expect(second.state.values.isEmpty && second.stateKey != fixture.home.stateKey)
        second.state.set(.string("Second scene"), for: "note")
        let secondSave = try second.saveState()
        fixture.home.state.set(.string("First scene still editing"), for: "note")
        let bytes = fixture.row.agentSDKRecordData
        #expect(throws: HanlinHostError.storeConflict) { try fixture.home.saveState() }
        #expect(fixture.row.agentSDKRecordData == bytes)
        #expect(fixture.home.state.values["note"] == .string("First scene still editing"))

        try fixture.home.reloadState(discardingLocalChanges: true)
        #expect(fixture.home.state.values["note"] == .string("First scene"))
        #expect(fixture.home.recordRevision == secondSave.recordRevision)
        fixture.home.state.set(.string("First scene recovered"), for: "note")
        _ = try fixture.home.saveState()
        let record = try JSONDecoder().decode(HanlinConversationRecord.self,
            from: #require(fixture.row.agentSDKRecordData))
        let homeStates = try #require(record.agentHomeStates)
        #expect(Set(homeStates.map(\.key)) == Set([fixture.home.stateKey, second.stateKey]))
        let retained = try #require(homeStates.first { $0.key == second.stateKey })
        #expect(try retained.value == value(second.state.snapshot))
        #expect(record.entries.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func invalidStoredPresentationIsPreservedForRecovery(wrongIdentity: Bool) async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        let invalid: HanlinJSONValue
        if wrongIdentity {
            let identity = PresentationMessageIdentity(appID: fixture.initial.identity.appID,
                conversationID: UUID(), messageID: fixture.profile.id)
            invalid = try value(.init(identity: identity, profile: fixture.initial.profile,
                values: ["note": .string("Belongs to another conversation")]))
        } else {
            invalid = .null
        }
        _ = try fixture.owner.saveAgentHomeState(invalid, binding: fixture.binding, replacing: nil)
        let bytes = fixture.row.agentSDKRecordData
        do {
            _ = try facade(fixture, binding: fixture.binding)
            Issue.record("Invalid original Home state was accepted")
        } catch {
            if wrongIdentity { #expect(error as? HanlinHostError == .invalidRecord) }
            else { #expect(error is DecodingError) }
        }
        #expect(fixture.row.agentSDKRecordData == bytes)
        #expect(fixture.home.state.snapshot == fixture.initial && fixture.home.recordRevision == nil)
        #expect(try fixture.owner.agentHomeState(fixture.binding).state?.value == invalid)
    }

    @Test(.timeLimit(.minutes(1)))
    func revokedProfileAndDisplayOnlyIdentityNeverAcquireStateAuthority() async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        let identity = PresentationMessageIdentity(appID: fixture.initial.identity.appID,
            conversationID: fixture.profile.id, messageID: fixture.profile.id)
        let invalid = MessagePresentationSnapshot(identity: identity, profile: fixture.initial.profile)
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinApplicationAgentHome(owner: fixture.owner, binding: fixture.binding,
                profile: fixture.profile, part: fixture.part, initialPresentation: invalid)
        }
        fixture.home.state.set(.string("Pending when revoked"), for: "note")
        let local = fixture.home.state.snapshot
        fixture.current.profile.revision += 1
        #expect(throws: HanlinHostError.staleContext) { try fixture.home.saveState() }
        #expect(fixture.home.state.snapshot == local && fixture.home.hasUnsavedState)
        #expect(fixture.row.agentSDKRecordData == nil)
        do {
            _ = try await fixture.home.catalog(forToolKey: "unavailable")
            Issue.record("Revoked profile reached catalog resolution")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        // Revoked execution authority must not block the original scoped Stop.
        // No invocation owns this ID, so the owner performs its existing no-op.
        try await fixture.home.cancelInvocation(UUID())
        #expect(fixture.row.agentSDKRecordData == nil)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)))
    func releasingOldFacadeCannotReleaseReplacementHomeBinding() async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        let replacementBinding = try await fixture.owner.prepareAgentHome(conversation: fixture.row,
            conversationID: fixture.binding.stateKey.conversationID, sceneID: fixture.binding.stateKey.sceneID,
            temporary: false, modelContext: fixture.container.mainContext, profile: fixture.profile,
            toolAdapter: fixture.adapter, requireCurrentProfile: {})
        let replacement = try facade(fixture, binding: replacementBinding)
        try await fixture.home.release()
        try await fixture.home.release()
        #expect(fixture.home.isReleased && !replacement.isReleased)
        #expect(throws: HanlinHostError.staleContext) { try fixture.home.saveState() }
        replacement.state.set(.string("New original binding"), for: "note")
        _ = try replacement.saveState()
        #expect(try fixture.owner.agentHomeState(replacementBinding).state != nil)
        try await replacement.release()
        #expect(throws: HanlinHostError.staleContext) { try replacement.requireCurrent() }
    }

    @Test(.timeLimit(.minutes(1)))
    func authoredKeyResolvesOriginalPreparedAliasAndCatalogRevision() async throws {
        let tool = MiniAppAuthoringTool(operation: .sdk)
        let declarations = HanlinComposerCapabilities.catalog().filter {
            $0.reference.kind == .tool && $0.reference.sourceID == "native.system"
                && $0.reference.capabilityID == tool.name
        }
        #expect(declarations.count == 1)
        let declaration = try #require(declarations.first)
        let attachment = declaration.makeAttachment()
        let schema = tool.openAIToolSchema()
        let source = HanlinCanonicalToolAuthority.NativeSource(entry: tool.catalogEntry,
            canonicalSchema: schema, modelSchema: schema, preferredAlias: "home_sdk_docs")
        let fixture = try await makeFixture(tools: [.init(attachment: attachment, exposure: .direct)],
            bindings: ["documentation": attachment.selectionKey], nativeSources: [source])
        defer { fixture.owner.cancel() }

        let expected = try await fixture.owner.agentHomeCatalog(fixture.binding, resolving: attachment)
        let actual = try await fixture.home.catalog(forToolKey: "documentation")
        #expect(actual.context == fixture.binding.session.context)
        #expect(actual.revision == expected.revision && actual.tools.map(\.route) == expected.tools.map(\.route))
        let route = try #require(actual.tools.first)
        #expect(actual.tools.count == 1 && route.route.alias == "home_sdk_docs")
        #expect(route.route.logicalToolID.localToolID.rawValue == tool.name && route.writeGuarantee == .readOnly)
        #expect(fixture.row.agentSDKRecordData == nil && (fixture.row.messages?.isEmpty ?? true))
        #expect(fixture.owner.bindings.isEmpty && fixture.owner.session?.isRunning == false)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func missingOrDisabledAuthoredSelectionCannotResolve(disabled: Bool) async throws {
        let attachment = HanlinCapabilityAttachment(
            reference: .init(kind: .tool, sourceID: "unavailable-provider", capabilityID: "unavailable-tool"),
            title: "A display title is not a route")
        let fixture = try await makeFixture(tools: disabled ? [.init(attachment: attachment, exposure: .disabled)] : [],
            bindings: ["operation": attachment.selectionKey])
        defer { fixture.owner.cancel() }
        do {
            _ = try await fixture.home.catalog(forToolKey: "operation")
            Issue.record("An unavailable or disabled selection acquired a route")
        } catch { #expect(error as? HanlinHostError == (disabled ? .denied : .unknownTool)) }
        #expect(fixture.row.agentSDKRecordData == nil && (fixture.row.messages?.isEmpty ?? true))
        #expect(fixture.owner.bindings.isEmpty && fixture.owner.session?.isRunning == false)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinJSONValue.integer(1), .number(1)])
    func originalBindingKeysKeepExactUTF8Identity(version: HanlinJSONValue) async throws {
        let attachment = HanlinCapabilityAttachment(
            reference: .init(kind: .tool, sourceID: "unavailable-provider", capabilityID: "disabled-tool"),
            title: "Disabled original selection")
        let composed = "caf\u{00E9}", decomposed = "cafe\u{0301}"
        #expect(composed == decomposed && !composed.utf8.elementsEqual(decomposed.utf8))
        let bindings = try HanlinObject<String>(uniqueMembers: [
            (key: composed, value: attachment.selectionKey),
            (key: decomposed, value: "not-a-selected-attachment")
        ])
        let fixture = try await makeFixture(tools: [.init(attachment: attachment, exposure: .disabled)],
            bindings: bindings, bindingsVersion: version)
        defer { fixture.owner.cancel() }
        for (key, expected) in [(composed, HanlinHostError.denied), (decomposed, .unknownTool)] {
            do {
                _ = try await fixture.home.catalog(forToolKey: key)
                Issue.record("Exact authored key acquired an unavailable route")
            } catch { #expect(error as? HanlinHostError == expected) }
        }
        #expect(fixture.row.agentSDKRecordData == nil && fixture.owner.bindings.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func unsupportedBindingMetadataNeverCreatesAnExecutableFacade() async throws {
        let source = HanlinJSONValue.string(Self.source)
        let cases: [(HanlinJSONValue, HanlinHostError)] = [
            (.object(["source": source, "bindings": .object([:])]), .unsupportedVersion),
            (.object(["source": source, "bindingsVersion": .number(2), "bindings": .object([:])]), .unsupportedVersion),
            (.object(["source": source, "bindingsVersion": .number(1), "bindings": .array([])]), .invalidArguments),
            (.object(["source": source, "bindingsVersion": .number(1),
                      "bindings": .object(["operation": .null])]), .invalidArguments)
        ]
        for (content, expected) in cases {
            do {
                let fixture = try await makeFixture(homeContent: content)
                fixture.owner.cancel()
                Issue.record("Unsupported Home binding metadata was accepted")
            } catch { #expect(error as? HanlinHostError == expected) }
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalOperationResultSurvivesIndependentFormCAS(stateConflict: Bool) async throws {
        let probe = OperationProbe()
        let fixture = try await operationFixture(probe: probe)
        defer { fixture.owner.cancel() }
        let renderer = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(renderer))
        fixture.home.state.set(.string("Local form before the operation"), for: "note")
        let local = fixture.home.state.snapshot
        var external = fixture.initial
        external.values["note"] = .string("A different saved form")
        if stateConflict {
            // The original owner writes another form after this facade's read,
            // before the operation starts. Its Session must preserve that state.
            _ = try fixture.owner.saveAgentHomeState(value(external), binding: fixture.binding, replacing: nil)
        }

        let action = toolAction(fixture, renderer: renderer)
        let result = try await fixture.home.performToolInvocation(action)
        #expect(probe.calls == 1 && !result.output.isError)
        #expect(result.session == fixture.binding.session && result.receipt.context == fixture.binding.session.context)
        #expect(result.output.modelText == probe.output)
        #expect(fixture.home.lastResult?.receipt == result.receipt)
        #expect(fixture.home.lastResultInvocation == action.toolInvocation)
        #expect(fixture.home.currentRendererResult?.runID == result.runID)
        let persisted = try fixture.owner.agentHomeState(fixture.binding)
        if stateConflict {
            #expect(fixture.home.stateError as? HanlinHostError == .storeConflict)
            #expect(fixture.home.state.snapshot == local && fixture.home.hasUnsavedState)
            #expect(fixture.home.recordRevision == nil)
            #expect(try persisted.state?.value == value(external))
        } else {
            #expect(fixture.home.stateError == nil && !fixture.home.hasUnsavedState)
            #expect(fixture.home.recordRevision == persisted.recordRevision)
            #expect(try persisted.state?.value == value(local))
            let reopened = try facade(fixture, binding: fixture.binding)
            #expect(reopened.state.snapshot == local)
        }
        #expect(fixture.home.pendingInvocationIDs.isEmpty)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
        let record = try JSONDecoder().decode(HanlinConversationRecord.self,
            from: #require(fixture.row.agentSDKRecordData))
        #expect(!record.entries.isEmpty)
        fixture.current.profile.revision += 1
        #expect(fixture.home.currentRendererResult == nil)
        #expect(fixture.home.lastResult?.receipt == result.receipt)
    }

    @Test(.timeLimit(.minutes(1)))
    func repeatedOriginalInvocationDoesNotReplayOrEraseItsFirstReceipt() async throws {
        let probe = OperationProbe()
        let fixture = try await operationFixture(probe: probe)
        defer { fixture.owner.cancel() }
        let renderer = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(renderer))
        let action = toolAction(fixture, renderer: renderer, purpose: .explicitAction)
        let first = try await fixture.home.performToolInvocation(action)
        let bytes = fixture.row.agentSDKRecordData
        do {
            _ = try await fixture.home.performToolInvocation(action)
            Issue.record("The same logical Home invocation was replayed")
        } catch let failure as HanlinAgentHostOperationFailure {
            #expect(failure.session == fixture.binding.session)
            #expect(failure.effectState == .notDispatched && failure.receipt == nil)
            // This receipt concerns the denied duplicate attempt. The first
            // actual operation and its full receipt remain authoritative.
        }
        #expect(probe.calls == 1 && fixture.row.agentSDKRecordData == bytes)
        #expect(fixture.home.lastResult?.runID == first.runID)
        #expect(fixture.home.lastResult?.receipt == first.receipt)
        #expect(fixture.home.lastFailureInvocation == action.toolInvocation)
        #expect(fixture.home.pendingInvocationIDs.isEmpty)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)))
    func automaticQueryCannotAcquireOriginalMutationRoute() async throws {
        let probe = OperationProbe()
        let fixture = try await operationFixture(probe: probe, operation: .write)
        defer { fixture.owner.cancel() }
        let renderer = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(renderer))
        let catalog = try await fixture.home.catalog(forToolKey: "operation")
        #expect(catalog.tools.count == 1 && catalog.tools[0].writeGuarantee == .hostManagedMutation)
        let action = toolAction(fixture, renderer: renderer, arguments: .object([
            "files": .array([.object(["path": .string("unused.ts"), "content": .string("not executed")])])
        ]))
        do {
            _ = try await fixture.home.performToolInvocation(action)
            Issue.record("Automatic Query entered a mutating native route")
        } catch { #expect(error as? HanlinHostError == .denied) }
        #expect(probe.calls == 0 && fixture.row.agentSDKRecordData == nil)
        #expect(fixture.home.lastResult == nil && fixture.home.pendingInvocationIDs.isEmpty)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        "missing-context", "unmounted", "renderer", "generation", "conversation", "part", "statement"
    ])
    func typedInvocationMustMatchActualMountedOwnerBoundary(mismatch: String) async throws {
        let probe = OperationProbe()
        let fixture = try await operationFixture(probe: probe)
        defer { fixture.owner.cancel() }
        let actual = renderer(fixture)
        if mismatch != "unmounted" { fixture.home.rendererLifecycle(.mounted(actual)) }
        let context = PresentationToolInvocationContext(invocationID: UUID(),
            identity: mismatch == "conversation"
                ? .init(appID: actual.identity.appID, conversationID: UUID(), messageID: fixture.profile.id)
                : actual.identity,
            partID: mismatch == "part" ? "another-part" : actual.partID,
            rendererID: mismatch == "renderer" ? UUID() : actual.rendererID,
            generation: mismatch == "generation" ? actual.generation + 1 : actual.generation,
            statementID: mismatch == "statement" ? " " : "original-query", purpose: .query)
        let action = PresentationAction(identity: fixture.part.identity, partID: fixture.part.id, name: "tool",
            parameters: ["kind": .string("tool"), "name": .string("operation"), "args": .object([:])],
            toolInvocation: mismatch == "missing-context" ? nil : context)
        do {
            _ = try await fixture.home.performToolInvocation(action)
            Issue.record("Invalid original presentation provenance reached the Home owner")
        } catch {
            let expected: HanlinHostError = mismatch == "missing-context" ? .denied
                : mismatch == "statement" ? .invalidArguments : .staleContext
            #expect(error as? HanlinHostError == expected)
        }
        #expect(probe.calls == 0 && fixture.row.agentSDKRecordData == nil)
        #expect(fixture.home.pendingInvocationIDs.isEmpty && fixture.home.lastResult == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func lateOldInvalidationCannotRetireCurrentRenderer() async throws {
        let probe = OperationProbe()
        let fixture = try await operationFixture(probe: probe)
        defer { fixture.owner.cancel() }
        let old = renderer(fixture)
        let current = renderer(fixture, generation: old.generation + 1)
        fixture.home.rendererLifecycle(.mounted(old))
        fixture.home.rendererLifecycle(.mounted(current))
        fixture.home.rendererLifecycle(.invalidated(old))
        #expect(fixture.home.rendererGeneration == current)
        do {
            _ = try await fixture.home.performToolInvocation(toolAction(fixture, renderer: old))
            Issue.record("An old renderer reused current Home authority")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        let result = try await fixture.home.performToolInvocation(toolAction(fixture, renderer: current))
        #expect(probe.calls == 1 && fixture.home.currentRendererResult?.receipt == result.receipt)
        fixture.home.rendererLifecycle(.invalidated(current))
        #expect(fixture.home.rendererGeneration == nil && fixture.home.currentRendererResult == nil)
        #expect(fixture.home.lastResult?.receipt == result.receipt)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalAwaitCannotPublishAfterRendererOrProfileRevocation(profileRevoked: Bool) async throws {
        let probe = OperationProbe(paused: true)
        let fixture = try await operationFixture(probe: probe)
        let original = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(original))
        let action = toolAction(fixture, renderer: original)
        let work = Task { @MainActor in
            defer { probe.operationFinished() }
            return try await fixture.home.performToolInvocation(action)
        }
        defer { work.cancel(); probe.resume(); fixture.owner.cancel() }
        await probe.waitForEntryOrCompletion()
        try #require(probe.calls == 1)
        if profileRevoked {
            fixture.current.profile.revision += 1
        } else {
            fixture.home.rendererLifecycle(.invalidated(original))
            let replacement = renderer(fixture, generation: original.generation + 1)
            fixture.home.rendererLifecycle(.mounted(replacement))
            fixture.home.rendererLifecycle(.invalidated(original))
            #expect(fixture.home.rendererGeneration == replacement)
        }
        probe.resume()
        do {
            _ = try await work.value
            Issue.record("A revoked Home callback published a late result")
        } catch let failure as HanlinAgentHostOperationFailure {
            #expect(failure.session == fixture.binding.session)
            #expect(failure.receipt == nil || failure.receipt?.context == fixture.binding.session.context)
        } catch {
            #expect(error is CancellationError || error as? HanlinHostError == .staleContext
                || error as? HanlinHostError == .cancelled)
        }
        try await fixture.home.cancelInvocation(try #require(action.toolInvocation).invocationID)
        #expect(probe.calls == 1 && fixture.home.pendingInvocationIDs.isEmpty)
        #expect(fixture.home.currentRendererResult == nil)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)))
    func presentationNumericFailureRetainsActualCompletedOperation() async throws {
        let probe = OperationProbe(output: "{\"value\":9007199254740993}")
        let fixture = try await operationFixture(probe: probe)
        defer { fixture.owner.cancel() }
        let renderer = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(renderer))
        do {
            _ = try await fixture.home.performPresentationToolInvocation(toolAction(fixture, renderer: renderer))
            Issue.record("The renderer silently rounded an original integer")
        } catch let error as HanlinContractError {
            guard case .integerNotExact(let value, let destination, _) = error else {
                Issue.record("Unexpected original value error: \(error)")
                return
            }
            #expect(value == "9007199254740993" && destination == HanlinNumericDestination.javaScriptBinary64.rawValue)
        }
        #expect(probe.calls == 1)
        #expect(fixture.home.lastResult?.output.modelText == probe.output)
        #expect(fixture.home.lastResult?.output.isError == false)
        #expect(fixture.home.lastResult?.receipt.context == fixture.binding.session.context)
        #expect(fixture.home.pendingInvocationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func explicitStopDuringOriginalCatalogPreparation(cancel: Bool) async throws {
        let declaration = try #require(HanlinComposerCapabilities.catalog().first {
            $0.reference.kind == .skill && $0.reference.sourceID == "hanlin.skills"
        })
        let skill = try #require(HanlinSkillCatalog.shared.resolve(rawID: declaration.reference.capabilityID))
        let preparation = CatalogPreparationProbe()
        let catalog = HanlinSkillCatalog()
        // Use the existing original instruction-loader boundary, never a fake
        // Host or a second catalog/dispatch implementation.
        catalog.register(skill: skill, instructionLoader: { await preparation.load() })
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("home-catalog-stop-" + UUID().uuidString, isDirectory: true)
        let skillStore = SkillStore(rootDirectoryURL: directory, onCatalogChange: {})
        defer { try? FileManager.default.removeItem(at: directory) }
        let native = OperationProbe()
        let fixture = try await operationFixture(probe: native,
            additionalTools: [.init(attachment: declaration.makeAttachment(), exposure: .direct)],
            catalog: catalog, skillStore: skillStore)
        #expect(preparation.calls == 0)
        let mounted = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(mounted))
        let action = toolAction(fixture, renderer: mounted, purpose: .explicitAction)
        let invocation = try #require(action.toolInvocation)
        let work = Task { @MainActor in
            defer { preparation.operationFinished() }
            return try await fixture.home.performToolInvocation(action)
        }
        defer { work.cancel(); preparation.resume(); fixture.owner.cancel() }
        await preparation.waitForEntryOrCompletion()
        try #require(preparation.isHeld && preparation.calls == 1)
        #expect(fixture.home.pendingInvocationIDs == [invocation.invocationID])
        #expect(native.calls == 0 && fixture.row.agentSDKRecordData == nil)
        #expect(fixture.owner.session?.isRunning == false)
        if cancel { try await fixture.home.cancelInvocation(invocation.invocationID) }
        // The renderer and loader remain current. Only explicit Stop can prevent
        // this still-held original preparation from entering the Owner operation.
        #expect(preparation.isHeld && fixture.home.rendererGeneration == mounted)
        preparation.resume()
        if cancel {
            do {
                _ = try await work.value
                Issue.record("Stop during original catalog preparation was lost before admission")
            } catch { #expect(error as? HanlinHostError == .cancelled) }
            #expect(native.calls == 0 && fixture.row.agentSDKRecordData == nil)
            #expect(fixture.home.lastResult == nil && fixture.home.lastFailure == nil)
        } else {
            let result = try await work.value
            #expect(native.calls == 1 && fixture.row.agentSDKRecordData != nil)
            #expect(result.receipt.context == fixture.binding.session.context)
            #expect(fixture.home.lastResult?.receipt == result.receipt)
        }
        #expect(preparation.calls == 1 && !preparation.isHeld)
        #expect(fixture.home.pendingInvocationIDs.isEmpty && fixture.home.rendererGeneration == mounted)
        #expect(fixture.owner.session?.isRunning == false)
        #expect(fixture.owner.bindings.isEmpty && (fixture.row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalAPIFactoryRetainsItsManagerUntilRelease(temporary: Bool) async throws {
        let container = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let row = ChatRecords(name: "Original facade factory", type: "chat")
        if !temporary { context.insert(row) }
        context.insert(UserInfo(useMemory: false, useMap: false, useCalendar: false, useSearch: false,
            useKnowledge: false, useCode: false, useHealth: false, useWeather: false, useCanvas: false))
        try context.save()
        let conversationID = try #require(row.id)
        let profile = HanlinAgentProfile(name: "Original factory profile",
            model: .init(provider: "fixture", modelID: "not-acquired"), defaultToolExposure: .disabled,
            home: .init(kind: .openUI, content: .object(["source": .string(Self.source)])))
        let current = CurrentProfile(profile)
        let appID = HanlinApplicationContextRegistry.configuration(for: container).appIdentifier
        let resolved = try ProfileResolver.resolve(host: OpenUICatalogs.host(appID: appID,
            capabilities: ["original-host-actions"]), conversationID: conversationID)
        let identity = PresentationMessageIdentity(appID: appID, conversationID: conversationID, messageID: profile.id)
        let initial = MessagePresentationSnapshot(identity: identity, profile: resolved)
        let part = MessageRichPart(id: "agent-home-\(profile.id.uuidString)-\(profile.revision)",
            identity: identity, streamOrder: 0, catalogVersions: resolved.catalogs.map(\.reference),
            payload: .openUI(program: Self.source, target: .swiftui), isComplete: true)
        let owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        // No caller-owned APIManager exists. Its original weak profile callback
        // must remain available through the facade's retained factory manager.
        let home = try await HanlinApplicationAgentHome.prepare(owner: owner, conversation: row,
            conversationID: conversationID, sceneID: UUID(), temporary: temporary, modelContext: context,
            profile: profile, localeIdentifier: "en", part: part, initialPresentation: initial,
            requireCurrentProfile: {
                guard current.profile == profile else { throw HanlinHostError.staleContext }
            })
        try home.requireCurrent()
        #expect(home.profile == profile && owner.session?.isRunning == false)
        #expect(owner.bindings.isEmpty && (row.messages?.isEmpty ?? true))
        #expect(try context.fetch(FetchDescriptor<AllModels>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<APIKeys>()).isEmpty)
        home.state.set(.string("Original factory state"), for: "note")
        _ = try home.saveState()
        try home.reloadState()
        #expect(home.state.snapshot.values["note"] == .string("Original factory state"))
        current.profile.instructions = "Revoked without changing profile ID or revision"
        #expect(throws: HanlinHostError.staleContext) { try home.requireCurrent() }
        try await home.release()
        #expect(home.isReleased)
        #expect(throws: HanlinHostError.staleContext) { try home.requireCurrent() }
        #expect(owner.bindings.isEmpty && (row.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)))
    func fullFrozenProfileMustMatchOriginalOwnerAtConstruction() async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        var different = fixture.profile
        different.instructions = "Different instructions with the same display identity and revision"
        #expect(different.id == fixture.profile.id && different.revision == fixture.profile.revision)
        #expect(throws: HanlinHostError.staleContext) {
            _ = try HanlinApplicationAgentHome(owner: fixture.owner, binding: fixture.binding,
                profile: different, part: fixture.part, initialPresentation: fixture.initial)
        }
        try fixture.home.requireCurrent()
        #expect(fixture.row.agentSDKRecordData == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func missingOriginalReceiptKeepsUncertaintyAndLocalState() async throws {
        let fixture = try await makeFixture()
        defer { fixture.owner.cancel() }
        fixture.home.state.set(.string("Unsaved form"), for: "note")
        let local = fixture.home.state.snapshot
        let invocationID = UUID()
        let receipt = try await fixture.home.invocationReceipt(invocationID)
        #expect(receipt.invocationID == invocationID && receipt.status == .missing)
        #expect(receipt.effectState == .uncertain && receipt.result == nil && receipt.output == nil)
        #expect(receipt.workflowReceipt == nil && receipt.recordRevision == nil)
        #expect(fixture.home.state.snapshot == local && fixture.home.hasUnsavedState)
        #expect(fixture.home.recordRevision == nil && fixture.row.agentSDKRecordData == nil)
        #expect(fixture.home.lastResult == nil && fixture.home.pendingInvocationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func originalReceiptReopensWithoutRelabellingHistoryOrDispatching() async throws {
        let native = OperationProbe()
        let fixture = try await operationFixture(probe: native)
        defer { fixture.owner.cancel() }
        let mounted = renderer(fixture)
        fixture.home.rendererLifecycle(.mounted(mounted))
        let action = toolAction(fixture, renderer: mounted, purpose: .explicitAction)
        let invocationID = try #require(action.toolInvocation).invocationID
        let result = try await fixture.home.performToolInvocation(action)
        let original = try await fixture.home.invocationReceipt(invocationID)
        #expect(original.status == .retained)
        let originalEvent = try #require(original.result)
        let bytes = fixture.row.agentSDKRecordData
        try await fixture.home.release()

        let owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let adapter = HanlinAISDKToolAdapter(session: .init(
            chatID: fixture.binding.session.conversationID.uuidString, isTemporaryChat: false,
            agentProfile: fixture.profile), preparedTools: fixture.adapter.preparedTools)
        let binding = try await owner.prepareAgentHome(conversation: fixture.row,
            conversationID: fixture.binding.session.conversationID, sceneID: UUID(),
            temporary: false, modelContext: fixture.container.mainContext, profile: fixture.profile,
            toolAdapter: adapter, requireCurrentProfile: {
                guard fixture.current.profile == fixture.profile else { throw HanlinHostError.staleContext }
            })
        let home = try HanlinApplicationAgentHome(owner: owner, binding: binding, profile: fixture.profile,
            part: fixture.part, initialPresentation: fixture.initial)
        let acceptedRevision = home.recordRevision
        #expect(binding.session != result.session)
        let recovered = try await home.invocationReceipt(invocationID)
        let event = try #require(recovered.result)
        #expect(recovered.status == .retained && recovered.invocationID == invocationID)
        #expect(event.resultID == originalEvent.resultID && event.call == originalEvent.call)
        #expect(event.call.session == result.session && event.call.runID == result.runID)
        #expect(event.result == result.receipt.metadataReceipt())
        #expect(recovered.workflowReceipt?.session == result.session)
        #expect(recovered.effectState == result.receipt.effectState && recovered.output == original.output)
        #expect(recovered.output != nil && native.calls == 1)
        #expect(home.recordRevision == acceptedRevision && fixture.row.agentSDKRecordData == bytes)
        #expect(home.lastResult == nil && home.pendingInvocationIDs.isEmpty)
        fixture.current.profile.instructions = "Receipt access revoked without changing display identity"
        #expect(throws: HanlinHostError.staleContext) { try home.requireCurrent() }
        do {
            _ = try await home.invocationReceipt(invocationID)
            Issue.record("Receipt payload crossed a revoked original profile")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        try await home.release()
        #expect(native.calls == 1 && fixture.row.agentSDKRecordData == bytes)
    }

    @MainActor private final class CatalogPreparationProbe {
        private var held: CheckedContinuation<Void, Never>?
        private var waiting: [CheckedContinuation<Void, Never>] = []
        private var finished = false
        private(set) var calls = 0
        var isHeld: Bool { held != nil }

        func load() async -> String {
            calls += 1
            await withCheckedContinuation { continuation in
                held = continuation
                signal()
            }
            return "Original catalog preparation fixture; no Skill execution."
        }
        func waitForEntryOrCompletion() async {
            guard !isHeld, !finished else { return }
            await withCheckedContinuation { waiting.append($0) }
        }
        func operationFinished() { finished = true; signal() }
        func resume() { let continuation = held; held = nil; continuation?.resume() }
        private func signal() {
            let continuations = waiting; waiting.removeAll()
            for continuation in continuations { continuation.resume() }
        }
    }

    /// A controlled executor at the original adapter boundary. Session, Host,
    /// admission, dispatcher and durable record are the production implementations.
    @MainActor private final class OperationProbe {
        let output: String
        private let paused: Bool
        private var held: CheckedContinuation<Void, Never>?
        private var waiting: [CheckedContinuation<Void, Never>] = []
        private var finished = false
        private(set) var calls = 0

        init(output: String = "{\"value\":17}", paused: Bool = false) {
            self.output = output; self.paused = paused
        }
        func execute() async -> NativeToolResult {
            calls += 1
            signal()
            if paused { await withCheckedContinuation { held = $0 } }
            return NativeToolResult(modelText: output, outcome: .succeeded, isStoreEligible: false)
        }
        func waitForEntryOrCompletion() async {
            guard calls == 0, !finished else { return }
            await withCheckedContinuation { waiting.append($0) }
        }
        func operationFinished() { finished = true; signal() }
        func resume() { let continuation = held; held = nil; continuation?.resume() }
        private func signal() {
            let continuations = waiting; waiting.removeAll()
            for continuation in continuations { continuation.resume() }
        }
    }

    private func operationFixture(probe: OperationProbe,
                                  operation: MiniAppAuthoringTool.Operation = .sdk,
                                  additionalTools: [HanlinAgentToolSelection] = [],
                                  catalog: HanlinSkillCatalog = .shared,
                                  skillStore: SkillStore = .shared) async throws -> Fixture {
        let tool = MiniAppAuthoringTool(operation: operation)
        let declarations = HanlinComposerCapabilities.catalog().filter {
            $0.reference.kind == .tool && $0.reference.sourceID == "native.system"
                && $0.reference.capabilityID == tool.name
        }
        try #require(declarations.count == 1)
        let attachment = declarations[0].makeAttachment()
        let schema = tool.openAIToolSchema()
        let source = HanlinCanonicalToolAuthority.NativeSource(entry: tool.catalogEntry,
            canonicalSchema: schema, modelSchema: schema, preferredAlias: "home_original_operation")
        let executors = AssistantToolBridge.Executors(executeNative: { _, _, _, _ in
            await probe.execute()
        }, executeScripting: { _, _ in
            Issue.record("Home native fixture entered a script")
            return NativeToolResult(modelText: "Unexpected script dispatch", outcome: .failed)
        })
        return try await makeFixture(tools: [.init(attachment: attachment, exposure: .direct)] + additionalTools,
            bindings: ["operation": attachment.selectionKey], nativeSources: [source], executors: executors,
            catalog: catalog, skillStore: skillStore)
    }

    private func renderer(_ fixture: Fixture, generation: Int = 3) -> PresentationRendererGeneration {
        .init(rendererID: UUID(), identity: fixture.part.identity, partID: fixture.part.id, generation: generation)
    }

    private func toolAction(_ fixture: Fixture, renderer: PresentationRendererGeneration,
                            purpose: PresentationToolInvocationPurpose = .query,
                            arguments: PresentationValue = .object([:])) -> PresentationAction {
        let invocation = PresentationToolInvocationContext(invocationID: UUID(), identity: renderer.identity,
            partID: renderer.partID, rendererID: renderer.rendererID, generation: renderer.generation,
            statementID: "original-query", purpose: purpose)
        return .init(identity: fixture.part.identity, partID: fixture.part.id, name: "tool",
            parameters: ["kind": .string("tool"), "name": .string("operation"), "args": arguments],
            toolInvocation: invocation)
    }

    private static let source = "root = Text(\"Original Home\");"

    @MainActor private final class CurrentProfile {
        var profile: HanlinAgentProfile
        init(_ profile: HanlinAgentProfile) { self.profile = profile }
    }

    private struct Fixture {
        let container: ModelContainer
        let row: ChatRecords
        let owner: HanlinAppAgentSessionOwner
        let adapter: HanlinAISDKToolAdapter
        let binding: HanlinAppAgentSessionOwner.HomeBinding
        let profile: HanlinAgentProfile
        let current: CurrentProfile
        let initial: MessagePresentationSnapshot
        let part: MessageRichPart
        let home: HanlinApplicationAgentHome
    }

    private func makeFixture(temporary: Bool = false,
                             tools: [HanlinAgentToolSelection] = [],
                             bindings: HanlinObject<String>? = nil,
                             bindingsVersion: HanlinJSONValue = .integer(1),
                             nativeSources: [HanlinCanonicalToolAuthority.NativeSource] = [],
                             executors: AssistantToolBridge.Executors? = nil,
                             catalog: HanlinSkillCatalog = .shared,
                             skillStore: SkillStore = .shared,
                             homeContent: HanlinJSONValue? = nil) async throws -> Fixture {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let row = ChatRecords(name: "Original Home facade", type: "chat")
        if !temporary { container.mainContext.insert(row); try container.mainContext.save() }
        let conversationID = try #require(row.id)
        var content: HanlinObject<HanlinJSONValue> = ["source": .string(Self.source)]
        if let bindings {
            content["bindingsVersion"] = bindingsVersion
            content["bindings"] = .object(bindings.mapValues(HanlinJSONValue.string))
        }
        let profile = HanlinAgentProfile(name: "Home facade",
            model: .init(provider: "fixture", modelID: "primary"), tools: tools, defaultToolExposure: .disabled,
            home: .init(kind: .openUI, content: homeContent ?? .object(content)))
        let current = CurrentProfile(profile)
        let owner = HanlinAppAgentSessionOwner()
        var prepared = false
        defer { if !prepared { owner.cancel() } }
        let adapter = try adapter(conversationID: conversationID, temporary: temporary, profile: profile,
            nativeSources: nativeSources, executors: executors, catalog: catalog, skillStore: skillStore)
        let binding = try await owner.prepareAgentHome(conversation: row, conversationID: conversationID,
            sceneID: UUID(), temporary: temporary, modelContext: container.mainContext, profile: profile,
            toolAdapter: adapter, requireCurrentProfile: {
                guard current.profile == profile else { throw HanlinHostError.staleContext }
            })
        let host = try OpenUICatalogs.host(appID: binding.session.context.namespace.app,
            capabilities: ["original-host-actions"])
        let resolved = try ProfileResolver.resolve(host: host, conversationID: conversationID)
        let identity = PresentationMessageIdentity(appID: binding.session.context.namespace.app, conversationID: conversationID,
            messageID: profile.id)
        let initial = MessagePresentationSnapshot(identity: identity, profile: resolved)
        let part = MessageRichPart(id: "agent-home-\(profile.id.uuidString)-\(profile.revision)",
            identity: identity, streamOrder: 0, catalogVersions: resolved.catalogs.map(\.reference),
            payload: .openUI(program: Self.source, target: .swiftui), isComplete: true)
        let home = try HanlinApplicationAgentHome(owner: owner, binding: binding, profile: profile,
            part: part, initialPresentation: initial)
        prepared = true
        return .init(container: container, row: row, owner: owner, adapter: adapter, binding: binding,
            profile: profile, current: current, initial: initial, part: part, home: home)
    }

    private func facade(_ fixture: Fixture,
                        binding: HanlinAppAgentSessionOwner.HomeBinding) throws -> HanlinApplicationAgentHome {
        try .init(owner: fixture.owner, binding: binding, profile: fixture.profile, part: fixture.part,
            initialPresentation: fixture.initial)
    }

    private func adapter(conversationID: UUID, temporary: Bool,
                         profile: HanlinAgentProfile,
                         nativeSources: [HanlinCanonicalToolAuthority.NativeSource] = [],
                         executors suppliedExecutors: AssistantToolBridge.Executors? = nil,
                         catalog: HanlinSkillCatalog = .shared,
                         skillStore: SkillStore = .shared) throws -> HanlinAISDKToolAdapter {
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: nativeSources, mcpTools: [])
        let executors = suppliedExecutors ?? AssistantToolBridge.Executors(executeNative: { _, _, _, _ in
            Issue.record("State-only facade fixture entered a native tool")
            return NativeToolResult(modelText: "Unexpected native dispatch", outcome: .failed)
        }, executeScripting: { _, _ in
            Issue.record("State-only facade fixture entered a script")
            return NativeToolResult(modelText: "Unexpected script dispatch", outcome: .failed)
        })
        return .init(session: .init(chatID: conversationID.uuidString, isTemporaryChat: temporary,
            agentProfile: profile), preparedTools: .init(authority: authority, executors: executors),
            catalog: catalog, skillStore: skillStore)
    }

    private func value(_ snapshot: MessagePresentationSnapshot) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(snapshot))
    }
}
