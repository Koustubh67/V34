import SwiftUI

/// Browse the paint-chip catalog or enter a brand's hex code, without a photo.
/// Tapping a chip picks it and closes the sheet.
struct ColorPickerSheet: View {
    @Bindable var viewModel: RoomDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var customHex = ""
    @State private var customName = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]
    private var customNormalized: String? { ColorMath.normalizedHex(customHex) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(ColorPaletteCatalog.palettes) { palette in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(palette.name)
                                .font(.display(.title3, weight: .semibold))
                                .accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(palette.colors) { color in
                                    Button {
                                        pick(hex: color.hex, name: color.name)
                                    } label: {
                                        WallTile(color: color, isSelected: viewModel.isSelectedColor(color.hex), room: RoomKind.inferred(from: viewModel.room.name))
                                    }
                                    .buttonStyle(PressableCardStyle())
                                    .accessibilityLabel(color.name)
                                    .accessibilityAddTraits(viewModel.isSelectedColor(color.hex) ? .isSelected : [])
                                }
                            }
                        }
                    }
                    customCard
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("All Colors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationCornerRadius(28)
        .sensoryFeedback(.selection, trigger: viewModel.selectedHex)
    }

    private var customCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(customNormalized.map { Color(hex: $0) } ?? Theme.inset)
                    .frame(width: 56, height: 56)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline)
                    }
                    .overlay {
                        if customNormalized == nil {
                            Image(systemName: "number").foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .animation(.snappy, value: customNormalized)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Have a brand shade?").font(.headline)
                    Text("Enter the hex code from the brand's website or fan deck.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            WallScene(hex: customNormalized ?? "#EDE4D3", room: RoomKind.inferred(from: viewModel.room.name))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeInOut(duration: 0.25), value: customNormalized)
            ColorPicker("Pick any color", selection: Binding(
                get: { Color(hex: customNormalized ?? "#EDE4D3") },
                set: { customHex = $0.hexString }
            ), supportsOpacity: false)
            .font(.body.weight(.medium))
            TextField("Hex code, e.g. #A3B18A", text: $customHex)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(14)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
            TextField("Shade name or code (optional)", text: $customName)
                .padding(14)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
            Button("Use This Shade") {
                guard let hex = customNormalized else { return }
                let name = customName.trimmingCharacters(in: .whitespaces)
                pick(hex: hex, name: name.isEmpty ? hex : name)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(customNormalized == nil)
        }
        .card()
    }

    private func pick(hex: String, name: String) {
        withAnimation(.snappy) { viewModel.setColor(hex: hex, name: name) }
        // A short pause lets the check mark register before the sheet closes.
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            dismiss()
        }
    }
}
