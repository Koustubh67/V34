import SwiftUI

/// Rooms inside a project, with project totals.
struct ProjectDetailView: View {
    private let dependencies: AppDependencies
    @Binding private var path: [AppRoute]
    @State private var viewModel: ProjectDetailViewModel

    @State private var showingSummary = false
    @State private var showingAddRoom = false
    @State private var pendingRoomID: String?
    @State private var renameRoomTarget: Room?
    @State private var showingRenameProject = false
    @State private var showingDeleteProject = false
    @State private var renameText = ""

    init(dependencies: AppDependencies, projectID: String, path: Binding<[AppRoute]>) {
        self.dependencies = dependencies
        _path = path
        _viewModel = State(initialValue: ProjectDetailViewModel(
            projectID: projectID, store: dependencies.store, engine: dependencies.engine
        ))
    }

    var body: some View {
        if let project = viewModel.project, let summary = viewModel.summary {
            content(project: project, summary: summary)
        } else {
            ContentUnavailableView("Project not found", systemImage: "folder.badge.questionmark")
        }
    }

    private func content(project: Project, summary: ProjectEstimateSummary) -> some View {
        List {
            if !project.rooms.isEmpty {
                heroCard(summary: summary)
                    .cardRow(top: 4, bottom: 14)
            }

            Text(project.rooms.isEmpty ? "Add your first room" : "Rooms")
                .font(.display(.title3, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .cardRow(top: 4, bottom: 0)

            if project.rooms.isEmpty {
                Text("Each room gets its own color, size and paint estimate.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .cardRow(top: 0, bottom: 4)
            }

            ForEach(summary.lines) { line in
                Button {
                    path.append(.room(projectID: project.id, roomID: line.room.id))
                } label: {
                    RoomCard(
                        line: line,
                        image: dependencies.imageStore.image(named: line.room.visualization?.localAfterImagePath),
                        colorName: viewModel.colorName(for: line.room),
                        purchase: viewModel.purchaseText(for: line),
                        cost: line.result.totalCost > 0 ? viewModel.costText(line.result.totalCost) : nil,
                        progress: viewModel.progress(for: line)
                    )
                }
                .buttonStyle(PressableCardStyle())
                .cardRow()
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        viewModel.deleteRoom(line.room)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        viewModel.duplicateRoom(line.room)
                    } label: {
                        Label("Duplicate", systemImage: "plus.square.on.square")
                    }
                    .tint(.indigo)
                }
                .contextMenu {
                    Button {
                        renameText = line.room.name
                        renameRoomTarget = line.room
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button {
                        viewModel.duplicateRoom(line.room)
                    } label: {
                        Label("Duplicate", systemImage: "plus.square.on.square")
                    }
                    Button(role: .destructive) {
                        viewModel.deleteRoom(line.room)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }

            Button {
                showingAddRoom = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.headline)
                    Text("Add Room")
                        .font(.headline)
                }
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background {
                    RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCardStyle())
            .cardRow(top: 6, bottom: 10)

            Button {
                showingDeleteProject = true
            } label: {
                Label("Delete Project", systemImage: "trash")
            }
            .buttonStyle(DestructiveButtonStyle())
            .cardRow(top: 4, bottom: 24)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.hasShoppingList {
                Button {
                    showingSummary = true
                } label: {
                    Label("Shopping List", systemImage: "cart.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .bottomBarBackground()
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: viewModel.hasShoppingList)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        renameText = project.name
                        showingRenameProject = true
                    } label: {
                        Label("Rename Project", systemImage: "pencil")
                    }
                    Button {
                        showingSummary = true
                    } label: {
                        Label("Shopping List & PDF", systemImage: "square.and.arrow.up")
                    }
                    .disabled(project.rooms.isEmpty)
                    Divider()
                    Button(role: .destructive) {
                        showingDeleteProject = true
                    } label: {
                        Label("Delete Project", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Project options")
            }
        }
        #if DEBUG
        .onAppear { if DemoMode.opens("summary") { showingSummary = true } }
        #endif
        .sheet(isPresented: $showingSummary) {
            ProjectSummaryView(dependencies: dependencies, projectID: project.id)
        }
        .sheet(isPresented: $showingAddRoom, onDismiss: openPendingRoom) {
            AddRoomSheet(suggestions: viewModel.roomSuggestions) { name in
                pendingRoomID = viewModel.addRoom(named: name)?.id
            }
        }
        .alert("Rename Room", isPresented: Binding(
            get: { renameRoomTarget != nil },
            set: { if !$0 { renameRoomTarget = nil } }
        )) {
            TextField("Room name", text: $renameText)
            Button("Save") {
                if let room = renameRoomTarget { viewModel.renameRoom(room, to: renameText) }
                renameRoomTarget = nil
            }
            Button("Cancel", role: .cancel) { renameRoomTarget = nil }
        }
        .confirmationDialog("Delete \(project.name)?", isPresented: $showingDeleteProject, titleVisibility: .visible) {
            Button("Delete Project", role: .destructive) {
                path.removeAll()
                viewModel.deleteProject()
            }
        } message: {
            Text("All rooms and saved color previews in this project will be removed.")
        }
        .toolbar(.hidden, for: .tabBar)
        .alert("Rename Project", isPresented: $showingRenameProject) {
            TextField("Project name", text: $renameText)
            Button("Save") { viewModel.renameProject(to: renameText) }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Opens the room created in the Add Room sheet once the sheet has closed.
    private func openPendingRoom() {
        guard let roomID = pendingRoomID else { return }
        pendingRoomID = nil
        path.append(.room(projectID: viewModel.projectID, roomID: roomID))
    }

    private func heroCard(summary: ProjectEstimateSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ColorStrip(hexes: viewModel.roomHexes())
                .frame(height: 10)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.grandTotal > 0 ? "Estimated total" : "Paint to buy").eyebrow()
                    Text(heroValue(summary))
                        .font(.display(.largeTitle))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if summary.grandTotal <= 0 {
                        Text(summary.totalNetArea > 0
                             ? "Add a paint price in a room to see the cost."
                             : "Add a room size to see how much paint you need.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    StatView(title: "Paintable", value: DisplayFormat.area(summary.totalNetArea, unit: viewModel.unit))
                    StatView(title: "To buy", value: DisplayFormat.volume(summary.combinedPurchasedVolume, unit: viewModel.unit))
                    StatView(title: "Rooms", value: "\(summary.lines.count)")
                }

                if summary.combinedSavings > 0.005 {
                    Label("Buying same-color rooms together saves \(viewModel.costText(summary.combinedSavings))",
                          systemImage: "tag.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.success)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.success.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(18)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.hairline)
        }
        .shadow(color: Theme.shadow, radius: 14, x: 0, y: 6)
    }

    private func heroValue(_ summary: ProjectEstimateSummary) -> String {
        if summary.grandTotal > 0 { return viewModel.costText(summary.combinedTotal > 0 ? summary.combinedTotal : summary.grandTotal) }
        return DisplayFormat.volume(summary.combinedPurchasedVolume, unit: viewModel.unit)
    }
}

/// A room as a card: its color (or painted photo), what to buy, and the next step.
private struct RoomCard: View {
    let line: RoomEstimateLine
    let image: UIImage?
    let colorName: String?
    let purchase: String?
    let cost: String?
    let progress: RoomProgress

    var body: some View {
        HStack(spacing: 14) {
            swatch
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.hairline)
                }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(line.room.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if let cost {
                        Text(cost)
                            .font(.figure(.subheadline, weight: .bold))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                    }
                }
                if let colorName {
                    Text(colorName)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                if let next = progress.nextStep {
                    Label(next, systemImage: "arrow.right.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                } else if let purchase {
                    Label(purchase, systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.success)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.hairline)
        }
        .shadow(color: Theme.shadow, radius: 10, x: 0, y: 4)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var swatch: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if let hex = line.room.visualization?.selectedHex, ColorMath.normalizedHex(hex) != nil {
            WallScene(hex: hex, room: RoomKind.inferred(from: line.room.name), keepsAspect: false)
        } else {
            ZStack {
                Theme.inset
                Image(systemName: RoomIcon.symbol(for: line.room.name))
                    .font(.title2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// Pick a common room or type a custom one.
private struct AddRoomSheet: View {
    let suggestions: [String]
    let onAdd: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var customName = ""

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(suggestions, id: \.self) { name in
                            RoomChoiceTile(name: name, isSelected: false) { add(name) }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Or name it yourself").font(.headline)
                        HStack(spacing: 10) {
                            TextField("e.g. Guest Bedroom", text: $customName)
                                .submitLabel(.done)
                                .onSubmit(addCustom)
                                .padding(14)
                                .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                            Button("Add", action: addCustom)
                                .buttonStyle(SecondaryButtonStyle())
                                .disabled(customName.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Add Room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(28)
    }

    private func addCustom() {
        let name = customName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        add(name)
    }

    private func add(_ name: String) {
        onAdd(name)
        dismiss()
    }
}
