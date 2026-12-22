import Foundation
import HanlinAgentCore
import HanlinChatUI
import HanlinHostContracts
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI
import UniformTypeIdentifiers

/// Place in the caller's original NavigationStack. Construct the workspace only
/// with its actual Host preparation or approved namespace/Session factory.
@MainActor
public struct HanlinAgentTestingView: View {
    @Bindable private var workspace: HanlinAgentTestingWorkspace
    @Environment(\.locale) private var locale
    @State private var editingCase: HanlinAgentTestCase?
    @State private var editsJSON = false
    @State private var suiteJSON = ""
    @State private var importsFile = false
    @State private var exportsFile = false
    @State private var exportDocument: HanlinAgentTestingDocument?
    @State private var comparesResults = false
    @State private var problem: String?
    @State private var fileReadTask: Task<Void, Never>?
    @State private var fileReadIdentity: UUID?

    public init(workspace: HanlinAgentTestingWorkspace) {
        self.workspace = workspace
    }

    public var body: some View {
        HanlinHostForm {
            suiteSection
            variantsSection
            executionSection
            if !workspace.completedRuns.isEmpty { reportsSection }
        }
        .navigationTitle(testingText("Agent tests"))
        .accessibilityIdentifier("hanlin-agent-testing-workspace")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(testingText("Import suite"), systemImage: "square.and.arrow.down") {
                        importsFile = true
                    }
                    .disabled(workspace.isBusy || fileReadTask != nil)
                    .accessibilityIdentifier("hanlin-agent-testing-import")
                    Button(testingText("Export suite"), systemImage: "square.and.arrow.up") {
                        do { exportDocument = try .init(suite: workspace.suite); exportsFile = true }
                        catch { problem = testingText("Validate the suite before exporting it.") }
                    }
                    .disabled(workspace.isBusy || fileReadTask != nil)
                    .accessibilityIdentifier("hanlin-agent-testing-export")
                    Button(testingText("Edit suite JSON"), systemImage: "curlybraces") {
                        do {
                            suiteJSON = try HanlinAgentTestingDocument.jsonText(workspace.suite)
                            editsJSON = true
                        } catch { problem = testingText("The suite could not be encoded.") }
                    }
                    .disabled(workspace.isBusy || fileReadTask != nil)
                    .accessibilityIdentifier("hanlin-agent-testing-edit-json")
                } label: {
                    Label(testingText("Suite documents"), systemImage: "doc")
                }
                .accessibilityIdentifier("hanlin-agent-testing-documents")
            }
        }
        .sheet(item: $editingCase) { testCase in
            HanlinAgentTestCaseEditor(testCase: testCase) { candidate in
                try workspace.saveCase(candidate)
            }
        }
        .sheet(isPresented: $editsJSON) {
            HanlinAgentSuiteJSONEditor(text: suiteJSON) { data in
                try workspace.importSuite(data: data)
            }
        }
        .sheet(isPresented: $comparesResults) {
            NavigationStack { HanlinAgentTestingComparisonView(workspace: workspace) }
        }
        .fileImporter(isPresented: $importsFile, allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { readSuite(from: url) }
            case .failure:
                problem = testingText("The suite document could not be opened.")
            }
        } onCancellation: { }
        .fileExporter(isPresented: $exportsFile, item: exportDocument, contentTypes: [.json],
                      defaultFilename: "agent-tests") { result in
            if case .failure = result { problem = testingText("The document could not be exported.") }
        } onCancellation: { }
        .alert(testingText("Cannot continue"), isPresented: Binding(
            get: { problem != nil }, set: { if !$0 { problem = nil } }
        )) {
            Button(testingText("OK"), role: .cancel) { }
        } message: { Text(problem ?? "") }
        .onDisappear {
            // A nested results screen is allowed during a run. Only an unfinished
            // document read belongs to this particular presentation lifetime.
            fileReadTask?.cancel()
        }
    }

    private var suiteSection: some View {
        Section {
            TextField(testingText("Suite name"), text: $workspace.suite.name)
                .accessibilityIdentifier("hanlin-agent-testing-suite-name")
            TextField(testingText("Suite revision"), value: $workspace.suite.revision, format: .number)
                .accessibilityIdentifier("hanlin-agent-testing-suite-revision")
            ForEach(Array(workspace.suite.cases.enumerated()), id: \.offset) { index, testCase in
                Button {
                    editingCase = testCase
                } label: {
                    VStack(alignment: .leading) {
                        Text(testCase.name.isEmpty ? testingText("Untitled case") : testCase.name)
                        Text(testCase.prompt).font(.caption).hanlinSecondaryForeground().lineLimit(2)
                    }
                }
                .accessibilityIdentifier("hanlin-agent-testing-case-" + testCase.id.uuidString.lowercased())
                .contextMenu {
                    Button(testingText("Delete case"), role: .destructive) {
                        guard !workspace.isBusy, workspace.suite.cases.indices.contains(index),
                              workspace.suite.cases[index].id == testCase.id else { return }
                        workspace.suite.cases.remove(at: index)
                    }
                }
            }
            .onDelete { offsets in
                guard !workspace.isBusy else { return }
                workspace.suite.cases.remove(atOffsets: offsets)
            }
            .onMove { source, destination in
                guard !workspace.isBusy else { return }
                workspace.suite.cases.move(fromOffsets: source, toOffset: destination)
            }
            Button(testingText("Add case"), systemImage: "plus") {
                editingCase = .init(name: "", prompt: "")
            }
            .accessibilityIdentifier("hanlin-agent-testing-add-case")
        } header: { Text(testingText("Suite")).hanlinHostSecondaryText() }
        footer: {
            Text(testingText("Edit prompts, fixtures and checks in each case. Suite JSON also exposes the original tool, event and artifact requirements.")).hanlinHostSecondaryText()
        }
        .disabled(workspace.isBusy || fileReadTask != nil)
    }

    private var variantsSection: some View {
        Section {
            if workspace.variants.isEmpty {
                Text(testingText("No test versions were supplied.")).hanlinSecondaryForeground()
            }
            ForEach(Array(workspace.variants.enumerated()), id: \.offset) { _, variant in
                Toggle(isOn: Binding(
                    get: { workspace.selectedVariantIDs.contains(variant.id) },
                    set: { selected in
                        if selected { workspace.selectedVariantIDs.insert(variant.id) }
                        else { workspace.selectedVariantIDs.remove(variant.id) }
                    }
                )) {
                    VStack(alignment: .leading) {
                        Text(variant.profile.name)
                        Text(variant.id + " · " + variant.configurationID)
                            .font(.caption).hanlinSecondaryForeground()
                    }
                }
                .disabled(workspace.isBusy || fileReadTask != nil)
                .accessibilityIdentifier("hanlin-agent-testing-variant-" + variant.id)
                DisclosureGroup(testingText("Version snapshot")) {
                    HanlinAgentTestingJSONView(value: variant)
                }
            }
            TextField(testingText("Repetitions"), value: $workspace.repetitions, format: .number)
                .disabled(workspace.isBusy || fileReadTask != nil)
                .accessibilityIdentifier("hanlin-agent-testing-repetitions")
        } header: { Text(testingText("Versions and configurations")).hanlinHostSecondaryText() }
        footer: { Text(testingText("Choose saved versions and a positive repetition count. Each run retains the exact selected definitions.")).hanlinHostSecondaryText() }
    }

    @ViewBuilder
    private var executionSection: some View {
        Section {
            if let task = fileReadTask {
                ProgressView(testingText("Reading suite"))
                Button(testingText("Cancel file import")) { task.cancel() }
                    .accessibilityIdentifier("hanlin-agent-testing-import-cancel")
            }
            if workspace.isBusy {
                ProgressView(workspace.phase == .stopping
                    ? testingText("Stopping") : testingText("Running"))
                    .accessibilityIdentifier("hanlin-agent-testing-progress")
                if workspace.phase == .stopping {
                    Text(testingText("Waiting for the current operation and its receipts to finish."))
                        .font(.footnote).hanlinSecondaryForeground()
                }
                if let request = workspace.activeRequest {
                    LabeledContent(testingText("Current case"), value: request.testCase.name)
                    LabeledContent(testingText("Version"), value: request.variant.id)
                    LabeledContent(testingText("Repetition"), value: request.iteration.formatted())
                }
                Button(testingText("Stop"), role: .cancel) { workspace.stop() }
                    .disabled(workspace.phase == .stopping)
                    .accessibilityIdentifier("hanlin-agent-testing-stop")
            } else {
                Button(testingText("Run"), systemImage: "play.fill") {
                    do { try workspace.start(localeIdentifier: locale.identifier) }
                    catch { problem = testingText("Check the suite, selected versions and positive repetition count.") }
                }
                .disabled(!workspace.canStart || fileReadTask != nil)
                .accessibilityIdentifier("hanlin-agent-testing-run")
            }
            if let failureCode = workspace.failureCode {
                LabeledContent(testingText("Failure code"), value: failureCode)
                    .accessibilityIdentifier("hanlin-agent-testing-failure")
            }
            if workspace.isBusy, let snapshot = workspace.activeSnapshot {
                ForEach(workspace.completedObservations) { observation in
                    NavigationLink {
                        HanlinAgentTestObservationView(observation: observation, suite: snapshot.suite)
                    } label: {
                        HanlinAgentTestMatrixRowLabel(row: .observation(observation), suite: snapshot.suite)
                    }
                }
            }
        } header: { Text(testingText("Execution")).hanlinHostSecondaryText() }
    }

    private var reportsSection: some View {
        Section {
            ForEach(workspace.completedRuns.reversed()) { run in
                NavigationLink {
                    HanlinAgentTestReportView(run: run)
                } label: {
                    VStack(alignment: .leading) {
                        Text(run.snapshot.suite.name)
                        Text(run.report.startedAt, format: .dateTime)
                            .font(.caption).hanlinSecondaryForeground()
                    }
                }
                .accessibilityIdentifier("hanlin-agent-testing-report-" + run.id.uuidString.lowercased())
            }
            Button(testingText("Compare observations"), systemImage: "arrow.left.arrow.right") {
                comparesResults = true
            }
            .disabled(workspace.completedRuns.reduce(0, { $0 + $1.report.observations.count }) < 2)
            .accessibilityIdentifier("hanlin-agent-testing-compare")
        } header: { Text(testingText("Reports")).hanlinHostSecondaryText() }
        footer: { Text(testingText("Statuses describe the declared checks and evidence for each observation. Manual review remains separate.")).hanlinHostSecondaryText() }
    }

    private func readSuite(from url: URL) {
        guard !workspace.isBusy, fileReadTask == nil else { return }
        let token = UUID()
        let originalSuite = workspace.suite
        fileReadIdentity = token
        fileReadTask = Task { @MainActor in
            defer {
                if fileReadIdentity == token { fileReadTask = nil; fileReadIdentity = nil }
            }
            do {
                let suite = try await HanlinAgentTestingDocument.readSuite(from: url)
                try Task.checkCancellation()
                guard fileReadIdentity == token else { return }
                guard workspace.suite == originalSuite else {
                    problem = testingText("The suite changed while reading. The current suite was kept.")
                    return
                }
                try workspace.replaceSuite(suite)
            } catch is CancellationError {
                // Preserve the existing draft on cancellation.
            } catch {
                guard fileReadIdentity == token, !Task.isCancelled else { return }
                problem = testingText("The document is not a valid suite. The current suite was kept.")
            }
        }
    }
}

@MainActor
private struct HanlinAgentTestCaseEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HanlinAgentTestCase
    @State private var fixtures: String
    @State private var usesExpectedText: Bool
    @State private var expectedText: String
    @State private var usesSchema: Bool
    @State private var schema: String
    @State private var criteria: [String]
    @State private var problem: String?
    let save: (HanlinAgentTestCase) throws -> Void

    init(testCase: HanlinAgentTestCase, save: @escaping (HanlinAgentTestCase) throws -> Void) {
        _draft = State(initialValue: testCase)
        _fixtures = State(initialValue: (try? String(decoding: testCase.fixtureInputs.canonicalJSONData(), as: UTF8.self)) ?? "null")
        _usesExpectedText = State(initialValue: testCase.expectations.expectedText != nil)
        _expectedText = State(initialValue: testCase.expectations.expectedText ?? "")
        _usesSchema = State(initialValue: testCase.expectations.outputSchemaJSON != nil)
        _schema = State(initialValue: testCase.expectations.outputSchemaJSON.map { String(decoding: $0, as: UTF8.self) } ?? "{}")
        _criteria = State(initialValue: testCase.reviewCriteria)
        self.save = save
    }

    var body: some View {
        NavigationStack {
            HanlinHostForm {
                Section(header: Text(testingText("Case")).hanlinHostSecondaryText()) {
                    TextField(testingText("Case name"), text: $draft.name)
                        .accessibilityIdentifier("hanlin-agent-testing-case-name")
                    TextEditor(text: $draft.prompt)
                        .frame(minHeight: 110)
                        .accessibilityLabel(testingText("Prompt"))
                        .accessibilityIdentifier("hanlin-agent-testing-prompt")
                }
                Section(header: Text(testingText("Expected response")).hanlinHostSecondaryText()) {
                    Toggle(testingText("Require exact text"), isOn: $usesExpectedText)
                        .accessibilityIdentifier("hanlin-agent-testing-exact-text-toggle")
                    if usesExpectedText {
                        TextEditor(text: $expectedText).frame(minHeight: 90)
                            .accessibilityLabel(testingText("Exact expected text"))
                            .accessibilityIdentifier("hanlin-agent-testing-expected-text")
                    }
                    Toggle(testingText("Require JSON schema"), isOn: $usesSchema)
                        .accessibilityIdentifier("hanlin-agent-testing-schema-toggle")
                    if usesSchema {
                        jsonEditor($schema, label: "Output schema", identifier: "hanlin-agent-testing-schema")
                    }
                }
                Section {
                    jsonEditor($fixtures, label: "Fixture inputs", identifier: "hanlin-agent-testing-fixtures")
                } header: { Text(testingText("Fixture inputs")).hanlinHostSecondaryText() }
                footer: { Text(testingText("Fixture identifiers and data use the existing test definition. They do not grant file or tool access.")).hanlinHostSecondaryText() }
                Section {
                    ForEach(criteria.indices, id: \.self) { index in
                        TextField(testingText("Review criterion"), text: $criteria[index], axis: .vertical)
                            .accessibilityIdentifier("hanlin-agent-testing-criterion-" + String(index))
                            .contextMenu {
                                Button(testingText("Delete review criterion"), role: .destructive) {
                                    guard criteria.indices.contains(index) else { return }
                                    criteria.remove(at: index)
                                }
                            }
                    }
                    .onDelete { criteria.remove(atOffsets: $0) }
                    Button(testingText("Add review criterion"), systemImage: "plus") { criteria.append("") }
                        .accessibilityIdentifier("hanlin-agent-testing-add-criterion")
                } header: { Text(testingText("Manual review")).hanlinHostSecondaryText() }
                footer: { Text(testingText("Review criteria remain pending after deterministic checks pass.")).hanlinHostSecondaryText() }
                if let problem { Section { Text(problem).foregroundStyle(.red) } }
            }
            .navigationTitle(testingText("Edit case"))
            .accessibilityIdentifier("hanlin-agent-testing-case-editor")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(testingText("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(testingText("Save")) { commit() }
                        .accessibilityIdentifier("hanlin-agent-testing-save-case")
                }
            }
        }
    }

    private func jsonEditor(_ value: Binding<String>, label: String.LocalizationValue,
                            identifier: String) -> some View {
        TextEditor(text: value)
            .font(.system(.body, design: .monospaced))
            .environment(\.layoutDirection, .leftToRight)
            .frame(minHeight: 120)
            .accessibilityLabel(testingText(label))
            .accessibilityIdentifier(identifier)
    }

    private func commit() {
        do {
            var candidate = draft
            candidate.fixtureInputs = try HanlinJSONValue.decodeCanonicalJSON(Data(fixtures.utf8))
            candidate.expectations.expectedText = usesExpectedText ? expectedText : nil
            candidate.expectations.outputSchemaJSON = usesSchema ? Data(schema.utf8) : nil
            candidate.reviewCriteria = criteria
            try candidate.validate()
            try save(candidate)
            dismiss()
        } catch {
            problem = testingText("The case, schema or fixture JSON is invalid. Every review criterion must contain text.")
        }
    }
}

@MainActor
private struct HanlinAgentSuiteJSONEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var problem = false
    let save: (Data) throws -> Void

    init(text: String, save: @escaping (Data) throws -> Void) {
        _text = State(initialValue: text)
        self.save = save
    }

    var body: some View {
        NavigationStack {
            HanlinHostForm {
                Section {
                    TextEditor(text: $text)
                        .font(.system(.body, design: .monospaced))
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(minHeight: 360)
                        .accessibilityLabel(testingText("Suite JSON"))
                        .accessibilityIdentifier("hanlin-agent-testing-suite-json")
                } footer: {
                    Text(testingText("This is the original Codable suite, including tool, event and artifact requirements. Schema bytes use the original base64 Data representation.")).hanlinHostSecondaryText()
                }
                if problem {
                    Text(testingText("The document is not a valid suite. The current suite was kept."))
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(testingText("Edit suite JSON"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(testingText("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(testingText("Apply")) {
                        do { try save(Data(text.utf8)); dismiss() }
                        catch { problem = true }
                    }
                    .accessibilityIdentifier("hanlin-agent-testing-apply-json")
                }
            }
        }
    }
}

@MainActor
private struct HanlinAgentTestReportView: View {
    let run: HanlinAgentTestingWorkspace.CompletedRun
    @State private var exportsFile = false
    @State private var document: HanlinAgentTestingDocument?
    @State private var exportFailed = false

    var body: some View {
        let rows = run.rows
        HanlinHostList {
            Section(header: Text(testingText("Run")).hanlinHostSecondaryText()) {
                LabeledContent(testingText("Suite revision"), value: run.report.suiteRevision.formatted())
                LabeledContent(testingText("Run ID"), value: run.report.id.uuidString)
                LabeledContent(testingText("Started")) { Text(run.report.startedAt, format: .dateTime) }
                if let completed = run.report.completedAt {
                    LabeledContent(testingText("Finished")) { Text(completed, format: .dateTime) }
                }
                ForEach(HanlinAgentTestingCopy.statuses, id: \.self) { status in
                    LabeledContent(HanlinAgentTestingCopy.status(status),
                        value: rows.filter { $0.status == status }.count.formatted())
                }
            }
            Section(header: Text(testingText("Observations")).hanlinHostSecondaryText()) {
                ForEach(rows) { row in
                    NavigationLink {
                        switch row {
                        case .observation(let observation):
                            HanlinAgentTestObservationView(observation: observation, suite: run.snapshot.suite)
                        case .unprepared(let observation):
                            HanlinAgentTestUnpreparedView(observation: observation, suite: run.snapshot.suite)
                        }
                    } label: {
                        HanlinAgentTestMatrixRowLabel(row: row, suite: run.snapshot.suite)
                    }
                    .accessibilityIdentifier("hanlin-agent-testing-result-" + row.id.uuidString.lowercased())
                }
            }
            DisclosureGroup(testingText("Run definition snapshot")) {
                HanlinAgentTestingJSONView(value: run.snapshot.suite)
                ForEach(Array(run.snapshot.variants.enumerated()), id: \.offset) { _, variant in
                    HanlinAgentTestingJSONView(value: variant)
                }
            }
            Button(testingText("Export report"), systemImage: "square.and.arrow.up") {
                do { document = try .init(report: run.report); exportsFile = true }
                catch { exportFailed = true }
            }
                .accessibilityIdentifier("hanlin-agent-testing-export-report")
        }
        .navigationTitle(run.snapshot.suite.name)
        .accessibilityIdentifier("hanlin-agent-testing-report-detail")
        .fileExporter(isPresented: $exportsFile, item: document, contentTypes: [.json],
                      defaultFilename: "agent-test-report") { result in
            if case .failure = result { exportFailed = true }
        } onCancellation: { }
        .alert(testingText("Cannot continue"), isPresented: $exportFailed) {
            Button(testingText("OK"), role: .cancel) { }
        } message: { Text(testingText("The report could not be exported.")) }
    }
}

@MainActor
private struct HanlinAgentTestMatrixRowLabel: View {
    let row: HanlinAgentTestingWorkspace.MatrixRow
    let suite: HanlinAgentTestSuite

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(suite.cases.first(where: { $0.id == row.caseID })?.name ?? row.caseID.uuidString)
            Text(row.variant.id + " · " + row.iteration.formatted()).font(.caption)
            Text(HanlinAgentTestingCopy.status(row.status))
                .foregroundStyle(HanlinAgentTestingCopy.color(row.status))
                .accessibilityIdentifier("hanlin-agent-testing-status-" + row.id.uuidString.lowercased())
        }
    }
}

@MainActor
private struct HanlinAgentTestUnpreparedView: View {
    let observation: HanlinAgentTestUnpreparedObservation
    let suite: HanlinAgentTestSuite

    var body: some View {
        HanlinHostList {
            Section {
                LabeledContent(testingText("Status"), value: HanlinAgentTestingCopy.status(
                    HanlinAgentTestingWorkspace.MatrixRow.unprepared(observation).status))
                LabeledContent(testingText("Version"), value: observation.variant.id)
                LabeledContent(testingText("Configuration"), value: observation.variant.configurationID)
                LabeledContent(testingText("Repetition"), value: observation.iteration.formatted())
                LabeledContent(testingText("Run ID"), value: observation.batchID.uuidString)
                LabeledContent(testingText("Observation ID"), value: observation.id.uuidString)
                if let started = observation.startedAt {
                    LabeledContent(testingText("Started")) { Text(started, format: .dateTime) }
                }
                LabeledContent(testingText("Elapsed seconds"),
                    value: observation.elapsedSeconds.map { $0.formatted() } ?? testingText("Not reported"))
                if let failure = observation.failureCode {
                    LabeledContent(testingText("Failure code"), value: failure)
                }
            } header: { Text(testingText("Observation")).hanlinHostSecondaryText() }
            footer: {
                Text(testingText("No run was started for this row. Usage and execution evidence were not reported.")).hanlinHostSecondaryText()
            }
            DisclosureGroup(testingText("Version snapshot")) {
                HanlinAgentTestingJSONView(value: observation.variant)
            }
        }
        .navigationTitle(suite.cases.first(where: { $0.id == observation.caseID })?.name ?? testingText("Observation"))
        .accessibilityIdentifier("hanlin-agent-testing-unprepared-observation")
    }
}

@MainActor
private struct HanlinAgentTestObservationView: View {
    let observation: HanlinAgentTestObservation
    let suite: HanlinAgentTestSuite

    var body: some View {
        HanlinHostList {
            Section(header: Text(testingText("Observation")).hanlinHostSecondaryText()) {
                LabeledContent(testingText("Status"), value: HanlinAgentTestingCopy.status(observation.status))
                LabeledContent(testingText("Version"), value: observation.variant.id)
                LabeledContent(testingText("Configuration"), value: observation.variant.configurationID)
                LabeledContent(testingText("Repetition"), value: observation.iteration.formatted())
                LabeledContent(testingText("Elapsed seconds"), value: observation.elapsedSeconds.map { $0.formatted() } ?? testingText("Not reported"))
                LabeledContent(testingText("Input tokens"), value: observation.usage?.inputTokens.map { $0.formatted() } ?? testingText("Not reported"))
                LabeledContent(testingText("Output tokens"), value: observation.usage?.outputTokens.map { $0.formatted() } ?? testingText("Not reported"))
                LabeledContent(testingText("Total tokens"), value: observation.usage?.totalTokens.map { $0.formatted() } ?? testingText("Not reported"))
                if let failure = observation.failureCode {
                    LabeledContent(testingText("Failure code"), value: failure)
                }
            }
            Section(header: Text(testingText("Response")).hanlinHostSecondaryText()) {
                if observation.finalText.isEmpty {
                    Text(testingText("No response text.")).hanlinSecondaryForeground()
                } else {
                    #if canImport(UIKit)
                    HanlinMessageMarkdownView(text: observation.finalText)
                        .accessibilityIdentifier("hanlin-agent-testing-response")
                    #else
                    Text((try? AttributedString(markdown: observation.finalText)) ?? AttributedString(observation.finalText)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("hanlin-agent-testing-response")
                    #endif
                }
            }
            Section(header: Text(testingText("Evidence declaration")).hanlinHostSecondaryText()) {
                if let evidence = observation.evidence {
                    LabeledContent(testingText("Evidence kind"), value: HanlinAgentTestingCopy.evidence(evidence.kind))
                    LabeledContent(testingText("Source revision"), value: evidence.sourceRevision)
                    Text(evidence.environmentDescription).textSelection(.enabled)
                    ForEach(Array(evidence.evidenceReferences.enumerated()), id: \.offset) { _, reference in
                        Text(reference).textSelection(.enabled)
                    }
                } else {
                    Text(testingText("Not reported")).hanlinSecondaryForeground()
                }
            }
            Section(header: Text(testingText("Assertions")).hanlinHostSecondaryText()) {
                ForEach(Array(observation.assertions.enumerated()), id: \.offset) { _, assertion in
                    VStack(alignment: .leading) {
                        Label(assertion.name, systemImage: assertion.passed ? "checkmark.circle" : "xmark.circle")
                        Text(assertion.detail).font(.caption).textSelection(.enabled)
                    }
                }
            }
            if !observation.reviewCriteria.isEmpty {
                Section(header: Text(testingText("Manual review")).hanlinHostSecondaryText()) {
                    ForEach(Array(observation.reviewCriteria.enumerated()), id: \.offset) { _, criterion in
                        Text(criterion).textSelection(.enabled)
                    }
                }
            }
            Section(header: Text(testingText("Observed events")).hanlinHostSecondaryText()) {
                ForEach(Array(observation.eventKinds.enumerated()), id: \.offset) { _, event in
                    Text(HanlinAgentTestingCopy.event(event))
                }
            }
            Section(header: Text(testingText("Requested tools")).hanlinHostSecondaryText()) {
                ForEach(Array(observation.requestedToolNames.enumerated()), id: \.offset) { _, name in
                    Text(name).textSelection(.enabled)
                }
            }
            Section(header: Text(testingText("Original receipts")).hanlinHostSecondaryText()) {
                ForEach(Array(observation.receipts.enumerated()), id: \.offset) { _, receipt in
                    DisclosureGroup(receipt.result.invocationID.rawValue) {
                        HanlinAgentTestingJSONView(value: receipt)
                    }
                }
            }
            Section {
                ForEach(Array(observation.artifacts.enumerated()), id: \.offset) { _, artifact in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(artifact.reference).textSelection(.enabled)
                        LabeledContent(testingText("Artifact source"), value: HanlinAgentTestingCopy.artifact(artifact.source))
                        LabeledContent(testingText("Media type"), value: artifact.mediaType ?? testingText("Not reported"))
                        LabeledContent(testingText("Bytes"), value: artifact.byteCount.map { $0.formatted() } ?? testingText("Not reported"))
                        if let hash = artifact.sha256 { Text(hash).font(.caption.monospaced()).textSelection(.enabled) }
                    }
                }
            } header: { Text(testingText("Artifacts")).hanlinHostSecondaryText() }
            footer: { Text(testingText("References are evidence metadata. Opening an artifact requires its original access permission.")).hanlinHostSecondaryText() }
            DisclosureGroup(testingText("Version snapshot")) {
                HanlinAgentTestingJSONView(value: observation.variant)
            }
        }
        .navigationTitle(suite.cases.first(where: { $0.id == observation.caseID })?.name ?? testingText("Observation"))
        .accessibilityIdentifier("hanlin-agent-testing-observation")
    }
}

@MainActor
private struct HanlinAgentTestingComparisonView: View {
    @Bindable var workspace: HanlinAgentTestingWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var beforeID: UUID?
    @State private var afterID: UUID?

    private var observations: [HanlinAgentTestObservation] {
        workspace.completedRuns.flatMap(\.report.observations)
    }

    var body: some View {
        HanlinHostForm {
            Picker(testingText("Before"), selection: $beforeID) { options }
                .accessibilityIdentifier("hanlin-agent-testing-before")
            Picker(testingText("After"), selection: $afterID) { options }
                .accessibilityIdentifier("hanlin-agent-testing-after")
            if let beforeID, let afterID,
               let comparison = workspace.comparison(before: beforeID, after: afterID) {
                Section {
                    LabeledContent(testingText("Before status"), value: HanlinAgentTestingCopy.status(comparison.statusBefore))
                    LabeledContent(testingText("After status"), value: HanlinAgentTestingCopy.status(comparison.statusAfter))
                    if comparison.comparable {
                        LabeledContent(testingText("Elapsed difference"), value: comparison.elapsedDeltaSeconds.map { $0.formatted() } ?? testingText("Not reported"))
                        LabeledContent(testingText("Token difference"), value: comparison.totalTokenDelta.map { $0.formatted() } ?? testingText("Not reported"))
                    } else {
                        Text(testingText("Not comparable")).font(.headline)
                        if let reason = comparison.reason { Text(HanlinAgentTestingCopy.reason(reason)) }
                    }
                } footer: {
                    Text(testingText("Differences describe these observations. They are not a quality score or statistical conclusion.")).hanlinHostSecondaryText()
                }
                .accessibilityIdentifier("hanlin-agent-testing-comparison-result")
            }
        }
        .navigationTitle(testingText("Compare observations"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(testingText("Done")) { dismiss() }
            }
        }
    }

    @ViewBuilder
    private var options: some View {
        Text(testingText("Choose observation")).tag(Optional<UUID>.none)
        ForEach(observations) { observation in
            Text(observation.variant.id + " · " + observation.iteration.formatted()
                 + " · " + String(observation.id.uuidString.prefix(8)))
                .tag(Optional(observation.id))
        }
    }
}

private struct HanlinAgentTestingJSONView: View {
    private let text: String
    init<Value: Encodable>(value: Value) {
        text = (try? HanlinAgentTestingDocument.jsonText(value))
            ?? testingText("The value could not be encoded.")
    }
    var body: some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .environment(\.layoutDirection, .leftToRight)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private func testingText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "AgentTestingUI", bundle: HanlinLocalization.bundle)
}

private enum HanlinAgentTestingCopy {
    static let statuses: [HanlinAgentTestStatus] = [.passed, .failed, .needsReview, .cancelled, .blocked, .notRun]

    static func status(_ status: HanlinAgentTestStatus) -> String {
        switch status {
        case .passed: testingText("Passed")
        case .failed: testingText("Failed")
        case .needsReview: testingText("Needs review")
        case .cancelled: testingText("Cancelled")
        case .blocked: testingText("Blocked")
        case .notRun: testingText("Not run")
        }
    }

    static func color(_ status: HanlinAgentTestStatus) -> Color {
        switch status {
        case .passed: .green
        case .failed: .red
        case .needsReview, .blocked: .orange
        case .cancelled, .notRun: .secondary
        }
    }

    static func evidence(_ kind: HanlinAgentTestExecutionEvidence.Kind) -> String {
        switch kind {
        case .fixture: testingText("Controlled fixture")
        case .realModel: testingText("Actual model")
        case .nativeEffect: testingText("Native effect")
        case .physicalDevice: testingText("Physical device")
        }
    }

    static func artifact(_ source: HanlinAgentTestArtifactObservation.Source) -> String {
        switch source {
        case .providerFile: testingText("Provider file")
        case .hostAttachment: testingText("Host attachment")
        case .hostResource: testingText("Host resource")
        case .hostInspection: testingText("Host inspection")
        }
    }

    static func event(_ event: HanlinAgentTestEventKind) -> String {
        switch event {
        case .runStarted: testingText("Run started")
        case .stepStarted: testingText("Step started")
        case .text: testingText("Response text")
        case .structuredPart: testingText("Structured content")
        case .source: testingText("Source")
        case .file: testingText("File")
        case .toolCall: testingText("Tool call")
        case .toolResult: testingText("Tool result")
        case .toolApproval: testingText("Tool approval")
        case .stepFinished: testingText("Step finished")
        case .finished: testingText("Finished")
        case .cancelled: testingText("Cancelled")
        }
    }

    static func reason(_ reason: String) -> String {
        switch reason {
        case "Test case or fixture definition changed.": testingText("Test case or fixture definition changed.")
        case "Configuration identity changed.": testingText("Configuration identity changed.")
        case "Execution evidence scope changed or is missing.": testingText("Execution evidence scope changed or is missing.")
        case "One observation did not execute.": testingText("One observation did not execute.")
        default: reason
        }
    }
}
