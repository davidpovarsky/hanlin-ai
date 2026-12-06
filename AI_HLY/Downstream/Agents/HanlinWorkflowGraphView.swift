import SwiftUI
import HanlinHostContracts
import HanlinLocalization

enum HanlinWorkflowGraphText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "WorkflowGraph", bundle: HanlinLocalization.bundle, comment: "")
    }

    static func validation(_ message: String) -> String {
        switch message {
        case "Workflow step IDs and dependencies must be unique and valid.",
             "Workflow dependencies contain a cycle.":
            string(message)
        default:
            string("Review the actions, required values and dependencies before applying this workflow.")
        }
    }

    static func failure(_ error: Error) -> String {
        switch error as? HanlinWorkflowGraphProjection.Failure {
        case .changedContext:
            string("The workflow group changed. Return to the graph and reload its current steps.")
        case .unavailableStep, .ambiguousStep, .changedIdentity:
            string("This step no longer has a unique current identity. Review the current workflow.")
        case .duplicateStep, .unexpectedDependency:
            string("The new step could not be added with the requested dependency.")
        case .writeNotRetained:
            string("The change could not be confirmed. Review the current workflow before continuing.")
        case nil:
            string("The current workflow steps could not be read. Your draft is retained.")
        }
    }
}

/// A diagram and native authoring entry points over the same original group.
/// Original editors and the original factory are supplied by StepsEditor.
@MainActor
struct HanlinWorkflowGraphView<StepEditor: View>: View {
    typealias Graph = HanlinWorkflowGraphProjection

    @Binding var steps: [HanlinWorkflowStep]
    let context: () -> Graph.Context
    let kinds: [HanlinWorkflowStep.Kind]
    let kindTitle: (HanlinWorkflowStep.Kind) -> String
    let kindSymbol: (HanlinWorkflowStep.Kind) -> String
    let add: (Graph.Insertion, HanlinWorkflowStep.Kind) throws -> Void
    let editor: (Graph.Selection) -> StepEditor

    @Environment(\.layoutDirection) private var layoutDirection
    @ScaledMetric(relativeTo: .body) private var railWidth = 34
    @State private var group: Graph.Group?
    @State private var loaded = false
    @State private var readFailed = false
    @State private var error: String?

    private func text(_ key: String) -> String { HanlinWorkflowGraphText.string(key) }

    private func snapshot() throws -> Graph.Snapshot {
        try .init(context: context(), steps: steps)
    }

    private func refresh() {
        do {
            group = Graph.Group(try snapshot())
            readFailed = false
        } catch {
            // Keep any previously visible graph. It cannot write while its
            // current source is unavailable or no longer matches.
            readFailed = true
        }
        loaded = true
    }

    var body: some View {
        let current = try? snapshot()
        let isCurrent = !readFailed && group?.snapshot == current
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(text("Open a step to edit its action, dependencies, branches or loop. Reordering keeps the stored dependencies."))
                    .font(.callout).foregroundStyle(.secondary)
                if let group {
                    if !isCurrent { changedGroupNotice }
                    if let validation = group.originalValidationError {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(text("Some steps need attention"), systemImage: "exclamationmark.triangle")
                                .font(.headline)
                            Text(HanlinWorkflowGraphText.validation(validation)).font(.callout)
                            Text(text("The workflow is checked again when you apply your changes."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if group.nodes.isEmpty {
                        ContentUnavailableView(text("No workflow steps yet"), systemImage: "point.3.connected.trianglepath.dotted",
                            description: Text(text("Use Add step to create an action.")))
                    } else {
                        diagram(group, editable: isCurrent)
                    }
                } else if loaded {
                    ContentUnavailableView(text("Workflow graph unavailable"), systemImage: "exclamationmark.triangle",
                        description: Text(text("The current workflow steps could not be read. Your draft is retained.")))
                } else {
                    ProgressView()
                }
            }
            .padding()
        }
        .navigationTitle(text("Workflow graph"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let group {
                    createMenu(group)
                        .disabled(!isCurrent)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: refresh) { Label(text("Reload graph"), systemImage: "arrow.clockwise") }
                    .accessibilityIdentifier("hanlin-workflow-graph-reload")
            }
        }
        .onAppear(perform: refresh)
        .alert(text("Could not update workflow"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
        .accessibilityIdentifier("hanlin-workflow-graph")
    }

    private var changedGroupNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(text("This graph is from an earlier draft"), systemImage: "exclamationmark.circle")
                .font(.headline)
            Text(text("Reload the current group before opening or adding steps."))
            Button(text("Reload graph"), action: refresh)
        }
        .accessibilityIdentifier("hanlin-workflow-graph-changed")
    }

    private func createMenu(_ group: Graph.Group) -> some View {
        Menu {
            Section(text(group.nodes.isEmpty ? "First step" : "After the last step")) {
                addButtons(.init(snapshot: group.snapshot, predecessorIndex: group.nodes.last?.id))
            }
            if !group.nodes.isEmpty {
                Section(text("Independent step")) {
                    addButtons(.init(snapshot: group.snapshot, predecessorIndex: nil))
                }
            }
        } label: { Label(text("Add step"), systemImage: "plus") }
        .accessibilityIdentifier("hanlin-workflow-graph-add")
    }

    @ViewBuilder private func addButtons(_ insertion: Graph.Insertion) -> some View {
        ForEach(kinds, id: \.self) { kind in
            Button {
                do {
                    try add(insertion, kind)
                    refresh()
                } catch {
                    self.error = HanlinWorkflowGraphText.failure(error)
                }
            } label: {
                Label(kindTitle(kind), systemImage: kindSymbol(kind))
            }
        }
    }

    private func diagram(_ group: Graph.Group, editable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(group.nodes) { node in
                nodeCard(node, in: group, editable: editable)
                    .anchorPreference(key: HanlinWorkflowGraphFrames.self, value: .bounds) {
                        [node.id: $0]
                    }
            }
        }
        .padding(.leading, railWidth)
        .overlayPreferenceValue(HanlinWorkflowGraphFrames.self) { anchors in
            GeometryReader { geometry in
                let frames = anchors.mapValues { geometry[$0] }
                HanlinWorkflowGraphConnections(edges: group.edges, frames: frames,
                    rightToLeft: layoutDirection == .rightToLeft, railWidth: railWidth)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func nodeCard(_ node: Graph.Node, in group: Graph.Group, editable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                if let selection = try? Graph.selection(at: node.id, in: group.snapshot) {
                    NavigationLink {
                        // The stable opening value remains this exact displayed
                        // snapshot while the original editor is presented.
                        editor(selection).id(selection)
                    } label: {
                        nodeLabel(node)
                    }
                    .disabled(!editable)
                    .accessibilityIdentifier("hanlin-workflow-graph-open-\(node.id)")
                } else {
                    nodeLabel(node)
                }
                Spacer(minLength: 8)
                Menu {
                    addButtons(.init(snapshot: group.snapshot, predecessorIndex: node.id))
                } label: {
                    Label(text("Add after this step"), systemImage: "plus.circle")
                        .labelStyle(.iconOnly)
                }
                .disabled(!editable || !node.identifierIsUnique)
                .accessibilityLabel(text("Add after this step"))
                .accessibilityIdentifier("hanlin-workflow-graph-add-after-\(node.id)")
            }
            if !node.identifierIsUnique {
                Label(text("Ambiguous step identity"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.red)
            }
            if node.incomingEdges.isEmpty {
                Label(text("No preceding steps required"), systemImage: "circle")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text("Waits for")).font(.caption.bold())
                    ForEach(node.incomingEdges, id: \.self) { index in
                        dependency(group.edges[index])
                    }
                }
            }
            if node.nestedSteps > 0 || node.otherwiseSteps > 0 || node.failureSteps > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    if node.nestedSteps > 0 {
                        LabeledContent(text("Nested steps"), value: node.nestedSteps.formatted())
                    }
                    if node.otherwiseSteps > 0 {
                        LabeledContent(text("Otherwise steps"), value: node.otherwiseSteps.formatted())
                    }
                    if node.failureSteps > 0 {
                        LabeledContent(text("Failure steps"), value: node.failureSteps.formatted())
                    }
                    Text(text("Open the step to edit its nested actions."))
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func nodeLabel(_ node: Graph.Node) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: node.title.isEmpty ? kindTitle(node.kind) : node.title)
                    .font(.headline).foregroundStyle(.primary)
                Text(verbatim: kindTitle(node.kind)).font(.caption).foregroundStyle(.secondary)
                Text(verbatim: node.stepID).font(.caption.monospaced())
                    .foregroundStyle(.secondary).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
        } icon: {
            Image(systemName: kindSymbol(node.kind))
        }
    }

    private func dependency(_ edge: Graph.Edge) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: edge.dependency).font(.caption.monospaced()).textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
            switch edge.state {
            case .connected:
                EmptyView()
            case .missing:
                Label(text("Missing dependency"), systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
            case .ambiguous:
                Label(text("Ambiguous dependency"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.red)
            case .selfReference:
                Label(text("A step depends on itself"), systemImage: "arrow.uturn.backward")
                    .font(.caption).foregroundStyle(.red)
            }
        }
    }
}

private struct HanlinWorkflowGraphFrames: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

/// Only original stored connections are drawn. Missing/ambiguous references are
/// retained as explicit native labels in their actual target node.
private struct HanlinWorkflowGraphConnections: View {
    let edges: [HanlinWorkflowGraphProjection.Edge]
    let frames: [Int: CGRect]
    let rightToLeft: Bool
    let railWidth: CGFloat

    var body: some View {
        Canvas { context, _ in
            for edge in edges {
                guard let sourceIndex = edge.sourceIndex,
                      let source = frames[sourceIndex], let target = frames[edge.targetIndex] else { continue }
                let direction: CGFloat = rightToLeft ? 1 : -1
                let fromX = rightToLeft ? source.maxX : source.minX
                let toX = rightToLeft ? target.maxX : target.minX
                let rail = (rightToLeft ? max(fromX, toX) : min(fromX, toX)) + direction * railWidth * 0.7
                var connection = Path()
                connection.move(to: CGPoint(x: fromX, y: source.midY))
                if edge.state == .selfReference {
                    connection.addCurve(to: CGPoint(x: toX, y: target.midY + 12),
                        control1: CGPoint(x: rail, y: source.midY - 22),
                        control2: CGPoint(x: rail, y: target.midY + 34))
                } else {
                    connection.addCurve(to: CGPoint(x: rail, y: source.midY),
                        control1: CGPoint(x: rail, y: source.midY),
                        control2: CGPoint(x: rail, y: source.midY))
                    connection.addLine(to: CGPoint(x: rail, y: target.midY))
                    connection.addLine(to: CGPoint(x: toX, y: target.midY))
                }
                let color: Color = edge.state == .selfReference ? .red : .secondary
                context.stroke(connection, with: .color(color), lineWidth: 1.5)
                let endY = edge.state == .selfReference ? target.midY + 12 : target.midY
                var arrow = Path()
                arrow.move(to: CGPoint(x: toX + direction * 6, y: endY - 4))
                arrow.addLine(to: CGPoint(x: toX, y: endY))
                arrow.addLine(to: CGPoint(x: toX + direction * 6, y: endY + 4))
                context.stroke(arrow, with: .color(color), lineWidth: 1.5)
            }
        }
    }
}
