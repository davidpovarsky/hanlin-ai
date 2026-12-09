import SwiftUI

@MainActor
public struct TaskWorkspaceView: View {
    public let snapshot: TaskWorkspaceSnapshot
    private let graphBottomOverlayExclusionFrame: CGRect?
    private let onAction: @MainActor (TaskWorkspaceAction) async throws -> Void
    @State private var presentation: TaskWorkspacePresentation
    @Binding private var boundPresentation: TaskWorkspacePresentation
    private var usesBoundPresentation = false
    private let externalPresentationState: Binding<TaskWorkspacePresentationState>?
    @State private var localPresentationState = TaskWorkspacePresentationState()
    @State private var search = ""
    @FocusState private var searchIsFocused: Bool
    @State private var onlyReady = false
    @State private var hideCompleted = false
    @State private var isPerforming = false
    @State private var errorMessage: String?
    @State private var showsConnections = false
    @State private var showsLicenses = false

    /// Pass a bottom host control's measured global frame to keep the original
    /// graph overlays clear of it without reserving space in the canvas.
    /// Use nil while the host control is absent or belongs to a toolbar.
    public init(snapshot: TaskWorkspaceSnapshot,
                initialPresentation: TaskWorkspacePresentation = .graph,
                presentationState: Binding<TaskWorkspacePresentationState>? = nil,
                graphBottomOverlayExclusionFrame: CGRect? = nil,
                onAction: @escaping @MainActor (TaskWorkspaceAction) async throws -> Void) {
        self.snapshot = snapshot
        self.onAction = onAction
        self.externalPresentationState = presentationState
        self.graphBottomOverlayExclusionFrame = graphBottomOverlayExclusionFrame
        _presentation = State(initialValue: initialPresentation)
        _boundPresentation = .constant(initialPresentation)
    }

    /// Keeps the selected presentation in the host's binding. Host updates and
    /// the original mode picker share this value without replacing the workspace.
    /// Choosing a presentation does not submit a task-domain action.
    public init(snapshot: TaskWorkspaceSnapshot,
                presentation: Binding<TaskWorkspacePresentation>,
                presentationState: Binding<TaskWorkspacePresentationState>? = nil,
                graphBottomOverlayExclusionFrame: CGRect? = nil,
                onAction: @escaping @MainActor (TaskWorkspaceAction) async throws -> Void) {
        self.init(snapshot: snapshot, initialPresentation: presentation.wrappedValue,
                  presentationState: presentationState,
                  graphBottomOverlayExclusionFrame: graphBottomOverlayExclusionFrame,
                  onAction: onAction)
        _boundPresentation = presentation
        usesBoundPresentation = true
    }

    private var selectedPresentation: TaskWorkspacePresentation {
        get { usesBoundPresentation ? boundPresentation : presentation }
        nonmutating set {
            if usesBoundPresentation {
                boundPresentation = newValue
            } else {
                presentation = newValue
            }
        }
    }

    private var displayState: Binding<TaskWorkspacePresentationState> {
        externalPresentationState ?? $localPresentationState
    }

    private var filtered: TaskWorkspaceSnapshot {
        var result = snapshot
        result.tasks = snapshot.tasks.filter { task in
            (!hideCompleted || !task.isCompleted) &&
            (!onlyReady || task.isReady) &&
            (search.isEmpty || task.title.localizedCaseInsensitiveContains(search) ||
             task.subtitle.localizedCaseInsensitiveContains(search))
        }
        return result
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            modePicker
            searchAndFilters
            if !snapshot.warnings.isEmpty {
                ForEach(snapshot.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal).padding(.vertical, 3)
                }
            }
            Divider()
            if snapshot.tasks.isEmpty {
                ContentUnavailableView {
                    Label(TaskWorkspaceStrings.text("Your tasks, connected"), systemImage: "point.3.connected.trianglepath.dotted")
                } description: {
                    Text("Create a task to begin. Tasks and connections stay in sync with your app.", bundle: .module)
                } actions: {
                    Button(TaskWorkspaceStrings.text("New task")) { run(.createTask) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("task-workspace.empty.create")
                }
            } else if filtered.tasks.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                workspace
            }
        }
        .background(.background)
        .frame(minHeight: 340)
        // Give the identifier its own container so it cannot replace child action IDs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-workspace")
        .overlay(alignment: .top) {
            if isPerforming {
                ProgressView().padding(8).background(.regularMaterial, in: Capsule())
                    .accessibilityLabel(TaskWorkspaceStrings.text("Saving"))
            }
        }
        .alert(TaskWorkspaceStrings.text("Change could not be saved"),
               isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(TaskWorkspaceStrings.text("OK"), role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
        .sheet(isPresented: $showsConnections) {
            TaskDependencyEditor(snapshot: snapshot, onAction: perform)
        }
        .sheet(isPresented: $showsLicenses) {
            NavigationStack {
                ScrollView {
                    Text(licenseText).font(.caption.monospaced()).textSelection(.enabled).padding()
                }
                .navigationTitle(TaskWorkspaceStrings.text("Open source libraries"))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(TaskWorkspaceStrings.text("Done")) { showsLicenses = false }
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(snapshot.title).font(.title3.weight(.bold))
                HStack(spacing: 12) {
                    Label("\(snapshot.tasks.filter { $0.isReady }.count) " +
                          TaskWorkspaceStrings.text("ready"), systemImage: "play.circle")
                    Label("\(snapshot.tasks.filter { $0.isBlocked && !$0.isCompleted }.count) " +
                          TaskWorkspaceStrings.text("blocked"), systemImage: "lock")
                    Label("\(snapshot.tasks.filter(\.isCompleted).count) " +
                          TaskWorkspaceStrings.text("done"), systemImage: "checkmark.circle")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Menu {
                Button(TaskWorkspaceStrings.text("Edit connections"), systemImage: "link.badge.plus") {
                    showsConnections = true
                }
                .disabled(snapshot.tasks.count < 2)
                .accessibilityIdentifier("task-workspace.connections")
                Button(TaskWorkspaceStrings.text("Open source libraries"), systemImage: "info.circle") {
                    showsLicenses = true
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).frame(minWidth: 36, minHeight: 44)
            }
            .accessibilityLabel(TaskWorkspaceStrings.text("Workspace options"))
            .accessibilityIdentifier("task-workspace.options")
            Button { run(.createTask) } label: {
                Image(systemName: "plus").font(.headline).frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(TaskWorkspaceStrings.text("New task"))
            .accessibilityIdentifier("task-workspace.create")
        }
        .padding(.horizontal).padding(.top, 12).padding(.bottom, 8)
    }

    private var modePicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(TaskWorkspacePresentation.allCases, id: \.self) { mode in
                    Button {
                        selectedPresentation = mode
                    } label: {
                        Label(mode.title, systemImage: mode.symbol)
                            .font(.subheadline.weight(selectedPresentation == mode ? .semibold : .regular))
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(selectedPresentation == mode ? Color.accentColor.opacity(0.14) : .clear, in: Capsule())
                            .foregroundStyle(selectedPresentation == mode ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedPresentation == mode ? .isSelected : [])
                    .accessibilityIdentifier("task-workspace.tab.\(mode.rawValue)")
                }
            }.padding(.horizontal)
        }.scrollIndicators(.hidden)
    }

    private var searchAndFilters: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(TaskWorkspaceStrings.text("Find a task"), text: $search)
                    .textFieldStyle(.plain)
                    .focused($searchIsFocused)
                    .onSubmit { searchIsFocused = false }
                    .accessibilityIdentifier("task-workspace.search")
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .accessibilityLabel(TaskWorkspaceStrings.text("Clear search"))
                }
            }.padding(9).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            Menu {
                Toggle(TaskWorkspaceStrings.text("Ready to start"), isOn: $onlyReady)
                Toggle(TaskWorkspaceStrings.text("Hide completed"), isOn: $hideCompleted)
            } label: {
                Image(systemName: (onlyReady || hideCompleted) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.title3).frame(minWidth: 36, minHeight: 44)
            }.accessibilityLabel(TaskWorkspaceStrings.text("Filter tasks"))
        }
        .padding(.horizontal).padding(.vertical, 8)
    }

    @ViewBuilder private var workspace: some View {
        switch selectedPresentation {
        case .graph: TaskGraphView(
            snapshot: filtered, validationTasks: snapshot.tasks,
            bottomOverlayExclusionFrame: graphBottomOverlayExclusionFrame, onAction: perform
        )
        case .board: TaskBoardView(snapshot: filtered, onAction: perform,
                                   collapsedLaneIDs: displayState.collapsedLaneIDs)
        case .timeline: TaskTimelineView(snapshot: filtered, onAction: perform,
                                         viewport: displayState.timelineViewport,
                                         calendarState: displayState.calendarPresentation)
        case .network: TaskNetworkView(snapshot: filtered, onAction: perform)
        case .table: TaskTableView(snapshot: filtered, onAction: perform)
        }
    }

    private func perform(_ action: TaskWorkspaceAction) async throws {
        guard !isPerforming else { throw TaskWorkspaceFailure.busy }
        isPerforming = true
        defer { isPerforming = false }
        try await onAction(action)
    }

    private func run(_ action: TaskWorkspaceAction) {
        Task {
            do { try await perform(action) }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private var licenseText: String {
        guard let url = Bundle.module.url(forResource: "ThirdPartyNotices", withExtension: "txt"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return "SwiftFlow • AdvancedKanban • ForceGraph"
        }
        return content
    }
}
