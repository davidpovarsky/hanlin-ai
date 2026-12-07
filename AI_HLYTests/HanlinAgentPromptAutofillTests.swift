import Foundation
import SwiftData
import Testing
import HanlinHostContracts
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentPromptAutofillTests {
    private func database() throws -> ModelContainer {
        let schema = Schema([ChatRecords.self, ChatMessages.self, AllModels.self, APIKeys.self, UserInfo.self])
        let container = try ModelContainer(for: schema, configurations: [
            ModelConfiguration("AgentPromptAutofill-\(UUID().uuidString)",
                isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        ])
        container.mainContext.autosaveEnabled = false
        return container
    }

    private func profile(_ name: String = "סוכן e\u{301}") -> HanlinAgentProfile {
        .init(name: name, instructions: "Original e\u{301} 👩🏽‍💻\nשורה",
              model: .init(provider: "AUTOFILL_FIXTURE", modelID: "original-model"))
    }

    private func value(_ profile: HanlinAgentProfile) -> HanlinNewAgentDrafts.Value {
        .init(profile: profile, selectedModelID: nil, hidden: true, goal: "Retain original draft")
    }

    private func existingEditor() throws -> Form {
        let container = try database()
        let context = container.mainContext
        let base = AllModels(name: "original-model", displayName: "Original model",
            position: 0, company: "AUTOFILL_FIXTURE", systemProvision: false)
        let original = profile()
        let row = try HanlinAgentEditorPersistence.makeRow(
            profile: original, base: base, position: 1, context: context)
        context.insert(base)
        context.insert(row)
        try context.save()
        return Form(container: container, profile: original, row: row)
    }

    @Test(arguments: [false, true])
    func lateAutofillCannotOverwriteAnotherPersistedOriginalDraft(sameProfileID: Bool) async throws {
        let container = try database()
        let a = value(profile("Draft A"))
        var b = value(sameProfileID ? a.profile : profile("Draft B"))
        b.profile.name = "Draft B"
        b.profile.instructions = "B stays original 👩🏽‍💻"
        let aHandle = try HanlinNewAgentDrafts.save(a, replacing: nil, in: container)
        let bHandle = try HanlinNewAgentDrafts.save(b, replacing: nil, in: container)
        let form = Form(container: container, profile: a.profile)
        try await withPaused(form) { _, response, running in
            let restored = try #require(try HanlinNewAgentDrafts.load(bHandle.id, in: container))
            form.autofill.invalidate()
            running.cancel()
            form.profile = restored.1.profile
            response.resolve(.success("Late A result"))
            await running.value
            #expect(form.profile == b.profile)
            #expect(form.appliedCount == 0 && form.errors.isEmpty)
            let saved = try HanlinNewAgentDrafts.save(value(form.profile), replacing: restored.0, in: container)
            #expect(try HanlinNewAgentDrafts.load(saved.id, in: container)?.1.profile == b.profile)
            #expect(try HanlinNewAgentDrafts.load(aHandle.id, in: container)?.1 == a)
            #expect(try ModelContext(container).fetch(FetchDescriptor<AllModels>()).isEmpty)
        }
    }

    @Test(arguments: [false, true])
    func completedUndoCannotCrossOriginalDraftSwitchOrReturn(sameProfileID: Bool) async throws {
        let container = try database()
        let a = value(profile("Draft A"))
        var b = value(sameProfileID ? a.profile : profile("Draft B"))
        b.profile.name = "Draft B"
        b.profile.instructions = "B original"
        let aHandle = try HanlinNewAgentDrafts.save(a, replacing: nil, in: container)
        let bHandle = try HanlinNewAgentDrafts.save(b, replacing: nil, in: container)
        let form = Form(container: container, profile: a.profile)
        let initial = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(initial))
        await form.run(request) { _ in "Generated A" }
        #expect(form.autofill.canUndo(for: form.snapshot))
        let restoredB = try #require(try HanlinNewAgentDrafts.load(bHandle.id, in: container))
        form.autofill.invalidate()
        form.profile = restoredB.1.profile
        let bSnapshot = try #require(form.snapshot)
        #expect(form.autofill.takeUndo(for: bSnapshot) == nil)
        let restoredA = try #require(try HanlinNewAgentDrafts.load(aHandle.id, in: container))
        form.autofill.invalidate()
        form.profile = restoredA.1.profile
        let aSnapshot = try #require(form.snapshot)
        #expect(form.autofill.takeUndo(for: aSnapshot) == nil)
        #expect(try HanlinNewAgentDrafts.load(bHandle.id, in: container)?.1 == b)
    }

    @Test(arguments: ["success", "failure"])
    func lateAutofillCannotRecreateDiscardedOriginalEditorDraft(completion: String) async throws {
        let form = try existingEditor()
        let row = try #require(form.row)
        let original = form.profile
        let initialHistory = try row.agentVersionHistory()
        form.profile.instructions = "Unsaved editor work"
        let staged = try HanlinAgentEditorPersistence.stageDraft(form.profile, row: row,
            expectedHistoryRevision: initialHistory.revision, expectedDraftRevision: nil,
            context: form.context)
        let draft = try #require(staged.draft)
        try await withPaused(form) { _, response, running in
            let discarded = try HanlinAgentEditorPersistence.discardDraft(row: row,
                expectedHistoryRevision: staged.revision, expectedDraftRevision: draft.revision,
                context: form.context)
            form.autofill.invalidate()
            running.cancel()
            let current = try #require(try row.agentProfileSnapshot())
            form.profile = current
            response.resolve(result(completion))
            await running.value
            // The original autosave caller stages only a change from this reset form.
            if form.profile != current {
                _ = try HanlinAgentEditorPersistence.stageDraft(form.profile, row: row,
                    expectedHistoryRevision: discarded.revision, expectedDraftRevision: nil,
                    context: form.context)
            }
            #expect(form.profile == original)
            #expect(form.appliedCount == 0 && form.errors.isEmpty)
            #expect(try row.agentVersionHistory().draft == nil)
            let reader = ModelContext(form.container)
            let reloaded = try #require(reader.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
            #expect(try reloaded.agentVersionHistory().draft == nil)
            #expect(try reloaded.agentProfileSnapshot() == original)
        }
    }

    @Test
    func cancelledRequestNeverStartsItsProvider() async throws {
        let form = Form(container: try database(), profile: profile())
        let snapshot = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(snapshot))
        var calls = 0
        let running = Task {
            await form.run(request) { _ in
                calls += 1
                return "Must not start"
            }
        }
        running.cancel()
        await running.value
        #expect(calls == 0)
        #expect(form.appliedCount == 0 && form.errors.isEmpty)
        #expect(!form.autofill.isRunning && !form.autofill.canUndo(for: form.snapshot))
    }

    @Test(arguments: ["success", "failure"])
    func cancelledStartedRequestDropsItsUncooperativeCompletion(completion: String) async throws {
        let form = Form(container: try database(), profile: profile())
        let original = form.profile
        try await withPaused(form) { _, response, running in
            running.cancel()
            response.resolve(result(completion))
            await running.value
            #expect(form.profile == original)
            #expect(form.appliedCount == 0 && form.errors.isEmpty)
            #expect(!form.autofill.isRunning && !form.autofill.canUndo(for: form.snapshot))
        }
    }

    @Test(arguments: ["success", "failure"], [false, true])
    func olderRequestCannotClearItsSuccessorOrItsUndo(completion: String, finishOldLast: Bool) async throws {
        let form = Form(container: try database(), profile: profile())
        try await withPaused(form) { _, oldResponse, oldRunning in
            form.autofill.invalidate()
            oldRunning.cancel()
            form.profile.instructions = "New original e\u{301}"
            let newOriginal = form.profile.instructions
            try await withPaused(form) { currentRequest, newResponse, newRunning in
                if !finishOldLast {
                    oldResponse.resolve(result(completion))
                    await oldRunning.value
                    #expect(form.autofill.request?.id == currentRequest.id)
                    #expect(form.autofill.isRunning)
                }
                newResponse.resolve(.success("New generated 👩🏽‍💻"))
                await newRunning.value
                if finishOldLast {
                    oldResponse.resolve(result(completion))
                    await oldRunning.value
                }
                #expect(form.profile.instructions == "New generated 👩🏽‍💻")
                #expect(form.appliedCount == 1 && form.errors.isEmpty)
                let snapshot = try #require(form.snapshot)
                let undo = try #require(form.autofill.takeUndo(for: snapshot))
                #expect(Array(undo.utf8) == Array(newOriginal.utf8))
                #expect(form.autofill.takeUndo(for: snapshot) == nil)
            }
        }
    }

    @Test(arguments: ["name", "instructions", "canonicalUnicode", "profile", "context", "row"])
    func changedCurrentIdentityOrInputRejectsLateOutput(change: String) async throws {
        let form = try existingEditor()
        try await withPaused(form) { _, response, running in
            switch change {
            case "name": form.profile.name = "Another name"
            case "instructions": form.profile.instructions = "Manual replacement"
            case "canonicalUnicode":
                form.profile.instructions = form.profile.instructions
                    .replacingOccurrences(of: "e\u{301}", with: "\u{e9}")
            case "profile": form.profile = form.profile.duplicated(name: form.profile.name)
            case "context":
                let reader = ModelContext(form.container)
                reader.autosaveEnabled = false
                let id = form.row?.id
                let reloaded = try #require(reader.fetch(FetchDescriptor<AllModels>()).first { $0.id == id })
                form.context = reader
                form.row = reloaded
            case "row":
                let reader = ModelContext(form.container)
                let id = form.row?.id
                let reloaded = try #require(reader.fetch(FetchDescriptor<AllModels>()).first { $0.id == id })
                #expect(reloaded !== form.row)
                // The caller refuses a row borrowed from another ModelContext.
                form.row = reloaded
            default: Issue.record("Unexpected case")
            }
            let changed = form.profile
            response.resolve(.success("Late overwrite"))
            await running.value
            #expect(Array(form.profile.instructions.utf8) == Array(changed.instructions.utf8))
            #expect(form.profile.id == changed.id && form.profile.name == changed.name)
            #expect(form.appliedCount == 0 && form.errors.isEmpty)
            #expect(!form.autofill.canUndo(for: form.snapshot))
        }
    }

    @Test
    func currentAutofillAndOneUseUndoKeepOriginalUnicodeBytes() async throws {
        let form = Form(container: try database(), profile: profile())
        let original = form.profile
        let snapshot = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(snapshot))
        var submittedName: String?
        let generated = "תוצאה e\u{301} 👩🏽‍💻\r\nSecond line"
        await form.run(request) { name in
            submittedName = name
            return generated
        }
        let name = try #require(submittedName)
        #expect(Array(name.utf8) == Array(original.name.utf8))
        #expect(Array(form.profile.instructions.utf8) == Array(generated.utf8))
        #expect(form.appliedCount == 1 && form.errors.isEmpty)
        let current = try #require(form.snapshot)
        let undo = try #require(form.autofill.takeUndo(for: current))
        #expect(Array(undo.utf8) == Array(original.instructions.utf8))
        form.profile.instructions = undo
        #expect(!form.autofill.canUndo(for: form.snapshot))
        #expect(form.autofill.takeUndo(for: current) == nil)
    }

    @Test(arguments: ["name", "instructions", "canonicalUnicode"])
    func manualEditCannotBorrowACompletedAutofillUndo(change: String) async throws {
        let form = Form(container: try database(), profile: profile())
        let initial = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(initial))
        await form.run(request) { _ in "Generated e\u{301}" }
        switch change {
        case "name": form.profile.name = "Manual name"
        case "instructions": form.profile.instructions = "Manual instructions"
        case "canonicalUnicode": form.profile.instructions = "Generated \u{e9}"
        default: Issue.record("Unexpected case")
        }
        let current = try #require(form.snapshot)
        #expect(!form.autofill.canUndo(for: current))
        #expect(form.autofill.takeUndo(for: current) == nil)
        let replacement = try #require(form.autofill.begin(current))
        #expect(Array(replacement.snapshot.instructions.utf8) == Array(current.instructions.utf8))
        form.autofill.invalidate()
    }

    @Test
    func currentProviderErrorKeepsItsOriginalErrorAndInput() async throws {
        let form = Form(container: try database(), profile: profile())
        let original = form.profile
        let snapshot = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(snapshot))
        let failure = NSError(domain: "AutofillFixture", code: 73,
            userInfo: [NSLocalizedDescriptionKey: "Original failure"])
        await form.run(request) { _ in throw failure }
        let reported = try #require(form.errors.first)
        #expect(form.errors.count == 1 && reported.domain == failure.domain && reported.code == failure.code)
        #expect(reported.localizedDescription == failure.localizedDescription)
        #expect(form.profile == original && form.appliedCount == 0)
        #expect(!form.autofill.isRunning && !form.autofill.canUndo(for: form.snapshot))
    }

    private func result(_ completion: String) -> Result<String, Error> {
        completion == "success" ? .success("Late generated result")
            : .failure(NSError(domain: "LateAutofillFixture", code: 9))
    }

    private func withPaused(
        _ form: Form,
        _ body: @MainActor (HanlinAgentPromptAutofill.Request, PendingResponse, Task<Void, Never>) async throws -> Void
    ) async throws {
        let snapshot = try #require(form.snapshot)
        let request = try #require(form.autofill.begin(snapshot))
        let response = PendingResponse()
        let running = Task { await form.run(request) { try await response.fetch($0) } }
        do {
            try await response.waitUntilStarted()
            try await body(request, response, running)
        } catch {
            running.cancel()
            response.resolve(.failure(CancellationError()))
            await running.value
            throw error
        }
        running.cancel()
        response.resolve(.failure(CancellationError()))
        await running.value
    }

    @MainActor private final class Form {
        let container: ModelContainer
        var context: ModelContext
        var row: AllModels?
        var profile: HanlinAgentProfile
        let autofill = HanlinAgentPromptAutofill()
        var appliedCount = 0
        var errors: [NSError] = []

        init(container: ModelContainer, profile: HanlinAgentProfile, row: AllModels? = nil) {
            self.container = container
            context = container.mainContext
            self.profile = profile
            self.row = row
        }

        var snapshot: HanlinAgentPromptAutofill.Snapshot? {
            if let row, row.isDeleted || row.modelContext !== context { return nil }
            return .init(context: ObjectIdentifier(context), row: row.map(ObjectIdentifier.init),
                profileID: profile.id, name: profile.name, instructions: profile.instructions)
        }

        func run(_ request: HanlinAgentPromptAutofill.Request,
                 operation: @MainActor (String) async throws -> String) async {
            await autofill.run(request, current: { self.snapshot }, operation: operation,
                apply: { self.profile.instructions = $0; self.appliedCount += 1 },
                reportError: { self.errors.append($0 as NSError) })
        }
    }

    @MainActor private final class PendingResponse {
        private var continuation: CheckedContinuation<String, Error>?
        private(set) var inputName: String?

        func fetch(_ name: String) async throws -> String {
            inputName = name
            // Intentionally ignores task cancellation to model a delayed provider.
            return try await withCheckedThrowingContinuation { continuation = $0 }
        }

        func waitUntilStarted() async throws {
            for _ in 0..<200 {
                if continuation != nil { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            throw NSError(domain: "AutofillFixture", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Provider did not start"])
        }

        func resolve(_ result: Result<String, Error>) {
            guard let pending = continuation else { return }
            continuation = nil
            pending.resume(with: result)
        }
    }
}
