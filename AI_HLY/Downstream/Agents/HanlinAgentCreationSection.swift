import HanlinHostContracts
import SwiftData
import SwiftUI

struct HanlinAgentCreationSection: View {
    let model: AllModels?
    let profile: HanlinAgentProfile
    let authoringConversation: () throws -> UUID
    @Binding var goal: String
    @Binding var result: HanlinAgentCreationResult?
    let useDraft: (HanlinAgentCreationResult) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var request: UUID?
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
                let summary = try? HanlinAgentCreationReviewProjection(review: result).summary
                if let summary {
                    LabeledContent {
                        Text(verbatim: summary.modelID)
                    } label: {
                        Text(verbatim: summary.name)
                    }
                    if !summary.explanation.isEmpty { Text(verbatim: summary.explanation) }
                } else {
                    Text(HanlinAgentCreationReviewText.string("Review unavailable"))
                        .foregroundStyle(.secondary)
                }
                NavigationLink {
                    HanlinAgentCreationReviewView(review: result)
                } label: {
                    Label(HanlinAgentCreationReviewText.string("Review generated agent"),
                          systemImage: "doc.text.magnifyingglass")
                }
                .accessibilityIdentifier("hanlin-agent-creation-review-open")
                if let summary {
                    if !summary.findings.isEmpty {
                        DisclosureGroup(HanlinAgentEditorText.string("Configuration and availability")) {
                            ForEach(Array(summary.findings.enumerated()), id: \.offset) { _, finding in
                                LabeledContent {
                                    Text(verbatim: finding.explanation)
                                } label: {
                                    Text(verbatim: finding.title)
                                }
                            }
                        }
                    }
                    if !summary.missingComponents.isEmpty {
                        DisclosureGroup(HanlinAgentEditorText.string("Suggested missing components")) {
                            ForEach(Array(summary.missingComponents.enumerated()), id: \.offset) { _, item in
                                LabeledContent {
                                    Text(verbatim: item.explanation)
                                } label: {
                                    Text(verbatim: item.title)
                                }
                            }
                        }
                    }
                }
                Button(HanlinAgentEditorText.string("Use this draft")) {
                    useDraft(result)
                    self.result = nil
                }
                .disabled(request != nil)
            }
        }
        .task(id: request) {
            guard let active = request else { return }
            errorMessage = nil
            defer { if active == request { request = nil } }
            do {
                guard let model, let context = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                    throw HanlinAgentProfileError.invalid(HanlinAgentEditorText.string("Agent creation is unavailable in this workspace."))
                }
                try Task.checkCancellation()
                let conversation = try authoringConversation()
                let draft = try await context.generateAgentProfile(goal: goal, usingModel: model.id, inConversation: conversation, newProfileTemplate: profile)
                try Task.checkCancellation()
                if request == active {
                    guard try authoringConversation() == conversation else { throw HanlinAgentProfileError.revisionConflict }
                    result = draft
                }
            } catch {
                if !Task.isCancelled && active == request { errorMessage = error.localizedDescription }
            }
        }
    }
}
