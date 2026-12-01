import HanlinHostContracts
import SwiftData
import SwiftUI

struct HanlinAgentCreationSection: View {
    let model: AllModels?
    let useDraft: (HanlinAgentCreationResult) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var goal = ""
    @State private var request: UUID?
    @State private var result: HanlinAgentCreationResult?
    @State private var errorMessage: String?

    var body: some View {
        Section(HanlinAgentEditorText.string("Create with AI")) {
            TextField(HanlinAgentEditorText.string("What should this agent do?"), text: $goal, axis: .vertical)
                .lineLimit(2...6)
                .disabled(request != nil)
            if request != nil {
                HStack {
                    ProgressView()
                    Button(HanlinAgentEditorText.string("Cancel generation"), role: .cancel) { request = nil }
                }
            } else {
                Button(HanlinAgentEditorText.string("Generate draft")) { request = UUID() }
                    .disabled(model == nil || goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
            if let result {
                LabeledContent(result.proposal.profile.name, value: result.proposal.profile.model.modelID)
                if !result.proposal.explanation.isEmpty { Text(result.proposal.explanation) }
                if !result.report.findings.isEmpty {
                    DisclosureGroup(HanlinAgentEditorText.string("Configuration and availability")) {
                        ForEach(Array(result.report.findings.enumerated()), id: \.offset) { _, finding in
                            LabeledContent(finding.reference) { Text(finding.explanation) }
                        }
                    }
                }
                if !result.proposal.missingComponents.isEmpty {
                    DisclosureGroup(HanlinAgentEditorText.string("Suggested missing components")) {
                        ForEach(Array(result.proposal.missingComponents.enumerated()), id: \.offset) { _, item in
                            LabeledContent(item.title) { Text(item.explanation) }
                        }
                    }
                }
                Button(HanlinAgentEditorText.string("Use this draft")) {
                    useDraft(result)
                    self.result = nil
                }
            }
        }
        .task(id: request) {
            guard let active = request else { return }
            errorMessage = nil
            result = nil
            defer { if active == request { request = nil } }
            do {
                guard let model, let context = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                    throw HanlinAgentProfileError.invalid(HanlinAgentEditorText.string("Agent creation is unavailable in this workspace."))
                }
                try Task.checkCancellation()
                let conversation = try context.createConversation(title: HanlinAgentEditorText.string("Create with AI"), modelID: model.id)
                let draft = try await context.generateAgentProfile(goal: goal, usingModel: model.id, inConversation: conversation)
                try Task.checkCancellation()
                if request == active { result = draft }
            } catch {
                if !Task.isCancelled && active == request { errorMessage = error.localizedDescription }
            }
        }
    }
}
