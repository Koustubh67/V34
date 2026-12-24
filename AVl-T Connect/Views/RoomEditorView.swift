import SwiftUI

/// Guided room calculator: pick a color, enter the room size, count doors and windows,
/// confirm coats and price. The estimate updates live in the bar at the bottom.
struct RoomEditorView: View {
    private let dependencies: AppDependencies
    /// Where "Save Room" and "Delete Room" lead. When nil they simply go back.
    private let onSaved: (() -> Void)?
    private let onDeleted: (() -> Void)?
    @State private var viewModel: RoomDetailViewModel?

    init(dependencies: AppDependencies, projectID: String, roomID: String,
         onSaved: (() -> Void)? = nil, onDeleted: (() -> Void)? = nil) {
        self.dependencies = dependencies
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        _viewModel = State(initialValue: RoomDetailViewModel(
            projectID: projectID, roomID: roomID, store: dependencies.store, engine: dependencies.engine
        ))
    }

    var body: some View {
        if let viewModel {
            RoomEditorForm(viewModel: viewModel, dependencies: dependencies, onSaved: onSaved, onDeleted: onDeleted)
        } else {
            ContentUnavailableView("Room not found", systemImage: "questionmark.square.dashed")
        }
    }
}

private struct RoomEditorForm: View {
    @Bindable var viewModel: RoomDetailViewModel
    let dependencies: AppDependencies
    let onSaved: (() -> Void)?
    let onDeleted: (() -> Void)?

    @State private var showingVisualizer = false
    @State private var showingColorPicker = false
    @State private var showingDeductions = false
    @State private var showingBreakdown = false
    @State private var showingScanner = false
    @State private var showingRename = false
    @State private var showingDeleteRoom = false
    @Environment(\.dismiss) private var dismiss
    @State private var showingAdvanced = false
    @State private var renameText = ""
    @State private var openingError: String?
    @State private var heroImage: UIImage?
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var didSave = false

    /// Saves right away and goes back to the project, where the room and the shopping list are.
    private func saveAndClose() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        viewModel.saveNow()
        didSave.toggle()
        if let onSaved { onSaved() } else { dismiss() }
    }

    private var unit: UnitSystem { viewModel.unit }
    private var result: PaintEstimateResult { viewModel.result }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                colorCard
                sizeCard
                openingsCard
                coatsCard
                priceCard
                advancedCard
                Button {
                    saveAndClose()
                } label: {
                    Label("Save Room", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
                .sensoryFeedback(.success, trigger: didSave)
                Button {
                    showingDeleteRoom = true
                } label: {
                    Label("Delete Room", systemImage: "trash")
                }
                .buttonStyle(DestructiveButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(viewModel.room.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        renameText = viewModel.room.name
                        showingRename = true
                    } label: {
                        Label("Rename Room", systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) {
                        showingDeleteRoom = true
                    } label: {
                        Label("Delete Room", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Room options")
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .confirmationDialog("Delete \(viewModel.room.name)?", isPresented: $showingDeleteRoom, titleVisibility: .visible) {
            Button("Delete Room", role: .destructive) {
                viewModel.deleteRoom()
                if let onDeleted { onDeleted() } else { dismiss() }
            }
        } message: {
            Text("This room's size, color and estimate will be removed.")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { estimateBar }
        .task(id: viewModel.afterImageName) {
            heroImage = dependencies.imageStore.image(named: viewModel.afterImageName)
        }
        .onDisappear { viewModel.saveNow() }
        #if DEBUG
        .onAppear {
            // Only ever opens; this also runs after the visualizer cover closes.
            if DemoMode.opens("breakdown") { showingBreakdown = true }
            if DemoMode.opens("colors") { showingColorPicker = true }
            if DemoMode.opens("visualizer") { showingVisualizer = true }
            if DemoMode.opens("advanced") { showingAdvanced = true }
            if DemoMode.opens("opening") { showingDeductions = true }
        }
        #endif
        .alert("Rename Room", isPresented: $showingRename) {
            TextField("Room name", text: $renameText)
            Button("Save") {
                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { viewModel.room.name = trimmed }
            }
            Button("Cancel", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $showingVisualizer) {
            RoomVisualizerView(
                viewModel: VisualizerViewModel(
                    roomID: viewModel.room.id,
                    existing: viewModel.room.visualization,
                    visualizer: dependencies.visualizer,
                    imageStore: dependencies.imageStore,
                    engine: dependencies.engine
                )
            ) { transfer in
                viewModel.applyVisualization(transfer)
            }
        }
        .sheet(isPresented: $showingColorPicker) {
            ColorPickerSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingDeductions) {
            DeductionSheetView(viewModel: viewModel)
        }
        .sheet(isPresented: $showingBreakdown) {
            NavigationStack {
                EstimateBreakdownView(result: viewModel.result, unit: unit, currency: viewModel.currency)
                    .navigationTitle("\(viewModel.room.name) Estimate")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingBreakdown = false }
                        }
                    }
            }
            .presentationCornerRadius(28)
        }
        .fullScreenCover(isPresented: $showingScanner) {
            RoomScanView { captured in
                viewModel.applyScan(captured)
            }
        }
    }

    // MARK: Color

    private var colorCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Only once there's something to show, so Room size stays in view on a new room.
            if heroImage != nil || viewModel.hasColor {
                colorPreview
                    .frame(height: 160)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    .onTapGesture { showingVisualizer = true }
                    .accessibilityHidden(true)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.hasColor ? viewModel.colorTitle : "Pick a color")
                        .font(.display(.title2, weight: .semibold))
                        .contentTransition(.opacity)
                    Text(colorSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(viewModel.featuredColors) { color in
                            Button {
                                withAnimation(.snappy) { viewModel.setColor(hex: color.hex, name: color.name) }
                            } label: {
                                SwatchDot(hex: color.hex, isSelected: viewModel.isSelectedColor(color.hex), size: 40)
                            }
                            .buttonStyle(PressableCardStyle())
                            .accessibilityLabel(color.name)
                            .accessibilityAddTraits(viewModel.isSelectedColor(color.hex) ? .isSelected : [])
                        }
                        Button {
                            showingColorPicker = true
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.headline)
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Theme.inset))
                                .padding(5)
                        }
                        .buttonStyle(PressableCardStyle())
                        .accessibilityLabel("More colors")
                    }
                    .padding(.horizontal, 13)
                }
                .padding(.horizontal, -18)
                .sensoryFeedback(.selection, trigger: viewModel.selectedHex)

                ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Button {
                        showingVisualizer = true
                    } label: {
                        Label("Try on My Wall", systemImage: "camera.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    Button {
                        showingColorPicker = true
                    } label: {
                        Label("All Colors", systemImage: "swatchpalette")
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                VStack(spacing: 10) {
                    Button {
                        showingVisualizer = true
                    } label: {
                        Label("Try on My Wall", systemImage: "camera.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    Button {
                        showingColorPicker = true
                    } label: {
                        Label("All Colors", systemImage: "swatchpalette")
                    }
                    .buttonStyle(QuietButtonStyle(fullWidth: true))
                }
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Finish").font(.subheadline.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(FinishType.allCases) { finish in
                            ChoiceChip(
                                title: finish.displayName,
                                subtitle: finish.tagline,
                                isSelected: viewModel.finish == finish,
                                fillsWidth: true
                            ) {
                                viewModel.finish = finish
                            }
                        }
                    }
                }
            }
            .padding(18)
        }
        .clippedCard()
    }

    private var colorSubtitle: String {
        guard viewModel.hasColor, let hex = viewModel.selectedHex else {
            return "Tap a swatch, or see colors on a photo of your wall."
        }
        return "\(hex.uppercased()) · \(viewModel.finish.displayName)"
    }

    @ViewBuilder
    private var colorPreview: some View {
        if let heroImage {
            Image(uiImage: heroImage)
                .resizable()
                .scaledToFill()
                .overlay(alignment: .topLeading) {
                    Tag(text: "Your wall", systemImage: "camera.fill", tint: .white)
                        .background(Capsule().fill(.black.opacity(0.35)))
                        .padding(12)
                }
        } else if let hex = viewModel.selectedHex {
            // The color on a little illustrated room that matches this room's name.
            WallScene(hex: hex, room: RoomKind.inferred(from: viewModel.room.name), keepsAspect: false)
                .animation(.easeInOut(duration: 0.35), value: hex)
        }
    }

    // MARK: Step 1 – size

    private var sizeCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(
                number: 1,
                title: "Room size",
                subtitle: viewModel.measureMode == .roomSize
                    ? "Measure the floor, then the wall height."
                    : "Enter the width and height of each wall.",
                isComplete: result.grossWallArea > 0
            )

            Picker("How to measure", selection: $viewModel.measureMode.animation(.snappy)) {
                ForEach(RoomDetailViewModel.MeasureMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if viewModel.measureMode == .roomSize {
                AdaptiveStack {
                    MeasureField(label: "Length", value: $viewModel.roomLength, unit: unit.lengthLabel,
                                 accessibilityName: "Room length")
                    MeasureField(label: "Width", value: $viewModel.roomWidth, unit: unit.lengthLabel,
                                 accessibilityName: "Room width")
                    MeasureField(label: "Height", value: $viewModel.roomHeight, unit: unit.lengthLabel,
                                 accessibilityName: "Wall height")
                }
                if viewModel.roomSizeWillReplaceWalls {
                    Label("Changing these replaces your \(viewModel.room.walls.count) custom walls.",
                          systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach($viewModel.room.walls) { $wall in
                        wallRow($wall)
                    }
                }
                Button {
                    withAnimation(.snappy) { viewModel.addWall() }
                } label: {
                    Label("Add Wall", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
            }

            HStack(spacing: 10) {
                if result.grossWallArea > 0 {
                    Label("\(viewModel.area(result.grossWallArea)) of wall", systemImage: "square.dashed")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.success)
                        .contentTransition(.numericText())
                } else if let prompt = viewModel.roomSizePrompt {
                    Text(prompt)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
                if viewModel.isScanAvailable {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Scan Room", systemImage: "camera.viewfinder")
                    }
                    .buttonStyle(QuietButtonStyle())
                }
            }
        }
        .card()
    }

    private func wallRow(_ wall: Binding<Wall>) -> some View {
        let index = viewModel.room.walls.firstIndex(where: { $0.id == wall.wrappedValue.id }) ?? 0
        let label = viewModel.wallLabel(wall.wrappedValue, index: index)
        return AdaptiveStack {
            Text("\(index + 1)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.inset))
                .accessibilityHidden(true)
            MeasureField(label: "Width", value: wall.width, unit: unit.lengthLabel, accessibilityName: "\(label) width")
            MeasureField(label: "Height", value: wall.height, unit: unit.lengthLabel, accessibilityName: "\(label) height")
            Button {
                withAnimation(.snappy) { viewModel.deleteWall(id: wall.wrappedValue.id) }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityLabel("Remove \(label)")
        }
    }

    // MARK: Step 2 – openings

    private var openingsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepHeader(
                number: 2,
                title: "Doors & windows",
                subtitle: "We subtract them so you don't overbuy.",
                isComplete: !viewModel.room.openings.isEmpty,
                isOptional: true
            )

            counterRow(.door, title: "Doors", itemName: "door")
            counterRow(.window, title: "Windows", itemName: "window")

            ForEach(viewModel.customOpenings) { opening in
                AdaptiveStack(spacing: 12) {
                    IconTile(systemImage: opening.type.symbol)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.openingLabel(opening))
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        Text(DisplayFormat.dimensions(width: opening.width, height: opening.height, unit: unit)
                             + (viewModel.wallName(for: opening.wallID).map { " · \($0)" } ?? ""))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 4)
                    CounterControl(
                        count: opening.count,
                        itemName: viewModel.openingLabel(opening),
                        onIncrement: { openingError = viewModel.setOpeningCount(id: opening.id, to: opening.count + 1) },
                        onDecrement: {
                            openingError = nil
                            withAnimation(.snappy) { _ = viewModel.setOpeningCount(id: opening.id, to: opening.count - 1) }
                        }
                    )
                }
            }

            Button {
                showingDeductions = true
            } label: {
                Label("Add a Different Size", systemImage: "plus")
            }
            .buttonStyle(QuietButtonStyle())

            if let message = openingError ?? viewModel.validationMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            } else if result.deductionArea > 0 {
                Label("\(viewModel.area(result.deductionArea)) won't be painted", systemImage: "minus.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .card()
    }

    private func counterRow(_ type: OpeningType, title: String, itemName: String) -> some View {
        AdaptiveStack(spacing: 12) {
            IconTile(systemImage: type.symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(viewModel.standardSizeText(type))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 4)
            CounterControl(
                count: viewModel.standardCount(type),
                itemName: itemName,
                onIncrement: { openingError = viewModel.addStandardOpening(type) },
                onDecrement: {
                    openingError = nil
                    viewModel.removeStandardOpening(type)
                }
            )
        }
    }

    // MARK: Step 3 – coats

    private var coatsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(
                number: 3,
                title: "Coats & primer",
                subtitle: "Already set for you. Adjust if needed.",
                isComplete: true
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("What's on the wall now?").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(SurfaceCondition.allCases) { condition in
                        ChoiceChip(
                            title: condition.shortName,
                            systemImage: condition.symbol,
                            isSelected: viewModel.room.surfaceCondition == condition,
                            fillsWidth: true
                        ) {
                            viewModel.room.surfaceCondition = condition
                        }
                    }
                }
            }

            let advice = viewModel.advice
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text("We recommend \(advice.headline)")
                        .font(.subheadline.weight(.semibold))
                    Text(advice.detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !viewModel.isFollowingAdvice {
                        Button("Use Recommendation") {
                            withAnimation(.snappy) { viewModel.applyAdvice() }
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Finish coats").font(.body.weight(.medium))
                    Spacer()
                    Picker("Finish coats", selection: $viewModel.coatOption.animation(.snappy)) {
                        ForEach(RoomDetailViewModel.CoatOption.allCases, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 190)
                }
                if viewModel.coatOption == .custom {
                    Stepper("\(viewModel.room.coats) coats", value: $viewModel.room.coats, in: 4...10)
                }
            }

            OptionToggle(
                title: "Primer coat",
                subtitle: "Seals bare plaster and stops dark colors showing through.",
                systemImage: "drop.fill",
                isOn: $viewModel.room.includePrimer
            )

            Divider()

            Text("Also paint").font(.subheadline.weight(.semibold))

            OptionToggle(
                title: "Ceiling",
                subtitle: ceilingSubtitle,
                systemImage: "square.tophalf.filled",
                isOn: $viewModel.room.includeCeiling.animation(.snappy)
            )
            if viewModel.room.includeCeiling && viewModel.measureMode == .walls {
                AdaptiveStack {
                    MeasureField(label: "Ceiling length", value: $viewModel.room.ceilingLength, unit: unit.lengthLabel,
                                 accessibilityName: "Ceiling length")
                    MeasureField(label: "Ceiling width", value: $viewModel.room.ceilingWidth, unit: unit.lengthLabel,
                                 accessibilityName: "Ceiling width")
                }
            }

            OptionToggle(
                title: "Trim & baseboards",
                subtitle: "Listed separately on your shopping list.",
                systemImage: "ruler",
                isOn: $viewModel.room.includeTrim.animation(.snappy)
            )
            if viewModel.room.includeTrim {
                AdaptiveStack {
                    MeasureField(label: "Total length", value: $viewModel.room.trimLength, unit: unit.lengthLabel,
                                 accessibilityName: "Trim length")
                    MeasureField(label: "Trim height", value: $viewModel.room.trimHeight, unit: unit.lengthLabel,
                                 accessibilityName: "Trim height")
                }
            }
        }
        .card()
    }

    private var ceilingSubtitle: String {
        if viewModel.room.includeCeiling && result.ceilingArea > 0 {
            return "Adds \(viewModel.area(result.ceilingArea)) to paint."
        }
        return viewModel.measureMode == .roomSize ? "Uses your room's floor size." : "Enter the ceiling size below."
    }

    // MARK: Step 4 – price

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepHeader(
                number: 4,
                title: "Paint price",
                subtitle: "Tap a typical price, or enter your store's.",
                isComplete: viewModel.hasPrice,
                isOptional: true
            )

            VStack(spacing: 8) {
                ForEach(viewModel.paintPresets) { preset in
                    PriceTierRow(
                        name: preset.tierName,
                        detail: preset.finish,
                        price: viewModel.presetPriceText(preset),
                        isSelected: viewModel.isPresetSelected(preset)
                    ) {
                        withAnimation(.snappy) { viewModel.applyPreset(preset) }
                    }
                }
            }

            MeasureField(
                label: "Your price per \(unit.volumeName)",
                value: $viewModel.room.userPricePerUnit,
                unit: "/ \(unit.volumeLabel)",
                prefix: viewModel.currency,
                accessibilityName: "Paint price per \(unit.volumeName)"
            )

            if viewModel.room.includePrimer {
                VStack(alignment: .leading, spacing: 8) {
                    MeasureField(
                        label: "Primer price per \(unit.volumeName)",
                        value: $viewModel.room.primerPricePerUnit,
                        unit: "/ \(unit.volumeLabel)",
                        prefix: viewModel.currency,
                        accessibilityName: "Primer price per \(unit.volumeName)"
                    )
                    if let primer = viewModel.primerPresets.first, !viewModel.isPresetSelected(primer) {
                        Button {
                            withAnimation(.snappy) { viewModel.applyPreset(primer) }
                        } label: {
                            Label("Use typical primer price \(viewModel.presetPriceText(primer))", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .accessibilityLabel("\(primer.tierName), \(viewModel.presetPriceText(primer))")
                    }
                }
            }
        }
        .card()
    }

    // MARK: Advanced

    private var advancedCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy) { showingAdvanced.toggle() }
            } label: {
                HStack(spacing: 12) {
                    IconTile(systemImage: "slider.horizontal.3")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fine-tune").font(.headline)
                        Text("Coverage, extra paint, exact can prices")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .rotationEffect(.degrees(showingAdvanced ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityValue(showingAdvanced ? "Expanded" : "Collapsed")

            if showingAdvanced {
                VStack(alignment: .leading, spacing: 18) {
                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        MeasureField(label: "Paint coverage", value: $viewModel.room.coverageRate,
                                     unit: unit.coverageLabel, accessibilityName: "Paint coverage")
                        Text("Printed on the paint can label. Typical \(viewModel.finish.displayName.lowercased()): \(DisplayFormat.number(viewModel.defaultCoverage)) \(unit.coverageLabel).")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                        if abs(viewModel.room.coverageRate - viewModel.defaultCoverage) > 0.001 {
                            Button("Reset to \(DisplayFormat.number(viewModel.defaultCoverage)) \(unit.coverageLabel)") {
                                viewModel.resetCoverage()
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                    }

                    if viewModel.room.includePrimer {
                        MeasureField(label: "Primer coverage", value: $viewModel.room.primerCoverageRate,
                                     unit: unit.coverageLabel, accessibilityName: "Primer coverage")
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Extra for spills & touch-ups").font(.body.weight(.medium))
                            Spacer()
                            Text("\(Int(viewModel.room.wastagePercent.rounded()))%")
                                .font(.figure(.headline))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                        Slider(value: $viewModel.room.wastagePercent, in: 0...30, step: 1) {
                            Text("Extra for spills and touch-ups")
                        }
                        .tint(Color.accentColor)
                        Text("Covers roller absorption, spills and future touch-ups. 10% is typical.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Exact can prices").font(.body.weight(.medium))
                            Text("Bigger cans are assumed slightly cheaper per \(unit.volumeName). Enter shelf prices to override.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(viewModel.canSizes) { size in
                            HStack {
                                Text(size.label)
                                Spacer()
                                Text(viewModel.currency).foregroundStyle(Theme.textSecondary)
                                DecimalField(
                                    title: viewModel.estimatedCanPrice(size) > 0
                                        ? DisplayFormat.number(viewModel.estimatedCanPrice(size), maxFractionDigits: 0)
                                        : "0",
                                    value: Binding(
                                        get: { viewModel.canPriceOverride(for: size) },
                                        set: { viewModel.setCanPriceOverride($0, for: size) }
                                    ),
                                    width: 90,
                                    accessibilityName: "\(size.label) can price"
                                )
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
                .padding(.top, 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card()
    }

    // MARK: Estimate bar

    private var estimateBar: some View {
        Button {
            showingBreakdown = true
        } label: {
            AdaptiveStack(spacing: 10) {
                Group {
                    if let hex = viewModel.selectedHex {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: hex))
                    } else {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.inset)
                            .overlay {
                                Image(systemName: "paintbrush.fill").foregroundStyle(Theme.textSecondary)
                            }
                    }
                }
                .frame(width: typeSize.isAccessibilitySize ? 28 : 50, height: typeSize.isAccessibilitySize ? 28 : 50)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline)
                }

                VStack(alignment: .leading, spacing: 2) {
                    if viewModel.hasEstimate {
                        Text("You'll need").eyebrow()
                        Text(viewModel.purchaseHeadline)
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(viewModel.purchaseDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    } else {
                        Text("Your estimate").eyebrow()
                        Text("Enter the room size")
                            .font(.headline)
                        Text("Paint and cost appear here")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                    if result.totalCost > 0 {
                        Text(viewModel.money(result.totalCost))
                            .font(.figure(.title3, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: result.totalCost))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if viewModel.hasEstimate {
                        HStack(spacing: 2) {
                            Text("Details")
                            Image(systemName: "chevron.right")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline)
            }
            .shadow(color: .black.opacity(0.12), radius: 18, x: 0, y: 6)
            .animation(.snappy, value: result)
        }
        .buttonStyle(PressableCardStyle())
        // The pinned bar stays compact; the full breakdown opens at the user's text size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.success, trigger: viewModel.hasEstimate) { old, new in !old && new }
        .disabled(!viewModel.hasEstimate)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .bottomBarBackground()
        .accessibilityLabel("Estimate details")
        .accessibilityValue(viewModel.hasEstimate
            ? "\(viewModel.purchaseHeadline), \(viewModel.purchaseDetail)\(result.totalCost > 0 ? ", \(viewModel.money(result.totalCost))" : "")"
            : "Enter the room size to see your estimate")
    }
}

/// Market price tier as a tappable row with a selection indicator.
private struct PriceTierRow: View {
    let name: String
    let detail: String
    let price: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Theme.textSecondary.opacity(0.5))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.body.weight(.medium))
                    Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Text(price)
                    .font(.figure(.subheadline))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Theme.inset)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityLabel("\(name), \(price)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
