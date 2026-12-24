import SwiftUI
import PhotosUI

/// Upload or capture a room photo, tap walls to paint them, compare before/after,
/// then send the chosen color to the calculator. A dark, photo-editor style canvas
/// keeps attention on the wall color.
struct RoomVisualizerView: View {
    @State var viewModel: VisualizerViewModel
    let onUse: (VisualizationTransfer) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var showingCustomColor = false
    @State private var isTransferring = false

    private let panel = Theme.card

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                photoArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                if viewModel.originalImage != nil {
                    modeSwitcher
                        .padding(.vertical, 12)
                }
                controls
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Try on My Wall")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .task { await viewModel.onAppear() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await viewModel.loadPhoto(data: data)
                    }
                    photoItem = nil
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraPicker { image in
                    Task { await viewModel.load(image) }
                }
                .ignoresSafeArea()
            }
            .alert("Custom Shade", isPresented: $showingCustomColor) {
                TextField("Hex code, e.g. #A3B18A", text: $viewModel.customHex)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                TextField("Shade name or brand code", text: $viewModel.customName)
                Button("Apply") { viewModel.applyCustomColor() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Enter the hex code from a paint brand's website or fan deck.")
            }
            .alert("Something went wrong", isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )) {
                Button("OK", role: .cancel) { viewModel.dismissError() }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    // MARK: Photo area

    @ViewBuilder
    private var photoArea: some View {
        if let original = viewModel.originalImage {
            ZStack {
                if viewModel.mode == .compare, let after = viewModel.renderedImage {
                    BeforeAfterSlider(before: original, after: after, position: $viewModel.splitPosition)
                } else if let image = viewModel.displayImage {
                    GeometryReader { geo in
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 1, coordinateSpace: .local) { location in
                                viewModel.handleTap(at: location, in: geo.size)
                            }
                            .accessibilityLabel("Room photo. Tap a wall to paint it.")
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .aspectRatio(original.size, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                if viewModel.isBusy {
                    ProgressView()
                        .controlSize(.large)
                        .padding(18)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .overlay(alignment: .top) {
                if let hint = viewModel.hint {
                    Label(hint, systemImage: "hand.tap.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(12)
                        .transition(.opacity)
                        .id(hint)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.hint)
            .sensoryFeedback(.success, trigger: viewModel.renderedImage != nil)
        } else if viewModel.isPreparing {
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Finding the walls in your photo…")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        } else {
            emptyPhotoState
        }
    }

    private var emptyPhotoState: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color(hex: viewModel.selectedHex).opacity(0.25))
                        .frame(width: 120, height: 120)
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 46, weight: .regular))
                        .foregroundStyle(Color(hex: viewModel.selectedHex))
                }
                .padding(.top, 20)
                VStack(spacing: 8) {
                    Text("See the color on your own wall")
                        .font(.display(.title2))
                        .multilineTextAlignment(.center)
                    Text("Take or choose a photo of your room, then tap a wall. Shadows and furniture are kept. Your photo stays on this device.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                VStack(spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Choose Photo", systemImage: "photo")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    if CameraPicker.isAvailable {
                        Button {
                            showingCamera = true
                        } label: {
                            Label("Take Photo", systemImage: "camera")
                        }
                        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    }
                }
                .padding(.horizontal, 32)

                HStack(spacing: 18) {
                    tip("sun.max.fill", "Daylight works best")
                    tip("viewfinder", "Fit the whole wall")
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.textSecondary)
    }

    // MARK: Mode

    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(VisualizerViewModel.Mode.allCases) { mode in
                let isSelected = viewModel.mode == mode
                Button {
                    withAnimation(.snappy) { viewModel.mode = mode }
                } label: {
                    Label(mode.rawValue, systemImage: mode == .paint ? "paintbrush.pointed.fill" : "square.split.2x1.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(isSelected ? Theme.accentFill : .clear))
                }
                .buttonStyle(.plain)
                .disabled(mode == .compare && !viewModel.canCompare)
                .opacity(mode == .compare && !viewModel.canCompare ? 0.4 : 1)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.inset))
        .sensoryFeedback(.selection, trigger: viewModel.mode)
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(viewModel.palettes.enumerated()), id: \.offset) { index, palette in
                        paletteTab(palette.name, isSelected: viewModel.paletteIndex == index) {
                            withAnimation(.snappy) { viewModel.paletteIndex = index }
                        }
                    }
                    paletteTab("# Custom", isSelected: false) {
                        viewModel.customHex = ""
                        viewModel.customName = ""
                        showingCustomColor = true
                    }
                }
                .padding(.horizontal, 16)
            }

            PaletteSwatchRow(palette: viewModel.currentPalette, selectedHex: viewModel.selectedHex) { color in
                viewModel.select(color)
            }
            .id(viewModel.paletteIndex)
            .transition(.opacity)
            .sensoryFeedback(.selection, trigger: viewModel.selectedHex)

            HStack(spacing: 6) {
                ForEach(FinishType.allCases) { finish in
                    let isSelected = viewModel.finish == finish
                    Button {
                        viewModel.finish = finish
                    } label: {
                        Text(finish.displayName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(isSelected ? Theme.accentFill : Theme.inset))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(finish.displayName) finish")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)

            if viewModel.originalImage != nil && viewModel.mode == .paint {
                HStack(spacing: 10) {
                    Image(systemName: "scope")
                        .foregroundStyle(Theme.textSecondary)
                    Text("Spread")
                        .font(.footnote.weight(.semibold))
                    Slider(value: $viewModel.tolerance, in: 0...1) {
                        Text("Spread")
                    }
                    .tint(Color.accentColor)
                    .accessibilityHint("How far the color spreads across texture and shadow when you tap")
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 16)
            }

            if let advice = viewModel.advice {
                Label("\(advice.condition.displayName): \(advice.headline)", systemImage: "sparkles")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }

            Button {
                Task {
                    isTransferring = true
                    let transfer = await viewModel.makeTransfer()
                    isTransferring = false
                    onUse(transfer)
                    dismiss()
                }
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: viewModel.selectedHex))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
                    Text("Use \(viewModel.shadeName)")
                    if isTransferring { ProgressView().tint(.white) }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isTransferring)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .padding(.top, 16)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(panel)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func paletteTab(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(isSelected ? Theme.accentFill : Theme.inset))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if viewModel.originalImage != nil {
                Button {
                    viewModel.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!viewModel.canUndo || viewModel.isBusy)
                .accessibilityLabel("Undo last wall")

                Menu {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Choose Another Photo", systemImage: "photo")
                    }
                    if CameraPicker.isAvailable {
                        Button {
                            showingCamera = true
                        } label: {
                            Label("Take Photo", systemImage: "camera")
                        }
                    }
                    Button(role: .destructive) {
                        viewModel.clearSelection()
                    } label: {
                        Label("Clear Painted Walls", systemImage: "eraser")
                    }
                    .disabled(!viewModel.hasWallSelection)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Photo options")
            }
        }
    }
}
