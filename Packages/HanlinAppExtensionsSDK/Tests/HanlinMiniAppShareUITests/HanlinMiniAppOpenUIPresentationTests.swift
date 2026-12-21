#if canImport(UIKit) && canImport(WebKit)
import Foundation
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinScriptExtensions
import Testing
import SwiftUI
import UIKit
import WebKit
@testable import HanlinMiniAppShareUI

@Suite(.serialized)
@MainActor
struct HanlinMiniAppOpenUIPresentationTests {
    @Test func resultSelectsOnlyTheDeclaredKey() throws {
        let values: [String: PresentationValue] = [
            "$input": .object(["privateInput": .string("Not returned")]),
            "$result": .object(["name": .string("מרים / Miriam"), "accepted": .bool(true)]),
            "$unrelated": .string("Not returned either")
        ]
        let output = try HanlinMiniAppOpenUIValues.output(from: values, resultStateKey: "$result")
        #expect(output == .object(["name": .string("מרים / Miriam"), "accepted": .bool(true)]))
        #expect(values["$unrelated"] == .string("Not returned either"))
    }

    @Test(arguments: ["result", "$result.name", "/$result"])
    func stateKeyDoesNotIntroduceAliasOrPathSyntax(_ key: String) throws {
        let values: [String: PresentationValue] = ["$result": .object(["name": .string("Actual")])]
        do {
            _ = try HanlinMiniAppOpenUIValues.output(from: values, resultStateKey: key)
            Issue.record("An absent declared raw key selected another value")
        } catch HanlinNativePresentationError.outputUnavailable {}
    }

    @Test func canonicallyEquivalentKeyCannotSelectAnotherSpelling() throws {
        let stored = "$re\u{0301}sultat"
        let declared = "$résultat"
        #expect(stored == declared)
        #expect(!stored.utf8.elementsEqual(declared.utf8))
        let values: [String: PresentationValue] = [stored: .string("Exact stored bytes")]
        do {
            _ = try HanlinMiniAppOpenUIValues.output(from: values, resultStateKey: declared)
            Issue.record("Swift String equivalence must not change the installed raw key")
        } catch HanlinNativePresentationError.outputUnavailable {}
        let output = try HanlinMiniAppOpenUIValues.output(from: values, resultStateKey: stored)
        #expect(output == .string("Exact stored bytes"))
    }

    @Test func presentNullRemainsAConfirmedValue() throws {
        let output = try HanlinMiniAppOpenUIValues.output(from: ["$result": .null], resultStateKey: "$result")
        #expect(output == .null)
    }

    @Test func falseAndEmptyTextAreNotMissing() throws {
        let flag = try HanlinMiniAppOpenUIValues.output(from: ["$flag": .bool(false)], resultStateKey: "$flag")
        let text = try HanlinMiniAppOpenUIValues.output(from: ["$text": .string("")], resultStateKey: "$text")
        #expect(flag == .bool(false))
        #expect(text == .string(""))
    }

    @Test func ordinaryFormKeyReturnsItsOriginalMap() throws {
        let values: [String: PresentationValue] = [
            "contact": .object(["name": .string("Miriam"), "choices": .array([.string("a"), .string("b")])]),
            "$input": .string("Do not leak")
        ]
        let output = try HanlinMiniAppOpenUIValues.output(from: values, resultStateKey: "contact")
        #expect(output == .object(["name": .string("Miriam"), "choices": .array([.string("a"), .string("b")])]))
    }

    @Test func originalDateWireAndNegativeZeroSurviveTheOutputBoundary() throws {
        let output = try HanlinMiniAppOpenUIValues.output(from: [
            "$result": .object([
                "date": .object(["__hanlinOpenUIDate": .string("2026-12-07T00:00:00.000Z")]),
                "amount": .number(-0.0)
            ])
        ], resultStateKey: "$result")
        guard case .object(let fields) = output,
              case .number(let amount)? = fields["amount"] else {
            Issue.record("The original negative-zero JSON number was lost")
            return
        }
        #expect(amount.sign == .minus)
        #expect(fields["date"] == .object(["__hanlinOpenUIDate": .string("2026-12-07T00:00:00.000Z")]))
    }

    @Test func lowerStateIsConvertedWithoutReseedingResumedValues() throws {
        let original: [String: HanlinValue] = [
            "$input": .array([.bool(false), .string("Initial payload")]),
            "$inputText": .string("Original text"),
            "$name": .string("Edited draft שלום"),
            "$result": .null
        ]
        let restored = try HanlinMiniAppOpenUIValues.presentationState(original)
        #expect(restored["$input"] == .array([.bool(false), .string("Initial payload")]))
        #expect(restored["$inputText"] == .string("Original text"))
        #expect(restored["$name"] == .string("Edited draft שלום"))
        let roundTrip = try HanlinMiniAppOpenUIValues.platformState(restored)
        #expect(roundTrip == original)
    }

    @Test func unsafeInputIntegerUsesTheOriginalBinary64Rejection() throws {
        do {
            _ = try HanlinMiniAppOpenUIValues.presentationState([
                "$input": .object(["value": .integer(9_007_199_254_740_992)])
            ])
            Issue.record("The upper adapter rounded an exact native integer")
        } catch let error as HanlinContractError {
            #expect(error == .integerNotExact(
                value: "9007199254740992", destination: HanlinNumericDestination.javaScriptBinary64.rawValue, path: "/$input/value"
            ))
        }
    }

    @Test func inputUnicodeCollisionUsesTheOriginalPresentationBridge() throws {
        let input: HanlinValue = .object(try HanlinObject(uniqueMembers: [
            (key: "é", value: .string("first")),
            (key: "e\u{0301}", value: .string("second"))
        ]))
        do {
            _ = try HanlinMiniAppOpenUIValues.presentationState(["$input": input])
            Issue.record("The upper adapter discarded a distinct UTF-8 input key")
        } catch PresentationValueConversionError.objectKeyCollision(let path) {
            #expect(path.hasPrefix("/$input/"))
        }
    }

    @Test func fullStateUsesOneAggregatePlainJSONBudget() throws {
        let limits = HanlinValueLimits(maximumPayloadBytes: 20)
        let values: [String: PresentationValue] = [
            "$result": .string("small"), "$other": .string("another field")
        ]
        let result = try HanlinMiniAppOpenUIValues.output(
            from: values, resultStateKey: "$result", limits: limits
        )
        #expect(result == .string("small"))
        do {
            _ = try HanlinMiniAppOpenUIValues.platformState(values, limits: limits)
            Issue.record("Per-field success must not bypass the aggregate state budget")
        } catch let error as HanlinContractError {
            guard case .sizeLimitExceeded = error else { throw error }
        }
    }

    @Test func nonfinitePresentationStateCannotBecomeJSON() throws {
        #expect(throws: EncodingError.self) {
            try HanlinMiniAppOpenUIValues.platformState(["$result": .number(.infinity)])
        }
    }

    @Test func profileUsesOnlyOriginalInstalledCatalogAndNativeTarget() throws {
        let profile = try HanlinMiniAppOpenUIPresentation.resolveProfile(
            .init("hanlin.standard", version: 1), appID: "test.original.share", sessionID: UUID()
        )
        #expect(profile.profile.reference == .init("hanlin.standard", version: 1))
        let originalCatalog = try OpenUICatalogs.original().reference
        #expect(profile.catalogs.map(\.reference) == [originalCatalog])
        #expect(profile.capabilities.isEmpty)
        #expect(profile.renderTargets == [.swiftui])
    }

    @Test(arguments: [
        PresentationReference("uninstalled.profile", version: 1),
        PresentationReference("hanlin.standard", version: 999)
    ])
    func unavailablePinnedProfileDoesNotFallBack(_ reference: PresentationReference) throws {
        #expect(throws: PresentationResolutionError.profileUnavailable) {
            try HanlinMiniAppOpenUIPresentation.resolveProfile(
                reference, appID: "test.original.share", sessionID: UUID()
            )
        }
    }

    @Test func retiredMountCallbacksCannotRegainAuthorityAfterTheSameOwnerRemounts() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation()
        let snapshot = owner.state.snapshot
        let oldLease = owner.beginMount()
        let oldRenderer = renderer(for: owner)
        owner.receiveLifecycle(.mounted(oldRenderer), lease: oldLease)
        try owner.validateRendererState(snapshot, lease: oldLease)
        owner.endMount(oldLease)
        let newLease = owner.beginMount()
        let currentRenderer = renderer(for: owner)
        owner.receiveLifecycle(.mounted(currentRenderer), lease: newLease)
        owner.receiveLifecycle(.mounted(oldRenderer), lease: oldLease)
        owner.endMount(oldLease)
        #expect(owner.renderer == currentRenderer)
        #expect(owner.canAcknowledge)
        #expect {
            try owner.validateRendererState(snapshot, lease: oldLease)
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        try owner.validateRendererState(snapshot, lease: newLease)
        #expect(owner.state.snapshot == snapshot)
    }

    @Test func explicitRetirementRejectsRetainedCallbacksAndALateRemountWithoutWritingAnOutcome() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        let snapshot = owner.state.snapshot
        let prepared = owner.prepared
        let originalRenderer = renderer(for: owner)
        owner.receiveLifecycle(.mounted(originalRenderer), lease: lease)
        owner.retireMount()
        owner.receiveLifecycle(.mounted(originalRenderer), lease: lease)
        #expect(owner.renderer == nil && !owner.canAcknowledge)
        #expect {
            try owner.validateRendererState(snapshot, lease: lease)
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        let lateLease = owner.beginMount()
        owner.receiveLifecycle(.mounted(renderer(for: owner)), lease: lateLease)
        #expect(owner.renderer == nil && !owner.canAcknowledge)
        #expect {
            try owner.validateRendererState(snapshot, lease: lateLease)
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        #expect(owner.state.snapshot == snapshot)
        let stillActive = try fixture.prepare()
        #expect(stillActive.revision == prepared.revision && stillActive.values == prepared.values,
                "Retiring the UI witness must not replace original confirm/cancel ownership")
    }

    @Test func invalidationBeforeMountCannotReviveARetiredRenderer() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        let retired = renderer(for: owner, generation: 2)
        owner.receiveLifecycle(.invalidated(retired), lease: lease)
        owner.receiveLifecycle(.mounted(retired), lease: lease)
        #expect(owner.renderer == nil)
        #expect(!owner.canAcknowledge)
        let current = renderer(for: owner, id: retired.rendererID, generation: 3)
        owner.receiveLifecycle(.mounted(current), lease: lease)
        owner.receiveLifecycle(.invalidated(retired), lease: lease)
        owner.receiveLifecycle(.mounted(retired), lease: lease)
        #expect(owner.renderer == current)
        let foreign = renderer(for: owner, generation: 99)
        owner.receiveLifecycle(.invalidated(foreign), lease: lease)
        owner.receiveLifecycle(.mounted(foreign), lease: lease)
        #expect(owner.renderer == current)
    }

    @Test func resumedOriginalRevisionPreservesEditsAndRejectsTheSupersededOwner() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        var values = owner.prepared.values
        values["$result"] = .string("Persisted draft שלום")
        let staged = try HanlinNativePresentationExecutor.stageRich(
            owner.prepared, values: values, store: fixture.store
        )
        #expect(staged.revision > owner.prepared.revision)
        #expect(throws: HanlinNativePresentationError.staleAction) {
            try owner.validateRendererState(owner.state.snapshot, lease: lease)
        }
        let resumed = try fixture.presentation()
        #expect(resumed.prepared.revision == staged.revision)
        #expect(resumed.state.values["$result"] == .string("Persisted draft שלום"))
        #expect(resumed.state.values["$input"] == .object(["privateInput": .string("Kept")]))
        #expect(resumed.state.values["$inputText"] == .string("Original input text"))
        #expect(owner.state.values["$result"] == nil, "A second owner does not mutate the earlier draft")
    }

    @Test func cancelledOriginalSessionCannotBeReauthorizedByMountingAgain() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        owner.receiveLifecycle(.mounted(renderer(for: owner)), lease: lease)
        let before = owner.state.snapshot
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
        owner.endMount(lease)
        let replacement = owner.beginMount()
        owner.receiveLifecycle(.mounted(renderer(for: owner)), lease: replacement)
        #expect(throws: HanlinNativePresentationError.sessionEnded) {
            try owner.validateRendererState(before, lease: replacement)
        }
        #expect(throws: HanlinNativePresentationError.sessionEnded) {
            try fixture.presentation()
        }
        #expect(owner.state.snapshot == before)
    }

    @Test func anUnmountedOwnerCannotEndInputOrReturnAnOutput() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation()
        var endedInput = false
        await #expect {
            try await owner.acknowledgedValues { endedInput = true }
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        #expect(!endedInput)
        #expect(!owner.isAcknowledging)
        let unchanged = try fixture.prepare()
        #expect(unchanged.revision == owner.prepared.revision)
        #expect(unchanged.values == owner.prepared.values)
    }

    @Test func rendererCannotSubstituteAnotherInvocationOrProfile() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        let current = owner.state.snapshot
        let foreign = MessagePresentationSnapshot(identity: .init(
            appID: current.identity.appID, conversationID: UUID(), messageID: UUID()
        ), profile: current.profile, values: ["$result": .string("Wrong invocation")])
        #expect {
            try owner.validateRendererState(foreign, lease: lease)
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        var otherProfile = current
        otherProfile.profile = try HanlinMiniAppOpenUIPresentation.resolveProfile(
            .init("hanlin.research", version: 1), appID: current.identity.appID,
            sessionID: current.identity.conversationID
        )
        #expect {
            try owner.validateRendererState(otherProfile, lease: lease)
        } throws: { error in
            guard let error = error as? HanlinNativePresentationError else { return false }
            if case .staleAction = error { return true }
            return false
        }
        #expect(owner.state.snapshot == current)
    }

    @Test(arguments: ["continue_conversation", "open_url", "tool", "mutation"])
    func originalHostActionsHaveNoImplicitShareAuthority(_ type: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        let action = PresentationAction(identity: owner.state.identity, partID: owner.part.id,
            name: "action", parameters: ["event": .object(["type": .string(type)])])
        #expect(throws: HanlinNativePresentationError.invalidAction) {
            try owner.rejectHostAction(action, lease: lease)
        }
        let unchanged = try fixture.prepare()
        #expect(unchanged.values == owner.prepared.values)
        #expect(unchanged.revision == owner.prepared.revision)
    }

    /// A real bundled OpenUIBlock and UIKit field run the original interpreter.
    /// The test delays the actual ACK's reply; it never fabricates its contents.
    /// This proves the component boundary, not system Share or Shortcuts routing.
    @Test(arguments: ACKDisposition.allCases)
    func originalCommitACKPrecedesConfirmationAndRechecksCurrentAuthority(
        _ disposition: ACKDisposition
    ) async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation()
        defer { owner.retireMount() }
        let initial = owner.prepared
        let draft = "Latest Hebrew שלום and English draft"
        try await withHost(HanlinMiniAppOpenUIContent(presentation: owner)) { controller in
            let web = try await readyWebView(in: controller.view)
            try await eventually { owner.canAcknowledge && findTextField(in: controller.view) != nil }
            let field = try #require(findTextField(in: controller.view))
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(draft)
            #expect(field.text == draft)
            _ = try await web.callAsyncJavaScript("""
                const original = window.hanlinOpenUI.commit;
                window.hanlinOpenUI.commit = async (...args) => {
                    const actual = await original(...args);
                    window.__miniAppActualACKReached = true;
                    await new Promise(resolve => { window.__miniAppReleaseACK = resolve; });
                    if (window.__miniAppRejectReply) throw new Error('Original ACK reply delivery failed');
                    return actual;
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            let save = Task { @MainActor in
                try await owner.acknowledgedValues {
                    field.unmarkText()
                    controller.view.endEditing(false)
                }
            }
            defer { save.cancel() }
            try await eventuallyJavaScript(in: web, "return window.__miniAppActualACKReached === true")
            #expect(owner.isAcknowledging)
            #expect(owner.inputScope.isCommitting)
            #expect(owner.state.values["$result"] == .string(draft))
            let beforeReply = try fixture.prepare()
            #expect(beforeReply.revision == owner.prepared.revision)
            #expect(beforeReply.values == owner.prepared.values)
            #expect(beforeReply.revision > initial.revision)
            #expect(beforeReply.values["$result"] == .string(draft),
                    "Accepted renderer input must be durable before explicit Done")
            let reopenedOwner = try fixture.presentation()
            #expect(reopenedOwner.state.values["$result"] == .string(draft))
            #expect(reopenedOwner.prepared.revision == beforeReply.revision,
                    "Recreating the original owner must not replace the accepted draft")
            #expect(reopenedOwner.state.values["$input"] == .object(["privateInput": .string("Kept")]))

            switch disposition {
            case .confirmed:
                break
            case .cancelled:
                try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
            case .superseded:
                var values = beforeReply.values
                values["$remote"] = .bool(true)
                _ = try HanlinNativePresentationExecutor.stageRich(
                    beforeReply, values: values, store: fixture.store
                )
            case .failedReply:
                _ = try await web.callAsyncJavaScript("window.__miniAppRejectReply = true; return true;",
                    arguments: [:], in: nil, contentWorld: .page)
            }
            _ = try await web.callAsyncJavaScript("window.__miniAppReleaseACK(); return true;",
                arguments: [:], in: nil, contentWorld: .page)

            switch disposition {
            case .confirmed:
                let values = try await save.value
                #expect(values["$result"] == .string(draft))
                let afterACK = try fixture.prepare()
                #expect(afterACK.values == owner.prepared.values,
                        "Input ACK leaves the draft active until the explicit original confirmation")
                let staged = try HanlinNativePresentationExecutor.stageRich(
                    owner.prepared, values: values, store: fixture.store
                )
                let result = try HanlinNativePresentationExecutor.confirm(
                    fixture.request, revision: staged.revision, store: fixture.store
                )
                #expect(result == .string(draft))
                try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
                let committedWinner = try HanlinNativePresentationExecutor.confirm(
                    fixture.request, revision: staged.revision, store: fixture.store
                )
                #expect(committedWinner == result)
            case .cancelled:
                await #expect(throws: HanlinNativePresentationError.sessionEnded) { try await save.value }
                #expect(throws: HanlinNativePresentationError.sessionEnded) { try fixture.prepare() }
            case .superseded:
                await #expect(throws: HanlinNativePresentationError.staleAction) { try await save.value }
                let current = try fixture.prepare()
                #expect(current.values["$remote"] == .bool(true))
                #expect(current.values["$result"] == .string(draft))
            case .failedReply:
                await #expect {
                    try await save.value
                } throws: { error in
                    commitDiagnostic(error).contains("Original ACK reply delivery failed")
                }
                let current = try fixture.prepare()
                #expect(current.values == owner.prepared.values)
                #expect(current.revision == owner.prepared.revision)
            }
            #expect(!owner.isAcknowledging)
            #expect(!owner.inputScope.isCommitting)
            #expect(owner.state.values["$result"] == .string(draft),
                    "A rejection preserves the original editable draft")
        }
        try await eventually { owner.renderer == nil }
    }

    @Test func rejectedCandidateConversionCannotReplaceTheAcceptedStateOrRevision() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation(), lease = owner.beginMount()
        let previous = owner.state.snapshot
        let prepared = owner.prepared
        var invalid = previous
        invalid.values["$result"] = .number(.infinity)
        #expect(throws: EncodingError.self) {
            try owner.validateRendererState(invalid, lease: lease)
        }
        #expect(owner.state.snapshot == previous)
        #expect(owner.prepared.revision == prepared.revision)
        #expect(owner.prepared.values == prepared.values)
        let persisted = try fixture.prepare()
        #expect(persisted.revision == prepared.revision)
        #expect(persisted.values == prepared.values)
    }

    @Test func schemaRejectionKeepsNativeTypingAndACorrectedDoneCommits() async throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"string","minLength":8}"#.utf8), defaultDialect: .draft2020_12)
        let fixture = try Fixture(outputSchema: schema)
        defer { fixture.remove() }
        let session = HanlinMiniAppShareSession(request: fixture.request, store: fixture.store,
            richAppID: "test.original.openui.share")
        await session.prepareRich(generation: session.generation)
        let owner = try #require(session.richPresentation)
        defer { owner.retireMount() }
        try await withHost(HanlinMiniAppOpenUIContent(presentation: owner)) { controller in
            _ = try await readyWebView(in: controller.view)
            try await eventually { owner.canAcknowledge && findTextField(in: controller.view) != nil }
            let field = try #require(findTextField(in: controller.view))
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText("bad")
            session.confirm {
                field.unmarkText()
                controller.view.endEditing(false)
            }
            try await eventually { session.errorMessage != nil && !session.isConfirming }
            #expect(session.errorMessage == HanlinNativePresentationError.outputSchemaRejected.errorDescription)
            #expect(!session.isClosing && session.canConfirm)
            #expect(field.text == "bad")
            #expect(owner.state.values["$result"] == .string("bad"))
            let rejected = try fixture.prepare()
            #expect(rejected.values["$result"] == .string("bad"))
            #expect(rejected.revision == owner.prepared.revision)
            #expect(rejected.values["$input"] == .object(["privateInput": .string("Kept")]))

            let corrected = "תוצאה תקינה / accepted"
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(corrected)
            let output = try await session.wait {
                session.confirm {
                    field.unmarkText()
                    controller.view.endEditing(false)
                }
            }
            #expect(output == .string(corrected))
            #expect(session.isClosing && !session.canConfirm)
            let reopened = HanlinScriptExtensionStore(root: fixture.root)
            #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
                revision: owner.prepared.revision, store: reopened) == output)
        }
    }


    @Test func formRulesKeepTheOriginalDraftEditableUntilValidDone() async throws {
        let program = """
        $result = ""
        field = Input("shareDraft", "Share draft", "text", {required: true, minLength: 3, maxLength: 12}, $result)
        root = Form("response", Buttons([]), [FormControl("Share draft", field)])
        """
        let fixture = try Fixture(source: program)
        defer { fixture.remove() }
        let session = HanlinMiniAppShareSession(request: fixture.request, store: fixture.store,
            richAppID: "test.original.openui.share")
        await session.prepareRich(generation: session.generation)
        let owner = try #require(session.richPresentation)
        defer { owner.retireMount() }
        try await withHost(HanlinMiniAppOpenUIContent(presentation: owner)) { controller in
            _ = try await readyWebView(in: controller.view)
            try await eventually { owner.canAcknowledge && findTextField(in: controller.view) != nil }
            let field = try #require(findTextField(in: controller.view))
            for invalid in ["", "ab", "ThirteenChars!"] {
                #expect(field.becomeFirstResponder())
                field.selectAll(nil)
                if field.hasText { field.deleteBackward() }
                if !invalid.isEmpty { field.insertText(invalid) }
                session.confirm {
                    field.unmarkText()
                    controller.view.endEditing(false)
                }
                try await eventually { session.errorMessage != nil && !session.isConfirming }
                #expect(!session.isClosing && session.canConfirm)
                #expect(field.text == invalid)
                #expect(owner.state.values["$result"] == .string(invalid))
                let retained = try fixture.prepare()
                #expect(retained.values["$result"] == .string(invalid))
                #expect(retained.revision == owner.prepared.revision)
            }
            let corrected = "שלום valid"
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(corrected)
            let output = try await session.wait {
                session.confirm {
                    field.unmarkText()
                    controller.view.endEditing(false)
                }
            }
            #expect(output == .string(corrected))
            #expect(session.isClosing && !session.canConfirm)
            let reopened = HanlinScriptExtensionStore(root: fixture.root)
            #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
                revision: owner.prepared.revision, store: reopened) == output)
        }
    }

    @Test func missingDeclaredResultAtDonePreservesTheAlreadyAcceptedOriginalDraft() async throws {
        let fixture = try Fixture(resultStateKey: "$notProduced")
        defer { fixture.remove() }
        let owner = try fixture.presentation()
        defer { owner.retireMount() }
        let draft = "Saved field without a declared result"
        try await withHost(HanlinMiniAppOpenUIContent(presentation: owner)) { controller in
            _ = try await readyWebView(in: controller.view)
            try await eventually { owner.canAcknowledge && findTextField(in: controller.view) != nil }
            let field = try #require(findTextField(in: controller.view))
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(draft)
            await #expect(throws: HanlinNativePresentationError.outputUnavailable) {
                try await owner.acknowledgedValues {
                    field.unmarkText()
                    controller.view.endEditing(false)
                }
            }
            let accepted = try fixture.prepare()
            #expect(accepted.values["$result"] == .string(draft))
            #expect(accepted.values["$notProduced"] == nil)
            #expect(owner.state.values["$result"] == .string(draft))
            let recreated = try fixture.presentation()
            #expect(recreated.state.values["$result"] == .string(draft))
            #expect(recreated.prepared.revision == accepted.revision)
            #expect(throws: HanlinNativePresentationError.outputUnavailable) {
                try HanlinNativePresentationExecutor.confirm(
                    fixture.request, revision: accepted.revision, store: fixture.store
                )
            }
        }
    }

    @Test(arguments: AdmissionRejection.allCases)
    func originalRendererRejectionKeepsPriorAcceptedStateAndPendingText(
        _ reason: AdmissionRejection
    ) async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let owner = try fixture.presentation()
        defer { owner.retireMount() }
        let acceptedText = "Accepted original draft"
        let pendingText = "Rejected newer draft טיוטה"
        try await withHost(HanlinMiniAppOpenUIContent(presentation: owner)) { controller in
            _ = try await readyWebView(in: controller.view)
            try await eventually { owner.canAcknowledge && findTextField(in: controller.view) != nil }
            let field = try #require(findTextField(in: controller.view))
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(acceptedText)
            // Use the real input transport to establish an accepted baseline.
            // This operation stages a draft and does not confirm the invocation.
            _ = try await owner.acknowledgedValues {
                field.unmarkText()
                controller.view.endEditing(false)
            }
            let previous = owner.state.snapshot
            let prepared = owner.prepared
            #expect(previous.values["$result"] == .string(acceptedText))
            #expect(try fixture.prepare().values["$result"] == .string(acceptedText))

            switch reason {
            case .cancelled:
                try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
            case .superseded:
                var values = prepared.values
                values["$remote"] = .bool(true)
                _ = try HanlinNativePresentationExecutor.stageRich(
                    prepared, values: values, store: fixture.store
                )
            case .profileChanged:
                try fixture.republish(profileVersion: prepared.descriptor.profileVersion + 1)
            }
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(pendingText)
            field.unmarkText()
            controller.view.endEditing(false)
            #expect(field.text == pendingText)
            // Deliberately enter the original scope directly: this forces a
            // real renderer state candidate through its THROWING validation
            // callback, rather than stopping at the owner's earlier Done fence.
            let expectedError: HanlinNativePresentationError
            switch reason {
            case .cancelled: expectedError = .sessionEnded
            case .superseded: expectedError = .staleAction
            case .profileChanged: expectedError = .staleProgram
            }
            let expectedReason = try #require(expectedError.errorDescription)
            await #expect {
                try await owner.inputScope.commitPendingChanges(for: [owner.part], validating: {})
            } throws: { error in
                commitDiagnostic(error).contains(expectedReason)
            }
            #expect(owner.state.snapshot == previous)
            #expect(owner.prepared.revision == prepared.revision)
            #expect(owner.prepared.values == prepared.values)
            #expect(field.text == pendingText,
                    "Rejection must not replace unacknowledged native typing with its old prefix")
            switch reason {
            case .cancelled:
                #expect(throws: HanlinNativePresentationError.sessionEnded) { try fixture.prepare() }
            case .profileChanged:
                #expect(throws: HanlinNativePresentationError.staleProgram) { try fixture.prepare() }
            case .superseded:
                let current = try fixture.prepare()
                #expect(current.values["$remote"] == .bool(true))
                #expect(current.values["$result"] == .string(acceptedText))
            }
        }
    }

    enum AdmissionRejection: String, CaseIterable, Sendable {
        case cancelled, superseded, profileChanged
    }

    enum ACKDisposition: String, CaseIterable, Sendable {
        case confirmed, cancelled, superseded, failedReply
    }

    /// The original WK bridge retains a thrown validator's localized reason in
    /// its JavaScript exception message. A timeout or readiness error must not
    /// count as the intentional validation/reply failure under test.
    private nonisolated func commitDiagnostic(_ error: any Error) -> String {
        let value = error as NSError
        return [
            value.localizedDescription,
            value.localizedFailureReason ?? "",
            value.userInfo["WKJavaScriptExceptionMessage"] as? String ?? ""
        ].joined(separator: "\n")
    }

    private func renderer(for owner: HanlinMiniAppOpenUIPresentation,
                          id: UUID = UUID(), generation: Int = 1) -> PresentationRendererGeneration {
        .init(rendererID: id, identity: owner.state.identity, partID: owner.part.id, generation: generation)
    }

    private struct Fixture {
        let root: URL
        let store: HanlinScriptExtensionStore
        let request: HanlinNativePresentationRequest
        let descriptor: HanlinRichPresentationDescriptor

        init(resultStateKey: String = "$result", outputSchema: HanlinJSONSchemaDocument? = nil, source: String? = nil) throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-openui-share-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = .init(root: root)
            let identity = HanlinScriptExtensionIdentity(
                installedPackageID: try .init(validating: "installed.openui.share"),
                packageID: try .init(validating: "package.openui.share"),
                generation: 1, entrypointID: "panel"
            )
            request = .init(identity: identity, kind: .share, actionName: "present",
                inputText: "Original input text", parameters: .object(["privateInput": .string("Kept")]),
                requiresConfirmation: true)
            let source = source ?? """
            $result = "Initial draft"
            root = Input("shareDraft", "Share draft", "text", null, $result)
            """
            let artifact = try store.storeArtifact(data: Data(source.utf8),
                installedPackageID: identity.installedPackageID, generation: identity.generation)
            descriptor = HanlinRichPresentationDescriptor(
                programRef: artifact.ref, programSHA256: artifact.sha256,
                profileID: "hanlin.standard", profileVersion: 1, resultStateKey: resultStateKey,
                outputSchema: outputSchema
            )
            try store.save(.init(schemaVersion: 2, generatedAt: .now,
                intentEntities: [.init(identity: identity, id: "present", displayName: "Original OpenUI Share",
                                       richPresentation: descriptor)]))
        }

        func prepare() throws -> HanlinPreparedRichPresentation {
            try HanlinNativePresentationExecutor.prepareRich(request, store: store)
        }

        @MainActor func presentation() throws -> HanlinMiniAppOpenUIPresentation {
            try .init(prepared: prepare(), store: store, appID: "test.original.openui.share")
        }

        func republish(profileVersion: Int) throws {
            let changed = HanlinRichPresentationDescriptor(
                programRef: descriptor.programRef, programSHA256: descriptor.programSHA256,
                profileID: descriptor.profileID, profileVersion: profileVersion,
                resultStateKey: descriptor.resultStateKey, outputSchema: descriptor.outputSchema
            )
            try store.save(.init(schemaVersion: 2, generatedAt: .now,
                intentEntities: [.init(identity: request.identity, id: "present",
                    displayName: "Original OpenUI Share", richPresentation: changed)]))
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    private func findTextField(in view: UIView) -> UITextField? {
        if let field = view as? UITextField { return field }
        for child in view.subviews { if let field = findTextField(in: child) { return field } }
        return nil
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript(in: web, "return typeof window.hanlinOpenUI?.commit === 'function'")
        return web
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(predicate(), "The original mounted OpenUI boundary did not reach the expected state")
    }

    private func eventuallyJavaScript(in web: WKWebView, _ body: String) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            ready = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original bundled interpreter did not reach the expected state")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), controller = UIHostingController(rootView: content)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        controller.view.layoutIfNeeded()
        defer {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(controller)
    }

}
#endif
