import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinLocalization

enum HanlinTriggerDeliveryText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "TriggerDeliveries", bundle: HanlinLocalization.bundle)
    }
    static func effect(_ value: HanlinHostEffectState) -> String { Self.value("trigger.delivery.effect." + value.rawValue) }
}

@MainActor
struct HanlinAgentTriggerDeliveriesView: View {
    let profileID: UUID
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var rows: [AllModels]
    @State private var center: HanlinTriggerDeliveryCenter?
    @State private var initializationError: String?

    init(profileID: UUID) {
        self.profileID = profileID
        let id = profileID
        _rows = Query(filter: #Predicate<AllModels> { $0.id == id })
    }

    var body: some View {
        Group {
            if let center { HanlinTriggerDeliveriesContent(center: center) }
            else if let initializationError {
                ContentUnavailableView(HanlinTriggerDeliveryText.value("trigger.delivery.unavailable"),
                    systemImage: "bolt.badge.clock", description: Text(initializationError))
            } else { ProgressView() }
        }
        .navigationTitle(HanlinTriggerDeliveryText.value("trigger.delivery.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard center == nil else { return }
            do {
                guard let application = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                    throw HanlinHostError.staleContext
                }
                let value = try HanlinTriggerDeliveryCenter(profileID: profileID, application: application)
                center = value
                value.refresh()
            } catch { initializationError = error.localizedDescription }
        }
        .onChange(of: rows.first?.agentTriggerQueueJSON) { _, _ in center?.refresh() }
        .onChange(of: rows.first?.agentProfileJSON) { _, _ in center?.refresh() }
        .onChange(of: scenePhase) { _, value in if value == .active { center?.refresh() } }
    }
}

@MainActor
private struct HanlinTriggerDeliveriesContent: View {
    let center: HanlinTriggerDeliveryCenter
    @State private var testingEvent = false
    private func text(_ key: String) -> String { HanlinTriggerDeliveryText.value(key) }

    var body: some View {
        HanlinHostList {
            if let profile = center.profile {
                Section {
                    Text(profile.name).font(.headline)
                    LabeledContent(text("trigger.delivery.savedRevision"), value: profile.revision.formatted())
                    Button { testingEvent = true } label: {
                        Label(text("trigger.delivery.testEvent"), systemImage: "testtube.2")
                    }
                    if let count = center.lastTestDeliveryCount, let eventID = center.lastTestEventID {
                        LabeledContent(text("trigger.delivery.testMatches"), value: count.formatted())
                        Text(eventID).font(.caption).textSelection(.enabled)
                    }
                } footer: { Text(text("trigger.delivery.savedFooter")).hanlinHostSecondaryText() }
            }
            Section {
                if center.deliveries.isEmpty {
                    ContentUnavailableView(text("trigger.delivery.empty"), systemImage: "tray",
                        description: Text(text("trigger.delivery.emptyDetail")))
                }
                ForEach(center.deliveries) { delivery in
                    NavigationLink {
                        HanlinTriggerDeliveryDetailView(center: center, deliveryID: delivery.id)
                    } label: {
                        HanlinTriggerDeliverySummary(delivery: delivery, live: center.isLive(delivery))
                    }
                    .accessibilityIdentifier("hanlin-trigger-delivery-" + delivery.id.uuidString)
                }
            } header: { Text(text("trigger.delivery.history")).hanlinHostSecondaryText() }
            if !center.rejections.isEmpty {
                Section(header: Text(text("trigger.delivery.rejections")).hanlinHostSecondaryText()) {
                    ForEach(center.rejections) { rejection in
                        DisclosureGroup {
                            Text(rejection.message).textSelection(.enabled)
                            LabeledContent(text("trigger.delivery.eventID"), value: rejection.eventID)
                            LabeledContent(text("trigger.delivery.triggerID"), value: rejection.triggerID.uuidString)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(rejection.message).lineLimit(2)
                                Text(rejection.occurredAt, format: .dateTime).font(.caption).hanlinSecondaryForeground()
                            }
                        }
                    }
                }
            }
            if let error = center.hostError {
                Section(header: Text(text("trigger.delivery.hostStatus")).hanlinHostSecondaryText()) { Text(error).textSelection(.enabled) }
            }
        }
        .refreshable { center.refresh() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { center.refresh() } label: { Label(text("trigger.delivery.refresh"), systemImage: "arrow.clockwise") }
            }
        }
        .sheet(isPresented: $testingEvent) {
            NavigationStack { HanlinTriggerTestEventView(center: center) }
        }
        .alert(text("trigger.delivery.requestFailed"), isPresented: Binding(
            get: { center.error != nil }, set: { if !$0 { center.error = nil } })) {
                Button(text("trigger.delivery.ok"), role: .cancel) {}
            } message: { Text(center.error ?? "") }
    }
}

private struct HanlinTriggerDeliverySummary: View {
    let delivery: HanlinAgentTriggerDelivery
    let live: Bool
    private func text(_ key: String) -> String { HanlinTriggerDeliveryText.value(key) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(delivery.trigger.title).font(.headline)
            HStack {
                if live { ProgressView().controlSize(.small) }
                Text(HanlinTriggerText.state(delivery.state))
                Text("·")
                Text(text(live ? "trigger.delivery.live" : "trigger.delivery.stored"))
                if delivery.event.isTest { Text("·"); Text(text("trigger.delivery.test")) }
            }.font(.caption).hanlinSecondaryForeground()
            Text(HanlinTriggerText.event(delivery.event.kind) + " · " + delivery.profile.name)
                .font(.caption).hanlinSecondaryForeground()
            Text(delivery.updatedAt, style: .relative).font(.caption).hanlinSecondaryForeground()
        }
    }
}

@MainActor
private struct HanlinTriggerDeliveryDetailView: View {
    let center: HanlinTriggerDeliveryCenter
    let deliveryID: UUID
    @State private var document: ApplePlaygroundDocument?
    @State private var exporting = false
    private func text(_ key: String) -> String { HanlinTriggerDeliveryText.value(key) }

    var body: some View {
        Group {
            if let delivery = center.delivery(deliveryID) { detail(delivery) }
            else {
                ContentUnavailableView(text("trigger.delivery.unavailable"), systemImage: "doc.questionmark")
            }
        }
        .navigationTitle(text("trigger.delivery.detail"))
        .navigationBarTitleDisplayMode(.inline)
        .task { center.observe(deliveryID) }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
            defaultFilename: "trigger-delivery-" + deliveryID.uuidString + ".json") { result in
                if case .failure(let failure) = result { center.error = failure.localizedDescription }
            }
    }

    private func detail(_ delivery: HanlinAgentTriggerDelivery) -> some View {
        let live = center.isLive(delivery)
        return HanlinHostList {
            Section {
                HanlinTriggerDeliverySummary(delivery: delivery, live: live)
                LabeledContent(text("trigger.delivery.triggerRevision"), value: delivery.trigger.revision.formatted())
                LabeledContent(text("trigger.delivery.targetRevision"), value: delivery.profile.revision.formatted())
                LabeledContent(text("trigger.delivery.effects"), value: HanlinTriggerDeliveryText.effect(delivery.effectState))
                LabeledContent(text("trigger.delivery.attempts"), value: delivery.attempts.formatted())
                LabeledContent(text("trigger.delivery.notBefore")) { Text(delivery.notBefore, format: .dateTime) }
                if let error = delivery.error { Text(error).hanlinSecondaryForeground().textSelection(.enabled) }
                if delivery.effectState == .uncertain || delivery.state == .needsReconciliation {
                    Label(text("trigger.delivery.reconcileRequired"), systemImage: "exclamationmark.triangle")
                }
            }
            Section {
                if HanlinTriggerDeliveryPresentation.canRun(delivery) {
                    Button {
                        Task { @MainActor in await center.run(delivery) }
                    } label: { Label(text("trigger.delivery.run"), systemImage: "play.fill") }
                    .disabled(center.runRequests.contains(delivery.id))
                    .accessibilityIdentifier("hanlin-trigger-run-" + delivery.id.uuidString)
                }
                if HanlinTriggerDeliveryPresentation.canCancel(delivery, live: live) {
                    Button(role: .destructive) {
                        Task { @MainActor in await center.cancel(delivery) }
                    } label: { Label(text("trigger.delivery.cancel"), systemImage: "stop.circle") }
                    .disabled(center.cancelRequests.contains(delivery.id))
                }
                if center.runRequests.contains(delivery.id) || center.cancelRequests.contains(delivery.id) {
                    ProgressView(text("trigger.delivery.requestActive"))
                }
                if let conversationID = delivery.conversationID {
                    NavigationLink(text("trigger.delivery.openConversation")) {
                        HanlinConversationView(context: center.application, conversationID: conversationID,
                            matchedMessageID: delivery.responseRowID)
                    }
                    if delivery.workflowRunID != nil {
                        NavigationLink(text("trigger.delivery.workflowHistory")) {
                            HanlinAgentWorkflowRunsView(profileID: delivery.profile.id, conversationID: conversationID,
                                liveOwner: live ? center.controller(delivery)?.sessionOwner : nil)
                        }
                    }
                }
            } footer: { Text(text("trigger.delivery.controlFooter")).hanlinHostSecondaryText() }

            if let controller = center.controller(delivery) {
                if live, let approval = controller.pendingApproval,
                   controller.sessionOwner.pendingApprovalRowID == delivery.responseRowID {
                    Section(header: Text(text("trigger.delivery.hostRequest")).hanlinHostSecondaryText()) {
                        HanlinWorkflowOriginalApprovalView(owner: controller.sessionOwner, requestID: approval.id)
                    }
                }
                if let message = controller.messages.first(where: { $0.id == delivery.responseRowID }) {
                    Section(header: Text(text("trigger.delivery.activity")).hanlinHostSecondaryText()) {
                        HanlinToolActivityView(message: message, controller: controller, isActive: live)
                    }
                }
            }

            Section {
                LabeledContent(text("trigger.delivery.eventID"), value: delivery.event.id)
                LabeledContent(text("trigger.delivery.sourceID"), value: delivery.event.sourceID)
                LabeledContent(text("trigger.delivery.occurred")) { Text(delivery.event.occurredAt, format: .dateTime) }
                DisclosureGroup(text("trigger.delivery.event")) { json(delivery.event) }
                DisclosureGroup(text("trigger.delivery.mappedInputs")) { json(delivery.inputs) }
                if let task = delivery.task { DisclosureGroup(text("trigger.delivery.task")) { Text(task).textSelection(.enabled) } }
                if let protectedTask = delivery.protectedTask {
                    DisclosureGroup(text("trigger.delivery.protectedTask")) { json(protectedTask) }
                }
                if let output = delivery.output { DisclosureGroup(text("trigger.delivery.output")) { json(output) } }
                if let attempts = delivery.attemptHistory, !attempts.isEmpty {
                    DisclosureGroup(text("trigger.delivery.previousAttempts")) { json(attempts) }
                }
                DisclosureGroup(text("trigger.delivery.completeReceipt")) { json(delivery) }
                Button {
                    do { document = .init(text: try HanlinWorkflowJSON.display(delivery)); exporting = true }
                    catch { center.error = error.localizedDescription }
                } label: { Label(text("trigger.delivery.export"), systemImage: "square.and.arrow.up") }
                LabeledContent(text("trigger.delivery.deliveryID"), value: delivery.id.uuidString)
            } footer: { Text(text("trigger.delivery.receiptFooter")).hanlinHostSecondaryText() }
            .font(.callout).textSelection(.enabled)
        }
        .refreshable { center.refresh(); center.observe(deliveryID) }
    }

    private func json<T: Encodable>(_ value: T) -> some View {
        Text((try? HanlinWorkflowJSON.display(value)) ?? "")
            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
    }
}

@MainActor
private struct HanlinTriggerTestEventView: View {
    let center: HanlinTriggerDeliveryCenter
    @Environment(\.dismiss) private var dismiss
    @State private var eventID = "ui-test-" + UUID().uuidString.lowercased()
    @State private var kind: HanlinAgentTriggerEvent.Kind = .manual
    @State private var sourceID = "hanlin.ui.trigger-test"
    @State private var occurredAt = Date()
    @State private var correlationID = ""
    @State private var payload: HanlinJSONValue? = .object([:])
    @State private var invalid: Set<String> = []
    @State private var submitting = false
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinTriggerDeliveryText.value(key) }

    var body: some View {
        HanlinHostForm {
            Section {
                Label(text("trigger.delivery.test"), systemImage: "testtube.2")
                Text(text("trigger.delivery.testScope"))
                Text(text("trigger.delivery.testWaits")).hanlinSecondaryForeground()
            }
            Section {
                TextField(text("trigger.delivery.eventID"), text: $eventID)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                Button(text("trigger.delivery.newEventID")) { eventID = "ui-test-" + UUID().uuidString.lowercased() }
                Picker(text("trigger.delivery.eventKind"), selection: $kind) {
                    ForEach(HanlinAgentTriggerEvent.Kind.allCases, id: \.self) {
                        Text(HanlinTriggerText.event($0)).tag($0)
                    }
                }
                TextField(text("trigger.delivery.sourceID"), text: $sourceID)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                DatePicker(text("trigger.delivery.occurred"), selection: $occurredAt,
                    displayedComponents: [.date, .hourAndMinute])
                TextField(text("trigger.delivery.correlation"), text: $correlationID)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
            }
            Section {
                HanlinAgentJSONField(text("trigger.delivery.payload"), key: "trigger-test-event-payload",
                    value: $payload, requiredObject: false) { key, valid in
                        if valid { invalid.remove(key) } else { invalid.insert(key) }
                    }
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("trigger.delivery.testEvent"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("trigger.delivery.close")) { dismiss() }.disabled(submitting)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("trigger.delivery.submitTest")) {
                    guard let payload else { return }
                    submitting = true
                    let event = HanlinAgentTriggerEvent(id: eventID, kind: kind, sourceID: sourceID,
                        occurredAt: occurredAt, correlationID: correlationID.isEmpty ? nil : correlationID,
                        payload: payload, isTest: true)
                    Task { @MainActor in
                        defer { submitting = false }
                        do { try await center.submitTest(event); self.payload = .object([:]); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }
                }.disabled(submitting || !invalid.isEmpty || eventID.isEmpty || sourceID.isEmpty || payload == nil)
                .accessibilityIdentifier("hanlin-trigger-submit-test")
            }
        }
        .interactiveDismissDisabled(submitting)
    }
}
