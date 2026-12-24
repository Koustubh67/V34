import SwiftUI

/// Add a door, window or other opening of a non-standard size.
/// Standard doors and windows are added with the counters on the room screen.
struct DeductionSheetView: View {
    @Bindable var viewModel: RoomDetailViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var type: OpeningType = .door
    @State private var label = ""
    @State private var width: Double = 0
    @State private var height: Double = 0
    @State private var count = 1
    @State private var wallID: String?
    @State private var errorMessage: String?

    private var unit: UnitSystem { viewModel.unit }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What is it?").font(.headline)
                        HStack(spacing: 8) {
                            ForEach(OpeningType.allCases) { option in
                                ChoiceChip(
                                    title: option == .custom ? "Other" : option.displayName,
                                    systemImage: option.symbol,
                                    isSelected: type == option,
                                    fillsWidth: true
                                ) {
                                    type = option
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Size").font(.headline)
                        HStack(spacing: 8) {
                            MeasureField(label: "Width", value: $width, unit: unit.lengthLabel, accessibilityName: "Opening width")
                            MeasureField(label: "Height", value: $height, unit: unit.lengthLabel, accessibilityName: "Opening height")
                        }
                    }

                    HStack {
                        Text("How many?").font(.headline)
                        Spacer()
                        CounterControl(
                            count: count,
                            itemName: "opening",
                            range: 1...50,
                            onIncrement: { count += 1 },
                            onDecrement: { count -= 1 }
                        )
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Name (optional)").font(.headline)
                        TextField("e.g. Balcony Door", text: $label)
                            .padding(14)
                            .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                    }

                    if viewModel.measureMode == .walls && !viewModel.room.walls.isEmpty {
                        HStack {
                            Text("On wall").font(.headline)
                            Spacer()
                            Picker("On wall", selection: $wallID) {
                                Text("Any wall").tag(String?.none)
                                ForEach(Array(viewModel.room.walls.enumerated()), id: \.element.id) { index, wall in
                                    Text(viewModel.wallLabel(wall, index: index)).tag(Optional(wall.id))
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.danger)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button("Add \(count) \(count == 1 ? noun : noun + "s")", action: add)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(width <= 0 || height <= 0)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .bottomBarBackground()
            }
            .navigationTitle("Different Size")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationCornerRadius(28)
    }

    private var noun: String {
        switch type {
        case .door: return "Door"
        case .window: return "Window"
        case .custom: return "Opening"
        }
    }

    private func add() {
        errorMessage = viewModel.addOpening(
            type: type, label: label, width: width, height: height, count: count, wallID: wallID
        )
        if errorMessage == nil { dismiss() }
    }
}
