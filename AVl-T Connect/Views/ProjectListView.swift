import SwiftUI

/// Projects dashboard — the first screen, no sign-up.
struct ProjectListView: View {
    private let dependencies: AppDependencies
    @Binding private var path: [AppRoute]
    @State private var viewModel: ProjectListViewModel

    @State private var showingNewProject = false
    @State private var renameTarget: Project?
    @State private var renameText = ""
    @State private var deleteTarget: Project?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(dependencies: AppDependencies, path: Binding<[AppRoute]>) {
        self.dependencies = dependencies
        _path = path
        _viewModel = State(initialValue: ProjectListViewModel(store: dependencies.store, engine: dependencies.engine))
    }

    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView("Loading your projects…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.projects.isEmpty {
                emptyState
            } else {
                projectList
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle("AVl-T Connect")
        .safeAreaInset(edge: .top, spacing: 0) {
            if let banner = viewModel.statusBanner {
                Label(banner, systemImage: "icloud.slash")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !viewModel.isLoading {
                bottomActions
            }
        }
        // Leaving a quick estimate without entering anything throws it away.
        .onChange(of: path) { _, newPath in
            viewModel.discardLeftDrafts(path: newPath)
        }
        #if DEBUG
        .onAppear { if DemoMode.opens("new") { showingNewProject = true } }
        #endif
        .sheet(isPresented: $showingNewProject) {
            NewProjectSheet(viewModel: viewModel) { project, room in
                path.append(.project(project.id))
                if let room {
                    path.append(.room(projectID: project.id, roomID: room.id))
                }
            }
        }
        .alert("Rename Project", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Project name", text: $renameText)
            Button("Save") {
                if let target = renameTarget { viewModel.rename(target, to: renameText) }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
        .confirmationDialog(
            "Delete \(deleteTarget?.name ?? "project")?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive) {
                if let target = deleteTarget { viewModel.delete(target) }
                deleteTarget = nil
            }
        } message: {
            Text("All rooms and saved color previews in this project will be removed.")
        }
    }

    // MARK: Empty state

    /// Just the fan deck and one line of copy, centered; both actions sit together at the bottom.
    /// (Onboarding already walks through the steps, so they aren't repeated here.)
    private var emptyState: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 28) {
                    // At accessibility text sizes the words need the room more than the picture.
                    if !typeSize.isAccessibilitySize {
                        FanDeck(hexes: ["#2F4A3A", "#7FA3BE", "#A3B18A", "#F2C6A8", "#C2693E", "#D4A22B", "#5E3A57"])
                    }

                    VStack(spacing: 10) {
                        Text("Plan your paint job\nin minutes")
                            .font(.display(.title, weight: .bold))
                            .multilineTextAlignment(.center)
                        Text("See colors on your own wall, then get the exact cans to buy and what it will cost. No sign-up.")
                            .font(.body)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// For people who just want a number: no photo, no setup form. Opens the room straight away,
    /// so going back returns here and, if nothing was entered, leaves no project behind.
    private func startQuickEstimate() {
        let created = viewModel.createQuickEstimate()
        path.append(.room(projectID: created.project.id, roomID: created.room.id))
    }

    // MARK: Projects

    private var projectList: some View {
        List {
            ForEach(viewModel.projects) { project in
                ZStack(alignment: .topTrailing) {
                    Button {
                        path.append(.project(project.id))
                    } label: {
                        ProjectCard(
                            name: project.name,
                            subtitle: viewModel.subtitle(for: project),
                            total: viewModel.totalText(for: project),
                            swatches: viewModel.swatchHexes(for: project),
                            roomName: viewModel.leadRoomName(for: project),
                            photo: dependencies.imageStore.image(named: viewModel.leadPhotoName(for: project))
                        )
                    }
                    .buttonStyle(PressableCardStyle())

                    Button {
                        deleteTarget = project
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(.black.opacity(0.4)).frame(width: 34, height: 34))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete \(project.name)")
                    .padding(4)
                }
                .cardRow(top: 8, bottom: 8)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        deleteTarget = project
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        renameText = project.name
                        renameTarget = project
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    .tint(.indigo)
                }
                .contextMenu {
                    Button {
                        renameText = project.name
                        renameTarget = project
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        deleteTarget = project
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var bottomActions: some View {
        VStack(spacing: 2) {
            Button {
                viewModel.resetNewProjectForm()
                showingNewProject = true
            } label: {
                Label("New Project", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())

            if viewModel.projects.isEmpty {
                Button(action: startQuickEstimate) {
                    Label("Quick estimate, no photo needed", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .tint(.accentColor)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, viewModel.projects.isEmpty ? 0 : 8)
        .bottomBarBackground()
    }
}

/// A project as a paint-chip card: its room colors on top, name and total below.
private struct ProjectCard: View {
    let name: String
    let subtitle: String
    let total: String?
    let swatches: [String]
    var roomName: String? = nil
    /// The user's own painted photo; when there is one it replaces the illustration.
    var photo: UIImage? = nil

    /// The first color painted on a little illustrated room; extra colors show as dots.
    private var header: some View {
        Group {
            if let photo {
                Color.clear.overlay {
                    Image(uiImage: photo).resizable().scaledToFill()
                }
            } else {
                WallScene(hex: swatches.first ?? "#ECE6DA", room: RoomKind.inferred(from: roomName ?? ""), keepsAspect: false)
            }
        }
            .frame(height: 118)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: -6) {
                    if swatches.count > 1 {
                        ForEach(Array(swatches.enumerated()), id: \.offset) { _, hex in
                            Circle().fill(Color(hex: hex)).frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        }
                    }
                }
                .padding(12)
            }
            .overlay(alignment: .bottomLeading) {
                if swatches.isEmpty {
                    Label("No color picked yet", systemImage: "paintbrush")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .padding(12)
                }
            }
            .accessibilityHidden(true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.display(.title3, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 8)
                if let total {
                    Text(total)
                        .font(.figure(.headline, weight: .bold))
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(16)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.hairline)
        }
        .shadow(color: Theme.shadow, radius: 14, x: 0, y: 6)
        .contentShape(Rectangle())
    }
}

/// One sheet to start a project: pick the rooms, optionally name it, go.
private struct NewProjectSheet: View {
    @Bindable var viewModel: ProjectListViewModel
    let onCreate: (Project, Room?) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("What are you painting?")
                                .font(.display(.title2))
                            Text("Pick one or more rooms. You can add more later.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(viewModel.roomChoices, id: \.self) { name in
                                RoomChoiceTile(name: name, isSelected: viewModel.isRoomSelected(name)) {
                                    withAnimation(.snappy) { viewModel.toggleRoom(name) }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Project name").font(.headline)
                        TextField(viewModel.suggestedProjectName, text: $viewModel.newProjectName)
                            .font(.body)
                            .submitLabel(.done)
                            .padding(14)
                            .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                            .accessibilityLabel("Project name")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Currency & units").font(.headline)
                        Picker("Currency", selection: $viewModel.newProjectCurrency) {
                            ForEach(viewModel.currencyOptions, id: \.self) { symbol in
                                Text("\(symbol)  \(CurrencyCatalog.name(for: symbol))").tag(symbol)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                        Picker("Measurements", selection: $viewModel.newProjectUnit) {
                            ForEach(UnitSystem.allCases) { unit in
                                Text(unit.displayName).tag(unit)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text(viewModel.newProjectUnitHint)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button(action: create) {
                    Text(createTitle)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .bottomBarBackground()
            }
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationCornerRadius(28)
    }

    private var createTitle: String {
        let count = viewModel.selectedRooms.count
        return count > 1 ? "Create Project with \(count) Rooms" : "Create Project"
    }

    private func create() {
        let created = viewModel.createProject()
        dismiss()
        onCreate(created.project, created.roomToOpen)
    }
}

/// Square tile with a room icon, used when picking rooms.
struct RoomChoiceTile: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: RoomIcon.symbol(for: name))
                    .font(.title3)
                    .frame(height: 26)
                Text(name)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .frame(maxWidth: .infinity, minHeight: 86)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Theme.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Theme.hairline, lineWidth: isSelected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .padding(6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
