import SwiftUI
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts
import HanlinChatUI

/// The original team invocation exposes only these two expression roots.
/// Dependency results are delivered by the existing delegation coordinator.
private enum HanlinTeamExpressionReferences {
    static var all: [HanlinWorkflowExpressionReference] {
        [
            .init(title: HanlinTeamText.value("inputs"), pointer: "/inputs"),
            .init(title: HanlinTeamText.value("goal"), pointer: "/goal")
        ]
    }
}

@MainActor
struct HanlinTeamMembersEditor: View {
    @Binding var definition: HanlinAgentTeamDefinition
    @Binding var owner: HanlinAgentProfile
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let models: [AllModels]
    let validity: (String, Bool) -> Void
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }

    var body: some View {
        List {
            Section {
                ForEach($definition.members) { $member in
                    NavigationLink {
                        HanlinTeamMemberEditor(definition: $definition, member: $member, peers: definition.members,
                            owner: $owner, capabilities: capabilities, models: models, validity: validity)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(member.title)
                                Text(HanlinTeamMemberKind(member).title).font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: HanlinTeamMemberKind(member).symbol) }
                    }
                    .accessibilityIdentifier("hanlin-team-member-" + member.id.uuidString)
                }
                .onMove { definition.members.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { indices in
                    let ids = Set(indices.map { definition.members[$0].id })
                    for id in ids { validity("member/" + id.uuidString + "/", true) }
                    definition = HanlinTeamEditing.removingMembers(ids, from: definition)
                }
                Menu {
                    ForEach(HanlinTeamMemberKind.allCases, id: \.self) { kind in
                        Button { definition.members.append(HanlinTeamEditing.member(kind, owner: owner)) }
                            label: { Label(kind.title, systemImage: kind.symbol) }
                    }
                } label: { Label(text("addMember"), systemImage: "plus.circle") }
            } footer: { Text(text("memberOrderFooter")) }
        }
        .navigationTitle(text("members"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }
}

@MainActor
private struct HanlinTeamMemberEditor: View {
    @Binding var definition: HanlinAgentTeamDefinition
    @Binding var member: HanlinAgentTeamMember
    let peers: [HanlinAgentTeamMember]
    @Binding var owner: HanlinAgentProfile
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let models: [AllModels]
    let validity: (String, Bool) -> Void
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private var key: String { "member/" + member.id.uuidString + "/" }
    private var availableAgents: [AllModels] {
        models.filter { $0.identity == "agent" && $0.id != owner.id && !$0.isHidden }
            .sorted { $0.presentationName.localizedStandardCompare($1.presentationName) == .orderedAscending }
    }

    var body: some View {
        let schemaMemberID = member.id
        let schemaRowIndex = HanlinTeamSchemaEditing.memberIndex(schemaMemberID, in: definition)
        Form {
            Section {
                TextField(text("memberTitle"), text: $member.title)
                HanlinAgentLineListField(title: text("roles"), values: $member.roles)
                Picker(text("memberKind"), selection: Binding(get: { HanlinTeamMemberKind(member) }, set: changeKind)) {
                    ForEach(HanlinTeamMemberKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            selectionSection
            Section {
                HanlinWorkflowVisualValueField(title: text("taskExpression"), key: key + "task",
                    value: $member.task, references: HanlinTeamExpressionReferences.all, validity: validity)
            } header: { Text(text("task")) }
            footer: { Text(text("taskFooter")) }
            Section {
                ForEach(peers.filter { $0.id != member.id }) { peer in
                    Toggle(peer.title, isOn: Binding(get: { member.dependencies.contains(peer.id) }, set: { selected in
                        member.dependencies.removeAll { $0 == peer.id }
                        if selected { member.dependencies.append(peer.id) }
                    }))
                }
            } header: { Text(text("dependencies")) }
            footer: { Text(text("dependenciesFooter")) }
            Section {
                HanlinAgentSchemaField(text("outputSchema"), key: key + "output",
                    value: outputSchemaBinding(schemaMemberID, rowIndex: schemaRowIndex),
                    context: { outputSchemaContext(schemaMemberID, rowIndex: schemaRowIndex) ?? [] },
                    isAvailable: { outputSchemaContext(schemaMemberID, rowIndex: schemaRowIndex) != nil },
                    validate: { schema in
                        _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                    }, validity: validity)
            } footer: { Text(text("outputSchemaFooter")) }
        }
        .navigationTitle(member.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func schemaMemberIndex(_ id: UUID, rowIndex: Int?) -> Int? {
        // First prove the original row still occupies its captured position;
        // do not read an old positional Binding after removal or reordering.
        // The actual write still resolves the unique current member UUID.
        guard let rowIndex,
              let index = HanlinTeamSchemaEditing.memberIndex(id, in: definition),
              index == rowIndex, member.id == id else { return nil }
        return index
    }

    private func outputSchemaContext(_ id: UUID, rowIndex: Int?) -> [String]? {
        guard schemaMemberIndex(id, rowIndex: rowIndex) != nil else { return nil }
        return try? HanlinTeamSchemaEditing.outputContext(owner: owner, definition: definition,
            memberID: id, boundMemberID: member.id)
    }

    private func outputSchemaBinding(_ id: UUID, rowIndex: Int?) -> Binding<HanlinJSONValue?> {
        Binding(get: {
            guard let index = schemaMemberIndex(id, rowIndex: rowIndex) else { return nil }
            return definition.members[index].outputSchema
        }, set: { value in
            guard let index = schemaMemberIndex(id, rowIndex: rowIndex) else { return }
            definition.members[index].outputSchema = value
        })
    }

    @ViewBuilder private var selectionSection: some View {
        if HanlinTeamMemberKind(member) == .saved {
            Section {
                Picker(text("savedAgent"), selection: Binding(get: { member.agent?.agentID }, set: { id in
                    member.agent = id.map { .init(agentID: $0) }
                })) {
                    Text(text("chooseAgent")).tag(nil as UUID?)
                    ForEach(availableAgents) { Text($0.presentationName).tag(Optional($0.id)) }
                    if let id = member.agent?.agentID, !availableAgents.contains(where: { $0.id == id }) {
                        Text(text("unavailable") + " · " + id.uuidString).tag(Optional(id))
                    }
                }
                if let reference = Binding($member.agent) {
                    HanlinTeamAgentReferenceFields(reference: reference, models: models)
                }
            }
        }
        if let dynamic = Binding($member.dynamicProfile) {
            Section {
                TextField(text("agentName"), text: dynamic.name)
                TextField(text("instructions"), text: dynamic.instructions, axis: .vertical)
                Picker(text("model"), selection: Binding(get: {
                    models.first { $0.identity == "model" && $0.name == dynamic.wrappedValue.model.modelID
                        && $0.company == dynamic.wrappedValue.model.provider }?.id
                }, set: { id in
                    guard let row = models.first(where: { $0.id == id && $0.identity == "model" }) else { return }
                    dynamic.wrappedValue.model = .init(provider: row.company ?? "", modelID: row.name ?? "")
                })) {
                    Text(dynamic.wrappedValue.model.modelID).tag(nil as UUID?)
                    ForEach(models.filter { $0.identity == "model" && $0.supportsTextGen && !$0.isHidden }) {
                        Text($0.presentationName).tag(Optional($0.id))
                    }
                }
                NavigationLink(text("agentConfiguration")) { HanlinAgentConfigurationView(profile: dynamic) }
            } footer: { Text(text("dynamicTemplateFooter")) }
        }
        if let routing = Binding($member.routing) {
            Section {
                NavigationLink(text("routing")) {
                    HanlinTeamRoutingEditor(routing: routing, ownerID: owner.id, models: models,
                        capabilities: capabilities, prefix: key + "routing/", validity: validity)
                }
                LabeledContent(text("routingMode"), value: text("routingMode." + routing.wrappedValue.mode.rawValue))
                LabeledContent(text("candidates"), value: routing.wrappedValue.candidates.count.formatted())
            }
        }
    }

    private func changeKind(_ kind: HanlinTeamMemberKind) {
        guard kind != HanlinTeamMemberKind(member) else { return }
        let replacement = HanlinTeamEditing.member(kind, owner: owner)
        member.agent = replacement.agent; member.dynamicProfile = replacement.dynamicProfile; member.routing = replacement.routing
        validity(key + "routing/", true)
    }
}

@MainActor
private struct HanlinTeamAgentReferenceFields: View {
    @Binding var reference: HanlinAgentChildReference
    let models: [AllModels]
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private var saved: HanlinAgentProfile? {
        guard let row = models.first(where: { $0.identity == "agent" && $0.id == reference.agentID && !$0.isHidden }) else { return nil }
        return try? row.agentProfileSnapshot()
    }
    var body: some View {
        TextField(text("role"), text: $reference.role)
        TextField(text("additionalInstructions"), text: $reference.instructions, axis: .vertical)
        Toggle(text("pinCurrentRevision"), isOn: Binding(get: { reference.revision != nil }, set: {
            reference.revision = $0 ? saved?.revision : nil
        })).disabled(saved == nil && reference.revision == nil)
        if let revision = reference.revision {
            LabeledContent(text("revision"), value: revision.formatted())
            if saved?.revision != revision {
                Label(text("pinnedRevisionUnavailable"), systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                if let saved {
                    Button(text("useCurrentRevision") + " " + saved.revision.formatted()) { reference.revision = saved.revision }
                }
            }
        }
    }
}

@MainActor
private struct HanlinTeamRoutingEditor: View {
    @Binding var routing: HanlinAgentRoutingConfiguration
    let ownerID: UUID
    let models: [AllModels]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let prefix: String
    let validity: (String, Bool) -> Void
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private func name(_ id: UUID) -> String { models.first { $0.id == id }?.presentationName ?? id.uuidString }

    var body: some View {
        Form {
            Section {
                Picker(text("routingMode"), selection: $routing.mode) {
                    ForEach(HanlinAgentRoutingConfiguration.Mode.allCases, id: \.self) {
                        Text(text("routingMode." + $0.rawValue)).tag($0)
                    }
                }
            } footer: { Text(text("routingModeFooter")) }
            candidateSection
            ruleSection
            Section {
                Picker(text("fallbackAgent"), selection: $routing.fallbackAgentID) {
                    Text(text("none")).tag(nil as UUID?)
                    ForEach(routing.candidates) { Text(name($0.agentID)).tag(Optional($0.agentID)) }
                }
            } footer: { Text(text("fallbackFooter")) }
            Section {
                ForEach(HanlinAgentModelFeature.allCases, id: \.self) { feature in
                    Toggle(text("feature." + feature.rawValue), isOn: Binding(
                        get: { routing.requiredModelFeatures.contains(feature) }, set: { selected in
                            routing.requiredModelFeatures.removeAll { $0 == feature }
                            if selected { routing.requiredModelFeatures.append(feature) }
                        }))
                }
            } header: { Text(text("modelFeatures")) }
            Section {
                ForEach(routing.requiredCapabilities, id: \.selectionKey) { attachment in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(attachment.title)
                        if let action = attachment.actionID { Text(action).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                .onDelete { routing.requiredCapabilities.remove(atOffsets: $0) }
                NavigationLink(text("addCapability")) {
                    ScrollView {
                        HanlinCapabilityPicker(capabilities: capabilities, attachments: routing.requiredCapabilities) { descriptor, action in
                            let attachment = descriptor.makeAttachment(actionID: action)
                            guard !routing.requiredCapabilities.contains(where: { $0.selectionKey == attachment.selectionKey }) else { return }
                            routing.requiredCapabilities.append(attachment)
                        }.padding()
                    }.navigationTitle(text("requiredCapabilities"))
                }
            } header: { Text(text("requiredCapabilities")) }
            footer: { Text(text("matchingFooter")) }
        }
        .navigationTitle(text("routing"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private var candidateSection: some View {
        Section {
            ForEach($routing.candidates) { $candidate in
                DisclosureGroup(name(candidate.agentID)) {
                    HanlinTeamAgentReferenceFields(reference: $candidate, models: models)
                }
            }
            .onMove { routing.candidates.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { indices in
                let ids = Set(indices.map { routing.candidates[$0].agentID })
                for rule in routing.rules where ids.contains(rule.agentID) { validity(prefix + rule.id.uuidString + "/", true) }
                routing = HanlinTeamEditing.removingCandidates(ids, from: routing)
            }
            Menu {
                ForEach(models.filter { row in row.identity == "agent" && row.id != ownerID && !row.isHidden
                    && !routing.candidates.contains(where: { $0.agentID == row.id }) }) { row in
                    Button(row.presentationName) { routing.candidates.append(.init(agentID: row.id)) }
                }
            } label: { Label(text("addCandidate"), systemImage: "person.badge.plus") }
        } header: { Text(text("candidates")) }
    }

    private var ruleSection: some View {
        Section {
            ForEach($routing.rules) { $rule in
                DisclosureGroup(rule.title.isEmpty ? text("rule") : rule.title) {
                    TextField(text("ruleTitle"), text: $rule.title)
                    HanlinWorkflowVisualConditionField(title: text("condition"), key: prefix + rule.id.uuidString + "/condition",
                        condition: $rule.condition, references: HanlinTeamExpressionReferences.all, validity: validity)
                    Picker(text("selectedAgent"), selection: $rule.agentID) {
                        ForEach(routing.candidates) { Text(name($0.agentID)).tag($0.agentID) }
                    }
                }
            }
            .onMove { routing.rules.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { indices in
                for index in indices { validity(prefix + routing.rules[index].id.uuidString + "/", true) }
                routing.rules.remove(atOffsets: indices)
            }
            Button {
                guard let candidate = routing.candidates.first else { return }
                routing.rules.append(.init(condition: .exists("/inputs/value"), agentID: candidate.agentID))
            } label: { Label(text("addRule"), systemImage: "plus.circle") }
            .disabled(routing.candidates.isEmpty)
        } header: { Text(text("rules")) }
        footer: { Text(text("rulesFooter")) }
    }
}
